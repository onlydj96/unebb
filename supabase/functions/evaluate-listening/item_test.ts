// Run: deno test --allow-env supabase/functions
import { strict as assert } from "node:assert";
import { test } from "node:test";

import type { ServiceConfig } from "../_shared/service.ts";
import { loadItem } from "./item.ts";

const config: ServiceConfig = { url: "https://project.supabase.co", key: "service-key" };
const USER = "8f14e45f-ceea-467e-a8d6-8b0a2f0c9d11";
const ITEM = "3f8a1c2e-0d4b-4e6f-9a7b-1c2d3e4f5a6b";

const row = {
  language: "Spanish",
  native_language: "Korean",
  text: "Hola, amigo.",
  translation: "안녕, 친구.",
  units: [
    { id: "u1", source: "Hola", meaning: "안녕", importance: "core" },
    { id: "u2", source: "amigo", meaning: "친구", importance: "detail" },
  ],
};

async function withFetch<T>(
  respond: () => Response,
  run: () => Promise<T>,
): Promise<{ result: T; urls: string[] }> {
  const urls: string[] = [];
  const original = globalThis.fetch;
  globalThis.fetch = ((url: RequestInfo | URL) => {
    urls.push(String(url));
    return Promise.resolve(respond());
  }) as typeof fetch;
  const originalError = console.error;
  console.error = () => {};
  try {
    return { result: await run(), urls };
  } finally {
    globalThis.fetch = original;
    console.error = originalError;
  }
}

test("the item is read for the caller only", async () => {
  const { result, urls } = await withFetch(() => Response.json([row]), () =>
    loadItem(config, USER, ITEM));
  assert.ok(result.ok);
  assert.deepEqual(result.item, row);
  const url = new URL(urls[0]);
  assert.equal(url.pathname, "/rest/v1/listening_items");
  assert.equal(url.searchParams.get("id"), `eq.${ITEM}`);
  assert.equal(url.searchParams.get("user_id"), `eq.${USER}`);
  assert.equal(
    url.searchParams.get("select"),
    "language,native_language,text,translation,units",
  );
});

test("another learner's item (or none) is not found", async () => {
  const { result } = await withFetch(() => Response.json([]), () => loadItem(config, USER, ITEM));
  assert.deepEqual(result, { ok: false, status: 404, message: "Listening item not found" });
});

test("a failed read or a malformed row is a server error", async () => {
  const failed = await withFetch(
    () => new Response("boom", { status: 503 }),
    () => loadItem(config, USER, ITEM),
  );
  assert.ok(!failed.result.ok);
  assert.equal(failed.result.status, 500);

  const malformed = await withFetch(
    () => Response.json([{ ...row, units: "u1" }]),
    () => loadItem(config, USER, ITEM),
  );
  assert.ok(!malformed.result.ok);
  assert.equal(malformed.result.status, 500);
});
