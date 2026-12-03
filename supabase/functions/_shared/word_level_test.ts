// Run: deno test --allow-env supabase/functions
import { strict as assert } from "node:assert";
import { test } from "node:test";

import { BAND_SCHEMA, bandLevel, WORD_LEVEL_RULE } from "./word_level.ts";

test("band labels map to the 1–6 scale of vocabulary_items.cefr_band", () => {
  assert.deepEqual(
    ["A1", "A2", "B1", "B2", "C1", "C2"].map(bandLevel),
    [1, 2, 3, 4, 5, 6],
  );
});

test("anything that is not a band label has no level", () => {
  for (const value of ["b1", "B7", "", "N5", 3, null, undefined, {}]) {
    assert.equal(bandLevel(value), null, String(value));
  }
});

test("the band schema offers exactly the six labels", () => {
  assert.deepEqual(BAND_SCHEMA, {
    type: "string",
    enum: ["A1", "A2", "B1", "B2", "C1", "C2"],
  });
});

test("the level rule keeps every language on the CEFR scale", () => {
  for (const band of ["A1", "A2", "B1", "B2", "C1", "C2"]) {
    assert.ok(WORD_LEVEL_RULE.includes(`- ${band}:`), band);
  }
  assert.ok(WORD_LEVEL_RULE.includes("Japanese, Chinese and Korean"));
  assert.ok(WORD_LEVEL_RULE.includes("not JLPT"));
});

test("the scale is absolute: each word on its own, no grading on a curve", () => {
  assert.ok(WORD_LEVEL_RULE.includes("The scale is absolute"));
  assert.ok(WORD_LEVEL_RULE.includes("Judge each word on its own"));
  assert.ok(WORD_LEVEL_RULE.includes("do not spread its words over the\nlevels"));
  assert.ok(WORD_LEVEL_RULE.includes("because it is the easiest one of the list"));
});

test("every band has anchor words in English, Spanish and Japanese", () => {
  const bands = WORD_LEVEL_RULE.split(/\n- (?=[ABC][12]:)/).slice(1);
  assert.equal(bands.length, 6);
  for (const band of bands) {
    for (const language of ["English", "Spanish", "Japanese"]) {
      assert.ok(band.includes(language), `${band.slice(0, 2)} lacks ${language}`);
    }
  }
});
