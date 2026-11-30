// Run: deno test --allow-env supabase/functions
import { strict as assert } from "node:assert";
import { test } from "node:test";

import {
  cleanString,
  ERROR_TYPES,
  FOCUS_TYPES,
  isOneOf,
  parseUnits,
} from "./listening.ts";

test("the fixed error types match the contract, and focus types are among them", () => {
  assert.deepEqual([...ERROR_TYPES], [
    "negation",
    "tense",
    "number",
    "proper_noun",
    "function_word",
    "connected_speech",
    "unknown_word",
    "similar_sound",
    "subject_object",
    "missed_clause",
    "intent",
  ]);
  for (const focus of FOCUS_TYPES) assert.ok(isOneOf(ERROR_TYPES, focus), focus);
  // Not something a sentence can be written to contain.
  assert.ok(!isOneOf(FOCUS_TYPES, "unknown_word"));
  assert.ok(!isOneOf(FOCUS_TYPES, "similar_sound"));
  assert.ok(!isOneOf(FOCUS_TYPES, "function_word"));
});

test("isOneOf and cleanString accept only strings", () => {
  assert.ok(isOneOf(["a", "b"], "a"));
  assert.ok(!isOneOf(["a", "b"], "c"));
  assert.ok(!isOneOf(["a", "b"], 1));
  assert.equal(cleanString("  hi  "), "hi");
  assert.equal(cleanString(5), "");
  assert.equal(cleanString(null), "");
});

test("parseUnits reads stored units and rejects a malformed list", () => {
  assert.deepEqual(
    parseUnits([
      { id: "u1", source: " 明日の朝 ", meaning: "내일 아침", importance: "detail" },
      { id: "u2", source: "会う", meaning: "만나다", importance: "core" },
    ]),
    [
      { id: "u1", source: "明日の朝", meaning: "내일 아침", importance: "detail" },
      { id: "u2", source: "会う", meaning: "만나다", importance: "core" },
    ],
  );
  assert.equal(parseUnits(null), null);
  assert.equal(parseUnits([]), null);
  assert.equal(parseUnits([{ id: "u1", source: "x", importance: "core" }]), null);
  assert.equal(parseUnits([{ id: "u1", source: "x", meaning: "y", importance: "key" }]), null);
  assert.equal(parseUnits(["u1"]), null);
});
