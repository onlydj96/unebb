import "jsr:@supabase/functions-js@2/edge-runtime.d.ts";

import { requireUser, textResponse } from "../_shared/auth.ts";
import { chatJson } from "../_shared/openai.ts";
import { serviceConfig } from "../_shared/service.ts";
import { loadItem } from "./item.ts";
import {
  buildListeningEvaluationRequest,
  normalizeEvaluation,
  parseEvaluateRequest,
} from "./prompts.ts";

// Stop paying for the call a few seconds before a 30 s client timeout.
const OPENAI_TIMEOUT_MS = 27_000;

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
  const parsed = parseEvaluateRequest(body);
  if (!parsed.ok) return textResponse(parsed.error, 400);

  const openaiKey = Deno.env.get("OPENAI_API_KEY");
  const service = serviceConfig();
  if (!openaiKey || !service) return textResponse("Server configuration error", 500);

  // 2. The reference comes from the caller's own item, never from the client.
  const lookup = await loadItem(service, auth.userId, parsed.value.item_id);
  if (!lookup.ok) return textResponse(lookup.message, lookup.status);
  const { item } = lookup;

  // 3. Classify each meaning unit.
  const result = await chatJson({
    apiKey: openaiKey,
    timeoutMs: OPENAI_TIMEOUT_MS,
    body: buildListeningEvaluationRequest(item, parsed.value.user_answer),
  });
  if (!result.ok) return result.response;

  const evaluation = normalizeEvaluation(result.json, item.units.map((unit) => unit.id));
  return new Response(JSON.stringify(evaluation), {
    headers: { "Content-Type": "application/json" },
  });
});
