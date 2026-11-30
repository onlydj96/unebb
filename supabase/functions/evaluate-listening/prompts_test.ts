// Run: deno test --allow-env supabase/functions
import { strict as assert } from "node:assert";
import { test } from "node:test";

import { strictSchemaProblems } from "../_shared/openai.ts";
import {
  buildListeningEvaluationRequest,
  EVALUATION_MODEL,
  LISTENING_EVALUATION_SCHEMA,
  LISTENING_EVALUATION_SYSTEM_PROMPT,
  MAX_ANSWER_LENGTH,
  normalizeEvaluation,
  parseEvaluateRequest,
  parseStoredItem,
  type StoredItem,
} from "./prompts.ts";

type Message = { role: string; content: string };
const messages = (request: Record<string, unknown>) => request.messages as Message[];

const ITEM_ID = "3f8a1c2e-0d4b-4e6f-9a7b-1c2d3e4f5a6b";

const japanese: StoredItem = {
  language: "Japanese",
  native_language: "Korean",
  text: "明日の朝、駅の前で友達と会う予定です。",
  translation: "내일 아침 역 앞에서 친구를 만날 예정입니다.",
  units: [
    { id: "u1", source: "明日の朝", meaning: "내일 아침", importance: "detail" },
    { id: "u2", source: "駅の前で", meaning: "역 앞에서", importance: "detail" },
    { id: "u3", source: "友達と会う予定です", meaning: "친구를 만날 예정이다", importance: "core" },
  ],
};

const spanish: StoredItem = {
  language: "Spanish",
  native_language: "English",
  text: "No pude llamarte porque se me murió el móvil.",
  translation: "I couldn't call you because my phone died.",
  units: [
    { id: "u1", source: "No pude llamarte", meaning: "I couldn't call you", importance: "core" },
    { id: "u2", source: "se me murió el móvil", meaning: "my phone died", importance: "core" },
  ],
};

// ---------------------------------------------------------------------------
// Request and stored item
// ---------------------------------------------------------------------------

test("a valid request is accepted with the answer trimmed", () => {
  const parsed = parseEvaluateRequest({ item_id: ITEM_ID, user_answer: "  역 앞에서 만나요 \n" });
  assert.ok(parsed.ok);
  assert.deepEqual(parsed.value, { item_id: ITEM_ID, user_answer: "역 앞에서 만나요" });
});

test("a long answer is cut to the limit", () => {
  const parsed = parseEvaluateRequest({ item_id: ITEM_ID, user_answer: "가".repeat(600) });
  assert.ok(parsed.ok);
  assert.equal(Array.from(parsed.value.user_answer).length, MAX_ANSWER_LENGTH);
});

test("invalid requests are rejected", () => {
  for (
    const body of [
      null,
      [],
      { user_answer: "hi" },
      { item_id: "not-a-uuid", user_answer: "hi" },
      { item_id: ITEM_ID },
      { item_id: ITEM_ID, user_answer: "   " },
      { item_id: ITEM_ID, user_answer: 42 },
    ]
  ) {
    assert.ok(!parseEvaluateRequest(body).ok, JSON.stringify(body));
  }
});

test("a stored row becomes the reference; a malformed row is refused", () => {
  assert.deepEqual(parseStoredItem({ ...japanese, extra: 1 }), japanese);
  assert.equal(parseStoredItem(null), null);
  assert.equal(parseStoredItem({ ...japanese, translation: "" }), null);
  assert.equal(parseStoredItem({ ...japanese, units: [] }), null);
  assert.equal(parseStoredItem({ ...japanese, units: [{ id: "u1" }] }), null);
});

// ---------------------------------------------------------------------------
// Prompt
// ---------------------------------------------------------------------------

test("the evaluation schema is valid for Structured Outputs strict mode", () => {
  assert.deepEqual(strictSchemaProblems(LISTENING_EVALUATION_SCHEMA), []);
  const request = buildListeningEvaluationRequest(japanese, "역 앞");
  assert.equal(request.model, EVALUATION_MODEL);
  assert.equal(request.reasoning_effort, "low");
  assert.deepEqual(request.response_format, {
    type: "json_schema",
    json_schema: {
      name: "listening_evaluation",
      strict: true,
      schema: LISTENING_EVALUATION_SCHEMA,
    },
  });
});

test("the system prompt is the same for every request (cacheable prefix)", () => {
  const a = messages(buildListeningEvaluationRequest(japanese, "역 앞에서 만나요"));
  const b = messages(buildListeningEvaluationRequest(spanish, "I could not call"));
  assert.equal(a[0].role, "system");
  assert.equal(a[0].content, LISTENING_EVALUATION_SYSTEM_PROMPT);
  assert.equal(a[0].content, b[0].content);
  for (
    const value of [
      japanese.text,
      japanese.translation,
      spanish.text,
      "역 앞에서 만나요",
      "友達と会う予定です",
      "Korean",
      "Japanese",
    ]
  ) {
    assert.ok(!a[0].content.includes(value), `system prompt contains "${value}"`);
  }
});

test("the item and the answer go in the user message", () => {
  const user = messages(buildListeningEvaluationRequest(spanish, "I could not call you"))[1];
  assert.equal(user.role, "user");
  for (
    const line of [
      "Target language: Spanish",
      "Learner's native language: English",
      `Spoken text: "${spanish.text}"`,
      `Translation: "${spanish.translation}"`,
      `- u1 (core): "No pude llamarte" — I couldn't call you`,
      `- u2 (core): "se me murió el móvil" — my phone died`,
      `Learner's answer: "I could not call you"`,
    ]
  ) {
    assert.ok(user.content.includes(line), `user message lacks "${line}"`);
  }
  assert.ok(!user.content.includes("KANJI READING RULE"));
});

test("Japanese notes and feedback carry kanji readings", () => {
  const user = messages(buildListeningEvaluationRequest(japanese, "역 앞"))[1].content;
  assert.ok(user.includes("KANJI READING RULE"));
  assert.ok(user.includes('"note", "feedback"'));
});

// ---------------------------------------------------------------------------
// Output checks
// ---------------------------------------------------------------------------

test("units follow the item: order kept, gaps missed, unknown ids dropped", () => {
  const evaluation = normalizeEvaluation({
    answer_language: "native",
    units: [
      { id: "u3", verdict: "partial", note: " '予定'은 '예정'이에요. " },
      { id: "u9", verdict: "full", note: "" },
      { id: "u2", verdict: "full", note: "" },
      { id: "u2", verdict: "missed", note: "duplicate" },
    ],
    error_types: [],
    misheard: [],
    feedback: " 장소는 잘 들었어요. ",
  }, ["u1", "u2", "u3"]);
  assert.deepEqual(evaluation, {
    answer_language: "native",
    units: [
      { id: "u1", verdict: "missed", note: "" },
      { id: "u2", verdict: "full", note: "" },
      { id: "u3", verdict: "partial", note: "'予定'은 '예정'이에요." },
    ],
    error_types: [],
    misheard: [],
    feedback: "장소는 잘 들었어요.",
  });
});

test("an unknown verdict counts as missed and an unknown language as other", () => {
  const evaluation = normalizeEvaluation({
    answer_language: "korean",
    units: [{ id: "u1", verdict: "mostly", note: "" }, "u2"],
  }, ["u1", "u2"]);
  assert.equal(evaluation.answer_language, "other");
  assert.deepEqual(evaluation.units, [
    { id: "u1", verdict: "missed", note: "" },
    { id: "u2", verdict: "missed", note: "" },
  ]);
  assert.deepEqual(evaluation.error_types, []);
  assert.deepEqual(evaluation.misheard, []);
  assert.equal(evaluation.feedback, "");
});

test("error types are known, distinct and at most 3; misheard pairs at most 3", () => {
  const evaluation = normalizeEvaluation({
    answer_language: "target",
    units: [],
    error_types: ["tense", "tense", "banana", "number", "negation", "intent"],
    misheard: [
      { expected: "予定", heard: "よて" },
      { expected: "", heard: "x" },
      "pair",
      { expected: "朝", heard: "あさって" },
      { expected: "前", heard: "まい" },
      { expected: "駅", heard: "えい" },
    ],
    feedback: "ok",
  }, ["u1"]);
  assert.deepEqual(evaluation.error_types, ["tense", "number", "negation"]);
  assert.deepEqual(evaluation.misheard, [
    { expected: "予定", heard: "よて" },
    { expected: "朝", heard: "あさって" },
    { expected: "前", heard: "まい" },
  ]);
  assert.deepEqual(evaluation.units, [{ id: "u1", verdict: "missed", note: "" }]);
});
