// Run: deno test --allow-env supabase/functions
import { strict as assert } from "node:assert";
import { test } from "node:test";

import type { ServiceConfig } from "../_shared/service.ts";
import {
  AUDIO_BUCKET,
  audioPath,
  deleteAudio,
  insertItem,
  type ItemRow,
  readWord,
  recentTexts,
  SIGNED_URL_TTL_SECONDS,
  signAudioUrl,
  signedUrlFrom,
  uploadAudio,
} from "./persist.ts";

const config: ServiceConfig = { url: "https://project.supabase.co", key: "service-key" };
const USER = "8f14e45f-ceea-467e-a8d6-8b0a2f0c9d11";
const ITEM = "3f8a1c2e-0d4b-4e6f-9a7b-1c2d3e4f5a6b";
const WORD = "0b3c6a0e-1111-4c1e-9f00-000000000001";

type Call = { url: string; init?: RequestInit };

async function withFetch<T>(
  respond: (call: Call) => Response | Promise<Response>,
  run: () => Promise<T>,
): Promise<{ result: T; calls: Call[] }> {
  const calls: Call[] = [];
  const original = globalThis.fetch;
  globalThis.fetch = ((url: RequestInfo | URL, init?: RequestInit) => {
    const call = { url: String(url), init };
    calls.push(call);
    return Promise.resolve(respond(call));
  }) as typeof fetch;
  const originalError = console.error;
  console.error = () => {};
  try {
    return { result: await run(), calls };
  } finally {
    globalThis.fetch = original;
    console.error = originalError;
  }
}

const headers = (call: Call) => call.init?.headers as Record<string, string>;

test("audio lives in the caller's folder", () => {
  assert.equal(audioPath(USER, ITEM), `${USER}/${ITEM}.wav`);
  assert.equal(AUDIO_BUCKET, "listening-audio");
  assert.equal(SIGNED_URL_TTL_SECONDS, 21_600);
});

test("a signed path becomes a full Storage URL", () => {
  assert.equal(
    signedUrlFrom(config.url, `/object/sign/listening-audio/${USER}/${ITEM}.wav?token=abc.def`),
    `https://project.supabase.co/storage/v1/object/sign/listening-audio/${USER}/${ITEM}.wav?token=abc.def`,
  );
  assert.equal(
    signedUrlFrom(config.url, "object/sign/x.wav?token=t"),
    "https://project.supabase.co/storage/v1/object/sign/x.wav?token=t",
  );
});

test("recent sentences are read for the caller and the language only", async () => {
  const { result, calls } = await withFetch(
    () => Response.json([{ text: "Hola." }, { text: "" }, { text: null }, { text: "Adiós." }]),
    () => recentTexts(config, USER, "Spanish"),
  );
  assert.deepEqual(result, ["Hola.", "Adiós."]);
  const url = new URL(calls[0].url);
  assert.equal(url.pathname, "/rest/v1/listening_items");
  assert.equal(url.searchParams.get("user_id"), `eq.${USER}`);
  assert.equal(url.searchParams.get("language"), "eq.Spanish");
  assert.equal(url.searchParams.get("select"), "text");
  assert.equal(url.searchParams.get("order"), "created_at.desc");
  assert.equal(url.searchParams.get("limit"), "10");
  assert.equal(headers(calls[0]).Authorization, "Bearer service-key");
  assert.equal(headers(calls[0]).apikey, "service-key");
});

test("a failed read of recent sentences only costs variety", async () => {
  const failed = await withFetch(
    () => new Response("boom", { status: 500 }),
    () => recentTexts(config, USER, "Spanish"),
  );
  assert.deepEqual(failed.result, []);
  const thrown = await withFetch(
    () => {
      throw new TypeError("network down");
    },
    () => recentTexts(config, USER, "Spanish"),
  );
  assert.deepEqual(thrown.result, []);
});

test("the WAV is uploaded to the caller's folder without overwriting", async () => {
  const wav = new Uint8Array([82, 73, 70, 70]);
  const { result, calls } = await withFetch(
    () => Response.json({ Key: "x" }),
    () => uploadAudio(config, audioPath(USER, ITEM), wav),
  );
  assert.ok(result);
  assert.equal(
    calls[0].url,
    `https://project.supabase.co/storage/v1/object/listening-audio/${USER}/${ITEM}.wav`,
  );
  assert.equal(calls[0].init?.method, "POST");
  assert.equal(headers(calls[0])["Content-Type"], "audio/wav");
  assert.equal(headers(calls[0])["x-upsert"], "false");
  assert.equal(calls[0].init?.body, wav);

  const failed = await withFetch(
    () => new Response("exists", { status: 409 }),
    () => uploadAudio(config, "p.wav", wav),
  );
  assert.equal(failed.result, false);
});

test("the signed URL is valid for six hours", async () => {
  const signedPath = `/object/sign/listening-audio/${USER}/${ITEM}.wav?token=jwt`;
  const { result, calls } = await withFetch(
    () => Response.json({ signedURL: signedPath }),
    () => signAudioUrl(config, audioPath(USER, ITEM)),
  );
  assert.equal(result, `https://project.supabase.co/storage/v1${signedPath}`);
  assert.equal(
    calls[0].url,
    `https://project.supabase.co/storage/v1/object/sign/listening-audio/${USER}/${ITEM}.wav`,
  );
  assert.deepEqual(JSON.parse(String(calls[0].init?.body)), { expiresIn: 21_600 });

  const failed = await withFetch(
    () => new Response("no", { status: 400 }),
    () => signAudioUrl(config, "p.wav"),
  );
  assert.equal(failed.result, null);
  const empty = await withFetch(() => Response.json({}), () => signAudioUrl(config, "p.wav"));
  assert.equal(empty.result, null);
});

test("the item row is inserted with the caller's user id", async () => {
  const row: ItemRow = {
    id: ITEM,
    user_id: USER,
    language: "Spanish",
    native_language: "Korean",
    topic: "travel",
    difficulty: 3.4,
    spec: { band: "B1" },
    focus: null,
    text: "Hola.",
    display_text: "Hola.",
    translation: "안녕.",
    units: [],
    features: [],
    voice: "es-es-tutor-12",
    audio_path: audioPath(USER, ITEM),
    audio_duration_ms: 1200,
    vocabulary_id: WORD,
    target: { word: "hola", form: "Hola", display_form: "Hola" },
  };
  const { result, calls } = await withFetch(
    () => new Response(null, { status: 201 }),
    () => insertItem(config, row),
  );
  assert.ok(result);
  assert.equal(calls[0].url, "https://project.supabase.co/rest/v1/listening_items");
  assert.equal(headers(calls[0]).Prefer, "return=minimal");
  assert.deepEqual(JSON.parse(String(calls[0].init?.body)), row);

  const failed = await withFetch(
    () => new Response("violates check constraint", { status: 400 }),
    () => insertItem(config, row),
  );
  assert.equal(failed.result, false);
});

test("an orphaned upload is deleted from the caller's folder", async () => {
  const { calls } = await withFetch(
    () => Response.json({}),
    () => deleteAudio(config, audioPath(USER, ITEM)),
  );
  assert.equal(calls[0].init?.method, "DELETE");
  assert.equal(
    calls[0].url,
    `https://project.supabase.co/storage/v1/object/listening-audio/${USER}/${ITEM}.wav`,
  );
});

test("the deck word is read from the caller's own vocabulary", async () => {
  const { result, calls } = await withFetch(
    () => Response.json([{ word: "  la fecha límite ", language: "es" }]),
    () => readWord(config, USER, WORD),
  );
  assert.deepEqual(result, { found: true, word: "la fecha límite", language: "es" });
  const url = new URL(calls[0].url);
  assert.equal(url.pathname, "/rest/v1/vocabulary_items");
  assert.equal(url.searchParams.get("id"), `eq.${WORD}`);
  assert.equal(url.searchParams.get("user_id"), `eq.${USER}`);
  assert.equal(url.searchParams.get("select"), "word,language");
  assert.equal(headers(calls[0]).Authorization, "Bearer service-key");
});

test("another user's word or a deleted one is not found; a failed read says so", async () => {
  for (const rows of [[], [{ word: " ", language: "es" }], [{ word: "hola" }]]) {
    const { result } = await withFetch(() => Response.json(rows), () => readWord(config, USER, WORD));
    assert.deepEqual(result, { found: false, failed: false }, JSON.stringify(rows));
  }
  const failed = await withFetch(
    () => new Response("boom", { status: 500 }),
    () => readWord(config, USER, WORD),
  );
  assert.deepEqual(failed.result, { found: false, failed: true });
  const thrown = await withFetch(
    () => {
      throw new TypeError("network down");
    },
    () => readWord(config, USER, WORD),
  );
  assert.deepEqual(thrown.result, { found: false, failed: true });
});
