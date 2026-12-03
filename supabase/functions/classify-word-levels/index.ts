import "jsr:@supabase/functions-js@2/edge-runtime.d.ts";

import { requireUser, textResponse } from "../_shared/auth.ts";
import { chatJson } from "../_shared/openai.ts";
import { serviceConfig } from "../_shared/service.ts";
import { readWords, writeLevels } from "./persist.ts";
import {
  batchesOf,
  buildClassifyRequest,
  CLASSIFY_BATCH,
  levelsFrom,
  parseClassifyRequest,
  splitWords,
  type WordLevel,
} from "./prompt.ts";

// The app waits 45 s (WordLevelService); the model calls of a request run
// side by side, up to CLASSIFY_BATCH words each.
const OPENAI_TIMEOUT_MS = 40_000;

/**
 * Assigns a CEFR band (vocabulary_items.cefr_band) to the caller's words
 * that have none: new words, words whose spelling or language changed (the
 * database clears their level) and words saved before levels existed. The
 * only judge of word levels (docs/LISTENING.md, "Word level").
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

  // 3. Classify, CLASSIFY_BATCH words per model call. A failed call only
  //    leaves its own words untagged, unless every call failed.
  const batches = batchesOf(untagged, CLASSIFY_BATCH);
  const results = await Promise.all(batches.map((words) =>
    chatJson({
      apiKey: openaiKey,
      timeoutMs: OPENAI_TIMEOUT_MS,
      body: buildClassifyRequest(words),
    })
  ));
  const levels: WordLevel[] = [];
  let failure: Response | undefined;
  for (const [i, result] of results.entries()) {
    if (result.ok) levels.push(...levelsFrom(result.json, batches[i]));
    else failure ??= result.response;
  }
  if (failure && !results.some((result) => result.ok)) return failure;

  // 4. Store, each level on the word it was assigned to.
  const written = await writeLevels(service, auth.userId, levels, untagged);
  if (written === null) return textResponse("Database update failed", 500);
  return levelsResponse([...known, ...written]);
});

function levelsResponse(levels: unknown[]): Response {
  return new Response(JSON.stringify({ levels }), {
    headers: { "Content-Type": "application/json" },
  });
}
