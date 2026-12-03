import "jsr:@supabase/functions-js@2/edge-runtime.d.ts";

import { requireUser, textResponse } from "../_shared/auth.ts";
import { normalizeLanguage } from "../_shared/language.ts";
import { chatJson } from "../_shared/openai.ts";
import { serviceConfig } from "../_shared/service.ts";
import { GeminiTts, pickVoice } from "../_shared/tts.ts";
import {
  audioPath,
  deleteAudio,
  insertItem,
  readWord,
  recentTexts,
  signAudioUrl,
  uploadAudio,
} from "./persist.ts";
import {
  buildItemRequest,
  buildRetryRequest,
  findTarget,
  keptItem,
  lengthCorrection,
  lengthFits,
  measureLength,
  normalizeItem,
  parseGenerateRequest,
  problemCorrection,
  targetCorrection,
} from "./prompt.ts";

// One item takes ~10 s (text ~3–6 s, speech ~5 s). The budget keeps the worst
// case (a slow first reply, a retry, then speech) under a minute:
const OPENAI_TIMEOUT_MS = 25_000;
// A retry happens only while the first reply came back quickly, with a
// shorter timeout of its own.
const RETRY_WITHIN_MS = 15_000;
const RETRY_TIMEOUT_MS = 12_000;
const TTS_TIMEOUT_MS = 20_000;

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return textResponse("Method not allowed", 405);

  // 1. Who is calling? Only signed-in users may spend OpenAI and Gemini credit.
  const auth = await requireUser(req);
  if (auth instanceof Response) return auth;

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return textResponse("Invalid JSON body", 400);
  }
  const parsed = parseGenerateRequest(body);
  if (!parsed.ok) return textResponse(parsed.error, 400);
  const input = parsed.value;

  const openaiKey = Deno.env.get("OPENAI_API_KEY");
  const geminiKey = Deno.env.get("GEMINI_API_KEY");
  const service = serviceConfig();
  if (!openaiKey || !geminiKey || !service) {
    return textResponse("Server configuration error", 500);
  }

  const itemId = crypto.randomUUID();
  const started = Date.now();

  // 2. The learner's deck word (v2), from the caller's own vocabulary, and
  //    the recent sentences not to repeat.
  const [avoid, read] = await Promise.all([
    recentTexts(service, auth.userId, input.language),
    input.vocabulary_id ? readWord(service, auth.userId, input.vocabulary_id) : null,
  ]);
  let word: string | null = null;
  if (read) {
    if (!read.found) {
      return read.failed
        ? textResponse("Database read failed", 500)
        : textResponse("Vocabulary item not found", 404);
    }
    if (normalizeLanguage(read.language) !== input.language) {
      return textResponse("The word is not in the item's language", 400);
    }
    word = read.word;
  }

  // 3. Write the text to the app's spec.
  const request = buildItemRequest(input, itemId, avoid, word);
  const first = await chatJson({ apiKey: openaiKey, timeoutMs: OPENAI_TIMEOUT_MS, body: request });
  if (!first.ok) return first.response;

  let result = normalizeItem(first.json, input.language);
  const corrections: string[] = [];
  if (!result.ok) {
    corrections.push(problemCorrection(result.error));
  } else {
    const measured = measureLength(result.value.text, input.spec.length_unit);
    if (!lengthFits(measured, input.spec)) {
      corrections.push(lengthCorrection(measured, input.spec));
    }
    if (word && !findTarget(result.value)) corrections.push(targetCorrection(word));
  }

  // One retry, stating what was wrong. A usable first reply is kept if the
  // retry fails (a sentence slightly off in length beats no sentence), and
  // so is a first reply that carries the word when the retry does not.
  if (corrections.length > 0 && Date.now() - started < RETRY_WITHIN_MS) {
    const second = await chatJson({
      apiKey: openaiKey,
      timeoutMs: RETRY_TIMEOUT_MS,
      body: buildRetryRequest(request, first.content, corrections.join("\n")),
    });
    if (second.ok) {
      const retried = normalizeItem(second.json, input.language);
      if (!retried.ok) console.error("Retried item still unusable:", retried.error);
      result = keptItem(result, retried, word !== null);
    } else {
      console.error("Item retry failed with status", second.response.status);
    }
  }
  if (!result.ok) {
    console.error("Unusable item:", result.error, first.content);
    return textResponse("Invalid AI response format", 502);
  }
  const item = result.value;

  // A sentence without the learner's word is never served: the app picks
  // another word and asks again.
  const target = word ? findTarget(item) : null;
  if (word && !target) {
    console.error("Target word not used:", word, "/", item.target_form, "/", item.text);
    return textResponse("Target word not used", 422);
  }

  const measured = measureLength(item.text, input.spec.length_unit);
  if (!lengthFits(measured, input.spec)) {
    console.warn(
      `Item length ${measured} ${input.spec.length_unit} outside ` +
        `${input.spec.min_length}–${input.spec.max_length}; kept`,
    );
  }

  // 4. Speak it.
  const voice = pickVoice(input.language, itemId);
  const speech = await new GeminiTts(geminiKey, TTS_TIMEOUT_MS).synthesize({
    text: item.text,
    pace: input.spec.pace,
    voice,
    language: input.language,
  });
  if (!speech.ok) return speech.response;

  // 5. Store the audio, then the item (scoped to the caller).
  const path = audioPath(auth.userId, itemId);
  if (!await uploadAudio(service, path, speech.audio.wav)) {
    return textResponse("Audio upload failed", 500);
  }
  const stored = await insertItem(service, {
    id: itemId,
    user_id: auth.userId,
    language: input.language,
    native_language: input.native_language,
    topic: input.topic,
    difficulty: input.difficulty,
    spec: { ...input.spec },
    focus: input.focus,
    text: item.text,
    display_text: item.display_text,
    translation: item.translation,
    units: item.units,
    features: item.features,
    voice,
    audio_path: path,
    audio_duration_ms: speech.audio.durationMs,
    vocabulary_id: word ? input.vocabulary_id : null,
    target: word && target ? { word, ...target } : null,
  });
  if (!stored) {
    await deleteAudio(service, path);
    return textResponse("Database write failed", 500);
  }

  const audioUrl = await signAudioUrl(service, path);
  if (!audioUrl) return textResponse("Audio signing failed", 500);

  return new Response(
    JSON.stringify({
      item_id: itemId,
      language: input.language,
      topic: input.topic,
      difficulty: input.difficulty,
      text: item.text,
      display_text: item.display_text,
      translation: item.translation,
      units: item.units,
      features: item.features,
      voice,
      audio_url: audioUrl,
      audio_path: path,
      audio_duration_ms: speech.audio.durationMs,
      target: word && target ? { vocabulary_id: input.vocabulary_id, word, ...target } : null,
    }),
    { headers: { "Content-Type": "application/json" } },
  );
});
