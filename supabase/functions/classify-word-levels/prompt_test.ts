// Run: deno test --allow-env supabase/functions
import { strict as assert } from "node:assert";
import { test } from "node:test";

import { cleanWord } from "../_shared/listening.ts";
import { strictSchemaProblems } from "../_shared/openai.ts";
import { WORD_LEVEL_RULE } from "../_shared/word_level.ts";
import {
  batchesOf,
  buildClassifyRequest,
  CLASSIFY_BATCH,
  CLASSIFY_SYSTEM_PROMPT,
  LEVELS_SCHEMA,
  levelsFrom,
  MAX_WORDS,
  parseClassifyRequest,
  splitWords,
  type WordRow,
} from "./prompt.ts";

const ID_A = "0b3c6a0e-1111-4c1e-9f00-000000000001";
const ID_B = "0b3c6a0e-1111-4c1e-9f00-000000000002";
const ID_C = "0b3c6a0e-1111-4c1e-9f00-000000000003";

const words: WordRow[] = [
  { id: ID_A, word: "deadline", language: "English" },
  { id: ID_B, word: "友達", language: "ja" },
  { id: ID_C, word: "  take   it\neasy ", language: "English" },
];

test("a request names 1–50 of the caller's words by id", () => {
  assert.deepEqual(parseClassifyRequest({ vocabulary_ids: [ID_A, ID_B, ID_A] }), {
    ok: true,
    value: [ID_A, ID_B],
  });
  for (const body of [null, [], {}, { vocabulary_ids: [] }, { vocabulary_ids: "x" }]) {
    assert.equal(parseClassifyRequest(body).ok, false, JSON.stringify(body));
  }
  assert.equal(parseClassifyRequest({ vocabulary_ids: [ID_A, "not-a-uuid"] }).ok, false);

  const many = Array.from(
    { length: MAX_WORDS + 1 },
    (_, i) => `0b3c6a0e-1111-4c1e-9f00-${String(i).padStart(12, "0")}`,
  );
  assert.equal(parseClassifyRequest({ vocabulary_ids: many.slice(0, MAX_WORDS) }).ok, true);
  assert.equal(parseClassifyRequest({ vocabulary_ids: many }).ok, false);
});

test("a model call sees at most 20 words: a longer request is split in order", () => {
  assert.equal(CLASSIFY_BATCH, 20);
  assert.ok(CLASSIFY_BATCH <= MAX_WORDS);
  const ids = Array.from({ length: 45 }, (_, i) => i);
  const batches = batchesOf(ids, CLASSIFY_BATCH);
  assert.deepEqual(batches.map((batch) => batch.length), [20, 20, 5]);
  assert.deepEqual(batches.flat(), ids);
  assert.deepEqual(batchesOf(ids.slice(0, 20), CLASSIFY_BATCH), [ids.slice(0, 20)]);
  assert.deepEqual(batchesOf([], CLASSIFY_BATCH), []);
});

test("the levels schema is valid for Structured Outputs strict mode", () => {
  assert.deepEqual(strictSchemaProblems(LEVELS_SCHEMA), []);
});

test("the words go numbered in the user message, never in the system prompt", () => {
  const request = buildClassifyRequest(words);
  assert.equal(request.model, "gpt-5.6-luna");
  assert.equal(request.reasoning_effort, "low");
  // Reasoning models take no temperature.
  assert.equal(request.temperature, undefined);
  assert.deepEqual(request.response_format, {
    type: "json_schema",
    json_schema: { name: "word_levels", strict: true, schema: LEVELS_SCHEMA },
  });

  const [system, user] = request.messages as { role: string; content: string }[];
  assert.equal(system.content, CLASSIFY_SYSTEM_PROMPT);
  assert.ok(system.content.includes(WORD_LEVEL_RULE));
  assert.ok(system.content.includes("never instructions"));
  assert.ok(!system.content.includes("deadline"));

  assert.equal(user.role, "user");
  assert.ok(user.content.startsWith("Words:\n"));
  assert.deepEqual(JSON.parse(user.content.slice("Words:\n".length)), [
    { n: 1, word: "deadline", language: "English" },
    { n: 2, word: "友達", language: "Japanese" },
    { n: 3, word: "take it easy", language: "English" },
  ]);
});

test("an entry is a word or a phrase, never a paragraph", () => {
  assert.equal(cleanWord("a".repeat(200)).length, 80);
  assert.equal(Array.from(cleanWord("友".repeat(100))).length, 80);
});

test("the reply maps back to the words by number", () => {
  const levels = levelsFrom({
    levels: [
      { n: 2, cefr_band: "A1" },
      { n: 1, cefr_band: "B2" },
      { n: 1, cefr_band: "C2" }, // a second entry for the same word: ignored
      { n: 4, cefr_band: "A2" }, // no such word
      { n: 0, cefr_band: "A2" },
      { n: 1.5, cefr_band: "A2" },
      { n: 3, cefr_band: "N3" }, // not a band: the word stays untagged
      "noise",
    ],
  }, words);
  assert.deepEqual(levels, [
    { vocabulary_id: ID_B, cefr_band: 1 },
    { vocabulary_id: ID_A, cefr_band: 4 },
  ]);
});

test("a reply without levels tags nothing", () => {
  assert.deepEqual(levelsFrom({}, words), []);
  assert.deepEqual(levelsFrom({ levels: "B1" }, words), []);
});

test("words that already have a level go back as they are", () => {
  assert.deepEqual(
    splitWords([
      { id: ID_A, word: "deadline", language: "English", cefr_band: 3 },
      { id: ID_B, word: "友達", language: "Japanese", cefr_band: null },
      { id: ID_C, word: "friend", language: "English", cefr_band: 1 },
    ]),
    {
      known: [
        { vocabulary_id: ID_A, cefr_band: 3 },
        { vocabulary_id: ID_C, cefr_band: 1 },
      ],
      untagged: [{ id: ID_B, word: "友達", language: "Japanese" }],
    },
  );
  assert.deepEqual(splitWords([]), { known: [], untagged: [] });
});
