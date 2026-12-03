// The level of a word on the listening scale (docs/LISTENING.md,
// "Deck words (v2)"): CEFR A1–C2 for every language, stored as 1–6 in
// vocabulary_items.cefr_band. generate-explanation and classify-word-levels
// assign it with the same rule, so both paths agree.
//
// The anchors follow the listening generator's band guide (BAND_GUIDE in
// generate-listening-item), so "word band ≤ item band" means the word
// belongs in a sentence of that level.

import { type Band, BANDS } from "./listening.ts";

/** JSON schema of one band label ("A1" … "C2"). */
export const BAND_SCHEMA = { type: "string", enum: [...BANDS] };

/** How the model places a word on the scale (shared by both prompts). */
export const WORD_LEVEL_RULE =
  `CEFR level of a word — the level at which learners of its language usually meet it:
- A1: among the ~800 most common everyday words
- A2: among the ~1,500 most common words
- B1: among the ~3,000 most common words
- B2: among the ~5,000 most common words, or a common idiom or set expression
- C1: advanced, less frequent vocabulary; formal or academic words; idioms
- C2: rare, literary, highly nuanced or specialist vocabulary
Use this CEFR scale for every language, Japanese, Chinese and Korean included (not JLPT,
HSK or TOPIK levels). For a phrase, give the level of the phrase as a whole.`;

/** "B1" → 3; anything else → null. */
export function bandLevel(value: unknown): number | null {
  const index = BANDS.indexOf(value as Band);
  return index < 0 ? null : index + 1;
}
