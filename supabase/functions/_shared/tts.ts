// Text-to-speech for listening items (docs/LISTENING.md).
//
// Providers sit behind TtsProvider, so another one can be added per language
// later. The only provider today is Gemini 3.8 Flash TTS:
//
// - It reads its input VERBATIM. Delivery instructions ("speaking slowly")
//   go in speech_metadata.style, never in the text — 3.8 would read them out.
// - Unary requests return a complete WAV (RIFF, 24 kHz, mono, 16-bit), which
//   is stored as is.
// - Voices come from the Extended Voice Library: one standard accent per
//   language, so the learner hears the accent textbooks teach.

import { textResponse } from "./auth.ts";

export type Pace = "slow" | "moderate" | "natural" | "fast";
export const PACES: readonly Pace[] = ["slow", "moderate", "natural", "fast"];

export interface SpeechRequest {
  text: string; // spoken verbatim
  pace: Pace;
  voice: string; // a voice id from VOICES / FALLBACK_VOICES
  language?: string; // the app's language name; calibrates the pace styles
}

export interface SpeechAudio {
  // Backed by a plain ArrayBuffer, so it can be sent as a fetch body.
  wav: Uint8Array<ArrayBuffer>;
  durationMs: number;
}

export type SpeechResult =
  | { ok: true; audio: SpeechAudio }
  | { ok: false; response: Response };

export interface TtsProvider {
  readonly name: string;
  synthesize(request: SpeechRequest): Promise<SpeechResult>;
}

// ---------------------------------------------------------------------------
// Pace and voices
// ---------------------------------------------------------------------------

/**
 * Delivery styles from slowest to fastest; null is the voice's own natural
 * pace (an empty style is what the model does best).
 *
 * Measured with the paid key (2026-11-30), duration relative to natural
 * speech on the same sentence and voice (2–3 runs each, ±10 % run to run):
 *
 *   style                                   Japanese  Spanish  English
 *   "speaking slowly and clearly"             ×1.6     ×2.0     ×1.7
 *   "calm and unhurried"                      ×1.4     ×1.5     ×1.3
 *   (none)                                    ×1.0     ×1.0     ×1.0
 *   "lively, quick conversational pace"       ×0.74    ×0.73    ×0.77
 *
 * Wordings with "clearly" or "slower than normal" all landed on ×1.6–2.0,
 * and "steady, moderate pace" changed nothing, so moderate uses "calm and
 * unhurried". "Brisk, natural native pace" overshot (English 350 wpm).
 */
const STYLE_LADDER: readonly (string | null)[] = [
  "speaking very slowly and clearly, with short pauses between phrases",
  "speaking slowly and clearly",
  "calm and unhurried",
  null,
  "lively, quick conversational pace",
];

/** Position of each pace on [STYLE_LADDER] (index 0 is only reached by a shift). */
const PACE_STEP: Readonly<Record<Pace, number>> = {
  slow: 1,
  moderate: 2,
  natural: 3,
  fast: 4,
};

/**
 * Languages whose voices speak a step faster than the others, so every pace
 * uses the next slower style. Gemini's General American voices read a
 * 16-word sentence at 213–290 wpm with no style (2026-11-30), against
 * ~175 wpm for Spanish; shifted, English measures slow 89–116, moderate
 * 116–126, natural 173–176, fast 213–234 wpm. Other languages are not
 * measured.
 */
const SLOWER_STEPS: Readonly<Record<string, number>> = { English: 1 };

/** The speech_metadata.style for [pace] in [language], or null for none. */
export function styleForPace(pace: Pace, language = ""): string | null {
  const step = PACE_STEP[pace] - (SLOWER_STEPS[language] ?? 0);
  return STYLE_LADDER[Math.max(0, step)];
}

/**
 * Standard-accent voices from the Extended Voice Library, keyed by the app's
 * language names. "Conversational / Edu" voices where the library has them,
 * women and men mixed. Russian and Mandarin have only two voices each.
 */
export const VOICES: Readonly<Record<string, readonly string[]>> = {
  // General American: the calmest of the measured voices (natural pace
  // 220–245 wpm; achird 290 and umbriel 276 were dropped as too fast)
  English: ["erinome", "sadaltager", "despina", "schedar"],
  // Castilian Spanish (the library has no Latin American Spanish voices)
  Spanish: ["es-es-tutor-12", "es-es-podcaster-7", "es-es-training-12", "es-es-assistant-3"],
  // Paris French
  French: ["fr-fr-assistant-1", "fr-fr-assistant-2", "fr-fr-assistant-3", "fr-fr-tutor-10"],
  German: ["de-de-tutor-2", "de-de-assistant-1", "de-de-assistant-4", "de-de-assistant-10"],
  // Tokyo Japanese
  Japanese: ["ja-jp-tutor-3", "ja-jp-tutor-4", "ja-jp-assistant-4", "ja-jp-assistant-12"],
  // Mandarin
  Chinese: ["zh-cn-techagent-1", "zh-cn-concierge-1"],
  // Seoul Korean
  Korean: ["ko-kr-tutor-3", "ko-kr-tutor-12", "ko-kr-assistant-7", "ko-kr-assistant-1"],
  Italian: ["it-it-tutor-7", "it-it-tutor-2", "it-it-assistant-5", "it-it-assistant-7"],
  // Brazilian Portuguese
  Portuguese: ["pt-br-assistant-5", "pt-br-assistant-11", "pt-br-assistant-1", "pt-br-assistant-2"],
  Russian: ["ru-ru-podcaster-1", "ru-ru-concierge-1"],
};

/** Multilingual prebuilt voices for a language without a curated list. */
export const FALLBACK_VOICES: readonly string[] = ["kore", "puck", "erinome", "achird"];

/** 32-bit FNV-1a: a stable, well-spread hash of [text]. */
export function fnv1a(text: string): number {
  let hash = 0x811c9dc5;
  for (const byte of new TextEncoder().encode(text)) {
    hash ^= byte;
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash >>> 0;
}

/**
 * The voice for one item: the same [seed] (the item id) always gets the same
 * voice, and different items spread over the language's voices.
 */
export function pickVoice(language: string, seed: string): string {
  const voices = VOICES[language] ?? FALLBACK_VOICES;
  return voices[fnv1a(seed) % voices.length];
}

// ---------------------------------------------------------------------------
// WAV and response parsing
// ---------------------------------------------------------------------------

function ascii(bytes: Uint8Array, offset: number, length: number): string {
  return String.fromCharCode(...bytes.subarray(offset, offset + length));
}

/**
 * Duration of a PCM WAV file in milliseconds, or null when [wav] is not a
 * RIFF/WAVE file with a format and a data chunk. A data size of 0 or one
 * past the end (streamed WAVs) counts the bytes that are actually there.
 */
export function wavDurationMs(wav: Uint8Array): number | null {
  if (wav.length < 44) return null;
  if (ascii(wav, 0, 4) !== "RIFF" || ascii(wav, 8, 4) !== "WAVE") return null;

  const view = new DataView(wav.buffer, wav.byteOffset, wav.byteLength);
  let byteRate = 0;
  let offset = 12;
  while (offset + 8 <= wav.length) {
    const id = ascii(wav, offset, 4);
    const size = view.getUint32(offset + 4, true);
    const body = offset + 8;
    if (id === "fmt " && body + 16 <= wav.length) {
      byteRate = view.getUint32(body + 8, true);
    } else if (id === "data") {
      if (byteRate <= 0) return null;
      const available = wav.length - body;
      const dataSize = size === 0 || size > available ? available : size;
      return Math.round((dataSize * 1000) / byteRate);
    }
    // Chunks are word-aligned: an odd size is followed by a pad byte.
    offset = body + size + (size % 2);
  }
  return null;
}

/**
 * The base64 audio of an Interactions API response: the last audio block of
 * the model output (`steps[].content[]` with `type: "audio"`).
 */
export function extractAudioBase64(response: unknown): string | null {
  const steps = (response as { steps?: unknown })?.steps;
  if (!Array.isArray(steps)) return null;
  let data: string | null = null;
  for (const step of steps) {
    const content = (step as { content?: unknown })?.content;
    if (!Array.isArray(content)) continue;
    for (const block of content) {
      const audio = block as { type?: unknown; data?: unknown };
      if (audio?.type === "audio" && typeof audio.data === "string" && audio.data) {
        data = audio.data;
      }
    }
  }
  return data;
}

export function decodeBase64(base64: string): Uint8Array<ArrayBuffer> {
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

// ---------------------------------------------------------------------------
// Gemini 3.8 Flash TTS
// ---------------------------------------------------------------------------

export const GEMINI_TTS_MODEL = "gemini-3.8-flash-tts";
export const GEMINI_INTERACTIONS_URL =
  "https://generativelanguage.googleapis.com/v1beta/interactions";

/** The Interactions API body for one single-speaker synthesis. */
export function buildGeminiSpeechBody(
  request: SpeechRequest,
): Record<string, unknown> {
  const style = styleForPace(request.pace, request.language);
  const content: Record<string, unknown> = { type: "text", text: request.text };
  if (style) content.annotations = [{ type: "speech_metadata", style }];
  return {
    model: GEMINI_TTS_MODEL,
    input: [{ type: "user_input", content: [content] }],
    response_format: { type: "audio" },
    generation_config: { speech_config: [{ voice: request.voice }] },
  };
}

function isTimeout(error: unknown): boolean {
  return error instanceof DOMException &&
    (error.name === "TimeoutError" || error.name === "AbortError");
}

function fail(message: string, status: number): SpeechResult {
  return { ok: false, response: textResponse(message, status) };
}

export class GeminiTts implements TtsProvider {
  readonly name = "gemini";

  constructor(
    private readonly apiKey: string,
    private readonly timeoutMs = 30_000,
    private readonly url = GEMINI_INTERACTIONS_URL,
  ) {}

  /** 504 when [timeoutMs] elapses, 502 for any other failure. */
  async synthesize(request: SpeechRequest): Promise<SpeechResult> {
    let json: unknown;
    try {
      const res = await fetch(this.url, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": this.apiKey,
        },
        body: JSON.stringify(buildGeminiSpeechBody(request)),
        // Covers reading the response body too, not just the headers.
        signal: AbortSignal.timeout(this.timeoutMs),
      });
      if (!res.ok) {
        console.error("Gemini TTS error:", res.status, await res.text());
        // A quota hit (the free tier allows 10 requests a day) is told apart
        // in the message so it is recognisable in the app's error and logs.
        return fail(res.status === 429 ? "TTS rate limit exceeded" : "TTS service error", 502);
      }
      json = await res.json();
    } catch (error) {
      if (isTimeout(error)) {
        console.error(`Gemini TTS timed out after ${this.timeoutMs}ms`);
        return fail("TTS service timeout", 504);
      }
      console.error("Gemini TTS request failed:", error);
      return fail("TTS service error", 502);
    }

    const base64 = extractAudioBase64(json);
    if (!base64) {
      console.error("Gemini TTS returned no audio:", JSON.stringify(json).slice(0, 500));
      return fail("TTS returned no audio", 502);
    }
    let wav: Uint8Array<ArrayBuffer>;
    try {
      wav = decodeBase64(base64);
    } catch {
      return fail("TTS returned invalid audio", 502);
    }
    const durationMs = wavDurationMs(wav);
    if (durationMs === null || durationMs <= 0) {
      console.error("Gemini TTS audio is not a WAV file");
      return fail("TTS returned invalid audio", 502);
    }
    return { ok: true, audio: { wav, durationMs } };
  }
}
