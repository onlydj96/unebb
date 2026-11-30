// Request validation, prompts, output schema and output checks for
// evaluate-listening (docs/LISTENING.md).
//
// The model only CLASSIFIES each meaning unit (full / partial / missed) and
// names likely error causes from a fixed list; the app computes the score and
// the ability update. The system prompt is static so OpenAI's automatic
// prompt caching can reuse it; the item and the answer go in the user message.

import { isUuid } from "../_shared/auth.ts";
import { kanjiReadingRule } from "../_shared/japanese.ts";
import {
  cleanString,
  ERROR_TYPES,
  type ErrorType,
  isOneOf,
  isRecord,
  type MeaningUnit,
  type Parsed,
  parseUnits,
} from "../_shared/listening.ts";
import { strictJsonFormat } from "../_shared/openai.ts";

export const EVALUATION_MODEL = "gpt-5.6-luna";
export const MAX_ANSWER_LENGTH = 500;
export const MAX_ERROR_TYPES = 3;
export const MAX_MISHEARD = 3;

export const ANSWER_LANGUAGES = ["native", "target", "mixed", "other"] as const;
export type AnswerLanguage = typeof ANSWER_LANGUAGES[number];

export const VERDICTS = ["full", "partial", "missed"] as const;
export type Verdict = typeof VERDICTS[number];

export interface EvaluateRequest {
  item_id: string;
  user_answer: string; // trimmed, 1–MAX_ANSWER_LENGTH characters
}

/** The reference read from the caller's listening_items row. */
export interface StoredItem {
  language: string;
  native_language: string;
  text: string;
  translation: string;
  units: MeaningUnit[];
}

export interface UnitVerdict {
  id: string;
  verdict: Verdict;
  note: string;
}

export interface Misheard {
  expected: string;
  heard: string;
}

export interface ListeningEvaluation {
  answer_language: AnswerLanguage;
  units: UnitVerdict[];
  error_types: ErrorType[];
  misheard: Misheard[];
  feedback: string;
}

// ---------------------------------------------------------------------------
// Request and stored item
// ---------------------------------------------------------------------------

/** Validates a request body; an answer longer than the limit is cut to it. */
export function parseEvaluateRequest(body: unknown): Parsed<EvaluateRequest> {
  if (!isRecord(body)) return { ok: false, error: "Body must be a JSON object" };
  if (!isUuid(body.item_id)) return { ok: false, error: "item_id must be a UUID" };
  const answer = Array.from(cleanString(body.user_answer))
    .slice(0, MAX_ANSWER_LENGTH)
    .join("")
    .trim();
  if (!answer) return { ok: false, error: "user_answer is required" };
  return { ok: true, value: { item_id: body.item_id, user_answer: answer } };
}

/** The item row as a StoredItem, or null when a field is missing. */
export function parseStoredItem(row: unknown): StoredItem | null {
  if (!isRecord(row)) return null;
  const language = cleanString(row.language);
  const nativeLanguage = cleanString(row.native_language);
  const text = cleanString(row.text);
  const translation = cleanString(row.translation);
  const units = parseUnits(row.units);
  if (!language || !nativeLanguage || !text || !translation || !units) return null;
  return { language, native_language: nativeLanguage, text, translation, units };
}

// ---------------------------------------------------------------------------
// Prompt
// ---------------------------------------------------------------------------

const text = { type: "string" };

export const LISTENING_EVALUATION_SCHEMA = {
  type: "object",
  properties: {
    answer_language: { type: "string", enum: [...ANSWER_LANGUAGES] },
    units: {
      type: "array",
      items: {
        type: "object",
        properties: {
          id: text,
          verdict: { type: "string", enum: [...VERDICTS] },
          note: text,
        },
        required: ["id", "verdict", "note"],
        additionalProperties: false,
      },
    },
    error_types: { type: "array", items: { type: "string", enum: [...ERROR_TYPES] } },
    misheard: {
      type: "array",
      items: {
        type: "object",
        properties: { expected: text, heard: text },
        required: ["expected", "heard"],
        additionalProperties: false,
      },
    },
    feedback: text,
  },
  required: ["answer_language", "units", "error_types", "misheard", "feedback"],
  additionalProperties: false,
};

const ERROR_TYPE_GUIDE: Readonly<Record<ErrorType, string>> = {
  negation: "a negation missed or added",
  tense: "the wrong time reference (past, present, future)",
  number: "a number, time, date, price or quantity misheard",
  proper_noun: "a person's name or a place name misheard",
  function_word: "a particle, preposition or article that changed the meaning",
  connected_speech: "words lost in linking, contractions or fast reductions",
  unknown_word: "a word the learner evidently did not know",
  similar_sound: "a word confused with a similar-sounding one",
  subject_object: "who did what to whom confused",
  missed_clause: "a whole part of the text missing",
  intent: "the speaker's intent (question, request, offer, suggestion) misread",
};

const errorTypeLines = ERROR_TYPES.map((type) => `  - ${type}: ${ERROR_TYPE_GUIDE[type]}`)
  .join("\n");

export const LISTENING_EVALUATION_SYSTEM_PROMPT =
  `You grade a listening-comprehension answer for a language learner.
The learner heard a short text spoken in the target language and wrote down what they
understood — in their native language, in the target language, or mixing both. The request
gives the target language, the learner's native language, the text, its translation, its
meaning units and the learner's answer.

Judge comprehension only. Ignore the spelling, grammar, word order and style of the answer.
A paraphrase, a synonym or a loose translation that carries the meaning is correct. Writing
the text itself (or nearly) in the target language shows it was understood: grade those
units "full". Be fair rather than strict, but never give credit for a meaning the answer
does not contain.

Fields:
- answer_language: "native", "target", "mixed" (both), or "other" (neither, or no real answer)
- units: one entry for every meaning unit in the request, with the same ids, in the same order
  - verdict: "full" — the answer conveys this unit's meaning; "partial" — part of it, or vague,
    or slightly wrong (a wrong tense, number or detail around the right idea); "missed" —
    absent or wrong, including a reversed meaning such as a lost negation
  - note: for "partial" and "missed", one short sentence in the learner's native language
    saying what the text actually said there; for "full", an empty string
- error_types: up to 3 likely causes of the learner's mistakes, only for real mistakes, from:
${errorTypeLines}
  Return [] when everything was understood.
- misheard: up to 3 pairs where the answer shows a specific mishearing — expected: the words
  in the text; heard: what the learner apparently heard or wrote. [] when there are none.
- feedback: one or two short, encouraging sentences in the learner's native language: what
  they caught and what to listen for next time.
Reply with the JSON object defined by the response schema.`;

// Japanese quoted in a note or the feedback carries its readings; the rule is
// per language, so it goes in the user message.
function readingRule(language: string): string {
  return language === "Japanese" ? kanjiReadingRule(['"note"', '"feedback"']) : "";
}

export function buildListeningEvaluationUserPrompt(item: StoredItem, answer: string): string {
  const unitLines = item.units
    .map((unit) => `- ${unit.id} (${unit.importance}): "${unit.source}" — ${unit.meaning}`)
    .join("\n");
  return [
    `Target language: ${item.language}`,
    `Learner's native language: ${item.native_language}`,
    `Spoken text: "${item.text}"`,
    `Translation: "${item.translation}"`,
    `Meaning units:\n${unitLines}`,
    `Learner's answer: "${answer}"`,
    readingRule(item.language).trim(),
  ].filter((line) => line.length > 0).join("\n");
}

/** The Chat Completions body for one evaluation. */
export function buildListeningEvaluationRequest(
  item: StoredItem,
  answer: string,
): Record<string, unknown> {
  return {
    model: EVALUATION_MODEL,
    // Classifying a handful of units is a light task, and the learner waits
    // for it after every answer.
    reasoning_effort: "low",
    response_format: strictJsonFormat("listening_evaluation", LISTENING_EVALUATION_SCHEMA),
    messages: [
      { role: "system", content: LISTENING_EVALUATION_SYSTEM_PROMPT },
      { role: "user", content: buildListeningEvaluationUserPrompt(item, answer) },
    ],
  };
}

// ---------------------------------------------------------------------------
// Output checks
// ---------------------------------------------------------------------------

/**
 * The model's reply in the contract's shape: exactly the item's units in the
 * item's order (a unit the model left out is "missed", unknown ids are
 * dropped), at most 3 distinct known error types, at most 3 misheard pairs.
 */
export function normalizeEvaluation(
  raw: Record<string, unknown>,
  unitIds: string[],
): ListeningEvaluation {
  const verdicts = new Map<string, { verdict: Verdict; note: string }>();
  for (const entry of Array.isArray(raw.units) ? raw.units : []) {
    if (!isRecord(entry)) continue;
    const id = cleanString(entry.id);
    if (!id || verdicts.has(id)) continue;
    verdicts.set(id, {
      verdict: isOneOf(VERDICTS, entry.verdict) ? entry.verdict : "missed",
      note: cleanString(entry.note),
    });
  }
  const units = unitIds.map((id) => ({
    id,
    ...(verdicts.get(id) ?? { verdict: "missed" as const, note: "" }),
  }));

  const errorTypes = Array.isArray(raw.error_types)
    ? [...new Set(raw.error_types.filter((t): t is ErrorType => isOneOf(ERROR_TYPES, t)))]
      .slice(0, MAX_ERROR_TYPES)
    : [];

  const misheard: Misheard[] = [];
  for (const entry of Array.isArray(raw.misheard) ? raw.misheard : []) {
    if (!isRecord(entry)) continue;
    const expected = cleanString(entry.expected);
    const heard = cleanString(entry.heard);
    if (expected && heard) misheard.push({ expected, heard });
    if (misheard.length === MAX_MISHEARD) break;
  }

  return {
    answer_language: isOneOf(ANSWER_LANGUAGES, raw.answer_language)
      ? raw.answer_language
      : "other",
    units,
    error_types: errorTypes,
    misheard,
    feedback: cleanString(raw.feedback),
  };
}
