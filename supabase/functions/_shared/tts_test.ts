// Run: deno test --allow-env supabase/functions
import { strict as assert } from "node:assert";
import { test } from "node:test";

import {
  buildGeminiSpeechBody,
  decodeBase64,
  extractAudioBase64,
  FALLBACK_VOICES,
  GEMINI_TTS_MODEL,
  GeminiTts,
  PACES,
  pickVoice,
  styleForPace,
  VOICES,
  wavDurationMs,
} from "./tts.ts";

// A PCM WAV file: [samples] 16-bit mono samples at [sampleRate], optionally
// with a LIST chunk before the data and a custom data size field.
function wav(
  samples: number,
  { sampleRate = 24_000, listChunk = false, dataSize }: {
    sampleRate?: number;
    listChunk?: boolean;
    dataSize?: number;
  } = {},
): Uint8Array<ArrayBuffer> {
  const data = samples * 2;
  const extra = listChunk ? 12 : 0;
  const bytes = new Uint8Array(44 + extra + data);
  const view = new DataView(bytes.buffer);
  const put = (offset: number, text: string) =>
    [...text].forEach((c, i) => (bytes[offset + i] = c.charCodeAt(0)));
  put(0, "RIFF");
  view.setUint32(4, 36 + extra + data, true);
  put(8, "WAVE");
  put(12, "fmt ");
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true); // PCM
  view.setUint16(22, 1, true); // mono
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * 2, true); // byte rate
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  let offset = 36;
  if (listChunk) {
    put(offset, "LIST");
    view.setUint32(offset + 4, 4, true);
    offset += 12;
  }
  put(offset, "data");
  view.setUint32(offset + 4, dataSize ?? data, true);
  return bytes;
}

const base64 = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes));

const interaction = (data: string | null) => ({
  id: "interaction-1",
  status: "completed",
  steps: [
    { type: "user_input", content: [{ type: "text", text: "Hola" }] },
    {
      type: "model_output",
      content: data === null ? [] : [{ type: "audio", mime_type: "audio/wav", data }],
    },
  ],
});

type FetchStub = (input: RequestInfo | URL, init?: RequestInit) => Promise<Response>;

async function withFetch<T>(stub: FetchStub, run: () => Promise<T>): Promise<T> {
  const original = globalThis.fetch;
  globalThis.fetch = stub as typeof fetch;
  const originalError = console.error;
  console.error = () => {};
  try {
    return await run();
  } finally {
    globalThis.fetch = original;
    console.error = originalError;
  }
}

test("only natural speech goes without a style", () => {
  assert.equal(styleForPace("natural"), null);
  assert.equal(styleForPace("natural", "Spanish"), null);
  for (const pace of PACES.filter((p) => p !== "natural")) {
    const style = styleForPace(pace, "Japanese");
    assert.ok(style && style.length > 0, pace);
  }
  assert.equal(styleForPace("slow"), "speaking slowly and clearly");
  assert.equal(styleForPace("moderate"), "calm and unhurried");
  assert.equal(styleForPace("fast"), "lively, quick conversational pace");
  // "clearly" made a "moderate" sentence as slow as a "slow" one (measured).
  assert.ok(!styleForPace("moderate")!.includes("clearly"));
});

test("every pace gets its own style, slowest to fastest", () => {
  for (const language of ["Spanish", "Japanese", "English", "Korean"]) {
    const styles = PACES.map((pace) => styleForPace(pace, language));
    assert.equal(new Set(styles).size, PACES.length, language);
  }
});

test("English voices speak a step faster, so English uses the next slower style", () => {
  // Measured 2026-11-30: no style ≈ 213–290 wpm in English vs ≈ 175 in Spanish.
  assert.equal(styleForPace("fast", "English"), null);
  assert.equal(styleForPace("natural", "English"), styleForPace("moderate", "Spanish"));
  assert.equal(styleForPace("moderate", "English"), styleForPace("slow", "Spanish"));
  assert.match(styleForPace("slow", "English")!, /very slowly/);
  // Other languages are not shifted.
  assert.equal(styleForPace("fast", "German"), styleForPace("fast"));
});

test("the speech body reads the text verbatim and puts the pace in metadata", () => {
  const natural = buildGeminiSpeechBody({ text: "Hola, ¿qué tal?", pace: "natural", voice: "v1" });
  assert.deepEqual(natural, {
    model: GEMINI_TTS_MODEL,
    input: [{ type: "user_input", content: [{ type: "text", text: "Hola, ¿qué tal?" }] }],
    response_format: { type: "audio" },
    generation_config: { speech_config: [{ voice: "v1" }] },
  });

  const slow = buildGeminiSpeechBody({ text: "Hola", pace: "slow", voice: "v2" });
  const content = (slow.input as { content: Record<string, unknown>[] }[])[0].content[0];
  assert.equal(content.text, "Hola");
  assert.deepEqual(content.annotations, [
    { type: "speech_metadata", style: "speaking slowly and clearly" },
  ]);

  // The language calibrates the style: natural English is slowed a step.
  const english = buildGeminiSpeechBody({
    text: "Hello",
    pace: "natural",
    voice: "erinome",
    language: "English",
  });
  const englishContent =
    (english.input as { content: Record<string, unknown>[] }[])[0].content[0];
  assert.equal(englishContent.text, "Hello");
  assert.deepEqual(englishContent.annotations, [
    { type: "speech_metadata", style: "calm and unhurried" },
  ]);
});

test("every app language has its own voices, all distinct", () => {
  const languages = [
    "English",
    "Spanish",
    "French",
    "German",
    "Japanese",
    "Chinese",
    "Korean",
    "Italian",
    "Portuguese",
    "Russian",
  ];
  for (const language of languages) {
    const voices = VOICES[language];
    assert.ok(voices && voices.length >= 2, language);
    assert.equal(new Set(voices).size, voices.length, language);
    for (const voice of voices) assert.equal(voice, voice.toLowerCase());
  }
  assert.ok(VOICES.Japanese.every((voice) => voice.startsWith("ja-jp-")));
  assert.ok(VOICES.Spanish.every((voice) => voice.startsWith("es-es-")));
});

test("the voice is stable per item and spread over the language's voices", () => {
  const seed = "3f8a1c2e-0d4b-4e6f-9a7b-1c2d3e4f5a6b";
  assert.equal(pickVoice("Japanese", seed), pickVoice("Japanese", seed));
  const picked = new Set(
    Array.from({ length: 40 }, (_, i) => pickVoice("Japanese", `item-${i}`)),
  );
  assert.ok(picked.size >= 3, `only ${picked.size} voices used`);
  for (const voice of picked) assert.ok(VOICES.Japanese.includes(voice));
});

test("a language without a voice list falls back to multilingual voices", () => {
  assert.ok(FALLBACK_VOICES.includes(pickVoice("Klingon", "seed")));
});

test("the WAV duration comes from the byte rate and the data chunk", () => {
  assert.equal(wavDurationMs(wav(24_000)), 1000);
  assert.equal(wavDurationMs(wav(36_000)), 1500);
  assert.equal(wavDurationMs(wav(16_000, { sampleRate: 16_000 })), 1000);
  // Chunks before the data chunk are skipped.
  assert.equal(wavDurationMs(wav(24_000, { listChunk: true })), 1000);
  // Streamed WAVs leave the size unset (0) or too large: count what is there.
  assert.equal(wavDurationMs(wav(12_000, { dataSize: 0 })), 500);
  assert.equal(wavDurationMs(wav(12_000, { dataSize: 0xffffffff })), 500);
});

test("anything that is not a WAV file has no duration", () => {
  assert.equal(wavDurationMs(new Uint8Array(10)), null);
  const notRiff = wav(100);
  notRiff[0] = "X".charCodeAt(0);
  assert.equal(wavDurationMs(notRiff), null);
  assert.equal(wavDurationMs(new TextEncoder().encode("RIFF....WAVE" + " ".repeat(40))), null);
});

test("the audio is the last audio block of the model output", () => {
  const response = interaction("Zmlyc3Q=");
  (response.steps[1].content as unknown[]).push({ type: "audio", data: "c2Vjb25k" });
  assert.equal(extractAudioBase64(response), "c2Vjb25k");
  assert.equal(extractAudioBase64(interaction(null)), null);
  assert.equal(extractAudioBase64({}), null);
  assert.equal(extractAudioBase64(null), null);
  assert.deepEqual(decodeBase64("AAEC/w=="), new Uint8Array([0, 1, 2, 255]));
});

test("synthesize returns the WAV and its duration, and sends the key", async () => {
  const audio = wav(2_400); // 100 ms
  let sent: { url: string; init?: RequestInit } | undefined;
  const result = await withFetch((url, init) => {
    sent = { url: String(url), init };
    return Promise.resolve(Response.json(interaction(base64(audio))));
  }, () => new GeminiTts("gemini-test-key").synthesize({
    text: "こんにちは",
    pace: "slow",
    voice: "ja-jp-tutor-3",
  }));

  assert.ok(result.ok);
  assert.equal(result.audio.durationMs, 100);
  assert.deepEqual(result.audio.wav, audio);
  assert.match(sent!.url, /\/v1beta\/interactions$/);
  assert.equal((sent!.init?.headers as Record<string, string>)["x-goog-api-key"], "gemini-test-key");
  assert.ok(sent!.init?.signal instanceof AbortSignal);
  const body = JSON.parse(String(sent!.init?.body));
  assert.equal(body.model, GEMINI_TTS_MODEL);
  assert.equal(body.generation_config.speech_config[0].voice, "ja-jp-tutor-3");
});

test("synthesize maps provider errors to 502 and the timeout to 504", async () => {
  const request = { text: "Hi", pace: "natural" as const, voice: "erinome" };

  const httpError = await withFetch(
    () => Promise.resolve(new Response("internal", { status: 500 })),
    () => new GeminiTts("k").synthesize(request),
  );
  assert.ok(!httpError.ok);
  assert.equal(httpError.response.status, 502);
  assert.equal(await httpError.response.text(), "TTS service error");

  const quota = await withFetch(
    () => Promise.resolve(new Response("Rate limit exceeded", { status: 429 })),
    () => new GeminiTts("k").synthesize(request),
  );
  assert.ok(!quota.ok);
  assert.equal(quota.response.status, 502);
  assert.equal(await quota.response.text(), "TTS rate limit exceeded");

  const noAudio = await withFetch(
    () => Promise.resolve(Response.json(interaction(null))),
    () => new GeminiTts("k").synthesize(request),
  );
  assert.ok(!noAudio.ok);
  assert.equal(noAudio.response.status, 502);

  const notWav = await withFetch(
    () => Promise.resolve(Response.json(interaction(btoa("not a wav file at all")))),
    () => new GeminiTts("k").synthesize(request),
  );
  assert.ok(!notWav.ok);
  assert.equal(notWav.response.status, 502);

  const timeout = await withFetch(
    (_url, init) =>
      new Promise((_resolve, reject) => {
        init?.signal?.addEventListener("abort", () => reject(init.signal!.reason));
      }),
    () => new GeminiTts("k", 10).synthesize(request),
  );
  assert.ok(!timeout.ok);
  assert.equal(timeout.response.status, 504);
});
