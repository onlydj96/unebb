// The level of a word on the listening scale (docs/LISTENING.md,
// "Word level"): CEFR A1–C2 for every language, stored as 1–6 in
// vocabulary_items.cefr_band. classify-word-levels is its only judge.
//
// The frequency anchors follow the listening generator's band guide
// (BAND_GUIDE in generate-listening-item), so "word band ≤ item band" means
// the word belongs in a sentence of that level.

import { type Band, BANDS } from "./listening.ts";

/** JSON schema of one band label ("A1" … "C2"). */
export const BAND_SCHEMA = { type: "string", enum: [...BANDS] };

/**
 * How the model places a word on the scale.
 *
 * Asked about a list, a model tends to grade on a curve: an easy list
 * spread from A1 to B2, the easiest words of a hard list put at A1 (seen in
 * production, 2026-12-03). Hence an absolute scale with fixed anchor words
 * per band, and an explicit rule against spreading. The anchor words are
 * not taken from any learner's decks.
 */
export const WORD_LEVEL_RULE =
  `CEFR level of a word or phrase: the level at which learners of its language usually learn
it. The scale is absolute and the same for every language — Japanese, Chinese and Korean
included (CEFR, not JLPT, HSK or TOPIK levels).

Judge each word on its own against the anchors below, never against the other words of the
request. A request may hold only A1 words or only C1 words: do not spread its words over the
levels, and do not put a word at A1 because it is the easiest one of the list.

- A1: the most basic everyday words, about the 800 most common.
  English house, eat, water, tomorrow, happy · Spanish casa, comer, agua, mañana, grande ·
  Japanese 水, 食べる, 明日, 大きい, 友達
- A2: everyday words of routine life, about the 1,500 most common.
  English borrow, journey, cheap, invite, noisy · Spanish regalo, barato, alquilar, cansado ·
  Japanese 遅れる, 説明する, 引っ越す, 予約
- B1: familiar topics, opinions, plans and common phrasal verbs, about the 3,000 most common.
  English achieve, disappointed, frightened, hand in · Spanish herramienta, aconsejar,
  ambiente, sin embargo · Japanese 経験, 習慣, 比べる, 解決
- B2: abstract and specialised topics, common idioms and set expressions, about the 5,000
  most common. English abandon, consequence, reluctant, adequate, curl up · Spanish amenaza,
  desafío, plazo, no obstante · Japanese 改善, 対策, 維持, 傾向
- C1: advanced, less frequent, formal or academic words and idioms. English endorse,
  feasible, allegation, superficial · Spanish acarrear, sopesar, vislumbrar, desempeñar ·
  Japanese 懸念, 妥協, 顕著, 是正
- C2: rare, literary, highly nuanced or specialist words. English obfuscate, quintessential,
  lackadaisical · Spanish zozobra, parsimonia, acendrado · Japanese 杞憂, 逡巡, 敷衍

For a phrase, give the level of the phrase as a whole.`;

/** "B1" → 3; anything else → null. */
export function bandLevel(value: unknown): number | null {
  const index = BANDS.indexOf(value as Band);
  return index < 0 ? null : index + 1;
}
