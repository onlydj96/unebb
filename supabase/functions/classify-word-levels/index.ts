import "jsr:@supabase/functions-js@2/edge-runtime.d.ts";

import { requireUser, textResponse } from "../_shared/auth.ts";
import { chatJson } from "../_shared/openai.ts";
import { serviceConfig } from "../_shared/service.ts";
import { readWords, writeLevels } from "./persist.ts";
import { buildClassifyRequest, levelsFrom, parseClassifyRequest, splitWords } from "./prompt.ts";

// The app waits 45 s (WordLevelService); one call classifies up to 50 words.
const OPENAI_TIMEOUT_MS = 40_000;

/**
 * Assigns a CEFR band (vocabulary_items.cefr_band) to the caller's words
 * that have none — words saved before generate-explanation assigned one.
 * Request `{ vocabulary_ids: uuid[] }` (1–50); response
 * `{ levels: [{ vocabulary_id, cefr_band }] }`: the levels the requested
 * words already had, and those written now.
 */
Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return textResponse("Method not allowed", 405);

  // 1. Who is calling? Only signed-in users may spend OpenAI credit.
  const auth = await requireUser(req);
  if (auth instanceof Response) return auth;

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return textResponse("Invalid JSON body", 400);
  }
  const parsed = parseClassifyRequest(body);
  if (!parsed.ok) return textResponse(parsed.error, 400);

  const openaiKey = Deno.env.get("OPENAI_API_KEY");
  const service = serviceConfig();
  if (!openaiKey || !service) return textResponse("Server configuration error", 500);

  // 2. The caller's words. Those that already have a level go back as they
  //    are (the app's copy may be behind); only the others cost a call.
  const rows = await readWords(service, auth.userId, parsed.value);
  if (rows === null) return textResponse("Database read failed", 500);
  const { known, untagged } = splitWords(rows);
  if (untagged.length === 0) return levelsResponse(known);

  // 3. Classify, 4. store.
  const result = await chatJson({
    apiKey: openaiKey,
    timeoutMs: OPENAI_TIMEOUT_MS,
    body: buildClassifyRequest(untagged),
  });
  if (!result.ok) return result.response;

  const levels = levelsFrom(result.json, untagged);
  const written = await writeLevels(service, auth.userId, levels);
  if (levels.length > 0 && written.length === 0) {
    return textResponse("Database update failed", 500);
  }
  return levelsResponse([...known, ...written]);
});

function levelsResponse(levels: unknown[]): Response {
  return new Response(JSON.stringify({ levels }), {
    headers: { "Content-Type": "application/json" },
  });
}
