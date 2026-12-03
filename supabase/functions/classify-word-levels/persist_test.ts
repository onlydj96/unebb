// Run: deno test --allow-env supabase/functions
import { strict as assert } from "node:assert";
import { test } from "node:test";

import type { ServiceConfig } from "../_shared/service.ts";
import { readWords, writeLevels } from "./persist.ts";
import type { WordRow } from "./prompt.ts";

const config: ServiceConfig = { url: "https://project.supabase.co", key: "service-key" };
const USER = "8f14e45f-ceea-467e-a8d6-8b0a2f0c9d11";
const ID_A = "0b3c6a0e-1111-4c1e-9f00-000000000001";
const ID_B = "0b3c6a0e-1111-4c1e-9f00-000000000002";
const ID_C = "0b3c6a0e-1111-4c1e-9f00-000000000003";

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

test("the caller's requested words are read with their level", async () => {
  const { result, calls } = await withFetch(
    () =>
      Response.json([
        { id: ID_A, word: "deadline", language: "English", cefr_band: null },
        { id: ID_B, word: "friend", language: "English", cefr_band: 1 },
        { id: ID_C, word: "  ", language: "English", cefr_band: null }, // nothing to classify
        { id: ID_C, word: "友達", cefr_band: 2 }, // no language
        { id: ID_C, word: "odd", language: "English", cefr_band: 9 }, // not a band
      ]),
    () => readWords(config, USER, [ID_A, ID_B, ID_C]),
  );
  assert.deepEqual(result, [
    { id: ID_A, word: "deadline", language: "English", cefr_band: null },
    { id: ID_B, word: "friend", language: "English", cefr_band: 1 },
    { id: ID_C, word: "odd", language: "English", cefr_band: null },
  ]);
  const url = new URL(calls[0].url);
  assert.equal(url.pathname, "/rest/v1/vocabulary_items");
  assert.equal(url.searchParams.get("id"), `in.(${ID_A},${ID_B},${ID_C})`);
  assert.equal(url.searchParams.get("user_id"), `eq.${USER}`);
  // Every requested word, tagged or not: tagged ones go back to the app.
  assert.equal(url.searchParams.get("cefr_band"), null);
  assert.equal(url.searchParams.get("select"), "id,word,language,cefr_band");
  assert.equal(headers(calls[0]).Authorization, "Bearer service-key");
});

test("a failed read is reported, not mistaken for 'nothing to tag'", async () => {
  const failed = await withFetch(
    () => new Response("boom", { status: 500 }),
    () => readWords(config, USER, [ID_A]),
  );
  assert.equal(failed.result, null);
  const thrown = await withFetch(
    () => {
      throw new TypeError("network down");
    },
    () => readWords(config, USER, [ID_A]),
  );
  assert.equal(thrown.result, null);
});

// The classified rows, as read.
const classified: WordRow[] = [
  { id: ID_A, word: "deadline", language: "English" },
  { id: ID_B, word: "rock & roll #1+", language: "ja" },
  { id: ID_C, word: "friend", language: "English" },
];
const idOf = (call: Call) => new URL(call.url).searchParams.get("id")?.replace("eq.", "");

test("each level goes on its own word, only while it has none and is unchanged", async () => {
  const { result, calls } = await withFetch(
    // ID_C was tagged, edited or deleted meanwhile: no row.
    (call) => Response.json(idOf(call) === ID_C ? [] : [{ id: idOf(call) }]),
    () =>
      writeLevels(config, USER, [
        { vocabulary_id: ID_A, cefr_band: 3 },
        { vocabulary_id: ID_B, cefr_band: 1 },
        { vocabulary_id: ID_C, cefr_band: 3 },
      ], classified),
  );
  assert.deepEqual(result, [
    { vocabulary_id: ID_A, cefr_band: 3 },
    { vocabulary_id: ID_B, cefr_band: 1 },
  ]);
  assert.equal(calls.length, 3);

  const first = new URL(calls[0].url);
  assert.equal(calls[0].init?.method, "PATCH");
  assert.equal(first.searchParams.get("id"), `eq.${ID_A}`);
  assert.equal(first.searchParams.get("user_id"), `eq.${USER}`);
  assert.equal(first.searchParams.get("cefr_band"), "is.null");
  // The spelling and language it was classified under: a word edited
  // meanwhile lost its level and is classified again.
  assert.equal(first.searchParams.get("word"), "eq.deadline");
  assert.equal(first.searchParams.get("language"), "eq.English");
  assert.equal(first.searchParams.get("select"), "id");
  assert.equal(headers(calls[0]).Prefer, "return=representation");
  assert.deepEqual(JSON.parse(String(calls[0].init?.body)), { cefr_band: 3 });

  // As stored (an ISO code too), and encoded: "&", "#" and "+" stay text.
  const second = new URL(calls[1].url);
  assert.equal(second.searchParams.get("word"), "eq.rock & roll #1+");
  assert.equal(second.searchParams.get("language"), "eq.ja");
  assert.equal(second.searchParams.get("select"), "id");
  assert.deepEqual(JSON.parse(String(calls[1].init?.body)), { cefr_band: 1 });
});

test("a failed write leaves only its own word untagged", async () => {
  const { result } = await withFetch(
    (call) =>
      idOf(call) === ID_A ? new Response("boom", { status: 500 }) : Response.json([{ id: ID_B }]),
    () =>
      writeLevels(config, USER, [
        { vocabulary_id: ID_A, cefr_band: 3 },
        { vocabulary_id: ID_B, cefr_band: 1 },
      ], classified),
  );
  assert.deepEqual(result, [{ vocabulary_id: ID_B, cefr_band: 1 }]);
});

test("only a write that failed everywhere is reported", async () => {
  const levels = [
    { vocabulary_id: ID_A, cefr_band: 3 },
    { vocabulary_id: ID_B, cefr_band: 1 },
  ];
  const failed = await withFetch(
    () => new Response("boom", { status: 500 }),
    () => writeLevels(config, USER, levels, classified),
  );
  assert.equal(failed.result, null);
  const thrown = await withFetch(
    () => {
      throw new TypeError("network down");
    },
    () => writeLevels(config, USER, levels, classified),
  );
  assert.equal(thrown.result, null);
  // Every word edited meanwhile: nothing written, nothing failed.
  const edited = await withFetch(
    () => Response.json([]),
    () => writeLevels(config, USER, levels, classified),
  );
  assert.deepEqual(edited.result, []);
});

test("nothing to write makes no request", async () => {
  const { result, calls } = await withFetch(
    () => Response.json([]),
    async () => [
      await writeLevels(config, USER, [], classified),
      // A level for a word that was not classified.
      await writeLevels(config, USER, [{ vocabulary_id: ID_A, cefr_band: 2 }], []),
    ],
  );
  assert.deepEqual(result, [[], []]);
  assert.equal(calls.length, 0);
});
