// Run: deno test --allow-env supabase/functions
import { strict as assert } from "node:assert";
import { test } from "node:test";

import type { ServiceConfig } from "../_shared/service.ts";
import { readWords, writeLevels } from "./persist.ts";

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

test("levels are written one band at a time, only where none is set", async () => {
  const { result, calls } = await withFetch(
    (call) => {
      const band = JSON.parse(String(call.init?.body)).cefr_band;
      // ID_C was tagged by generate-explanation meanwhile: not returned.
      return Response.json(band === 3 ? [{ id: ID_A }] : [{ id: ID_B }]);
    },
    () =>
      writeLevels(config, USER, [
        { vocabulary_id: ID_A, cefr_band: 3 },
        { vocabulary_id: ID_B, cefr_band: 1 },
        { vocabulary_id: ID_C, cefr_band: 3 },
      ]),
  );
  assert.deepEqual(result, [
    { vocabulary_id: ID_A, cefr_band: 3 },
    { vocabulary_id: ID_B, cefr_band: 1 },
  ]);
  assert.equal(calls.length, 2);

  const first = new URL(calls[0].url);
  assert.equal(calls[0].init?.method, "PATCH");
  assert.equal(first.searchParams.get("id"), `in.(${ID_A},${ID_C})`);
  assert.equal(first.searchParams.get("user_id"), `eq.${USER}`);
  assert.equal(first.searchParams.get("cefr_band"), "is.null");
  assert.equal(first.searchParams.get("select"), "id");
  assert.equal(headers(calls[0]).Prefer, "return=representation");
  assert.deepEqual(JSON.parse(String(calls[0].init?.body)), { cefr_band: 3 });
  assert.equal(new URL(calls[1].url).searchParams.get("id"), `in.(${ID_B})`);
});

test("a failed band leaves only its own words untagged", async () => {
  const { result } = await withFetch(
    (call) =>
      JSON.parse(String(call.init?.body)).cefr_band === 3
        ? new Response("boom", { status: 500 })
        : Response.json([{ id: ID_B }]),
    () =>
      writeLevels(config, USER, [
        { vocabulary_id: ID_A, cefr_band: 3 },
        { vocabulary_id: ID_B, cefr_band: 1 },
      ]),
  );
  assert.deepEqual(result, [{ vocabulary_id: ID_B, cefr_band: 1 }]);
});

test("nothing to write makes no request", async () => {
  const { result, calls } = await withFetch(
    () => Response.json([]),
    () => writeLevels(config, USER, []),
  );
  assert.deepEqual(result, []);
  assert.equal(calls.length, 0);
});
