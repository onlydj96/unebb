// Shared vocabulary of the listening functions (docs/LISTENING.md).
//
// The app mirrors these values (ListeningErrorType, the spec fields, the
// meaning-unit shape); a change here is a contract change.

export const BANDS = ["A1", "A2", "B1", "B2", "C1", "C2"] as const;
export type Band = typeof BANDS[number];

export const LENGTH_UNITS = ["words", "characters"] as const;
export type LengthUnit = typeof LENGTH_UNITS[number];

/** Error types the evaluator may report (a fixed list: they are aggregated). */
export const ERROR_TYPES = [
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
] as const;
export type ErrorType = typeof ERROR_TYPES[number];

/** The error types a generator can deliberately put into a sentence. */
export const FOCUS_TYPES = [
  "negation",
  "tense",
  "number",
  "proper_noun",
  "subject_object",
  "missed_clause",
  "intent",
  "connected_speech",
] as const satisfies readonly ErrorType[];
export type FocusType = typeof FOCUS_TYPES[number];

export const FEATURES = [
  "number",
  "negation",
  "proper_noun",
  "question",
  "time_expression",
  "idiom",
  "contraction",
] as const;
export type Feature = typeof FEATURES[number];

export const IMPORTANCES = ["core", "detail"] as const;
export type Importance = typeof IMPORTANCES[number];

/** A piece of meaning the listener has to catch. */
export interface MeaningUnit {
  id: string; // "u1", "u2", …
  source: string; // the words of the text that carry it
  meaning: string; // in the learner's native language
  importance: Importance;
}

export type Parsed<T> = { ok: true; value: T } | { ok: false; error: string };

export function isOneOf<T extends string>(
  values: readonly T[],
  value: unknown,
): value is T {
  return typeof value === "string" && (values as readonly string[]).includes(value);
}

/** [value] trimmed when it is a string, otherwise "". */
export function cleanString(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

/** A saved word or phrase, never a paragraph: longer entries are cut. */
export const MAX_WORD_LENGTH = 80;

/** A learner's word as it goes into a prompt: whitespace collapsed, cut. */
export function cleanWord(value: string): string {
  const collapsed = value.replace(/\s+/g, " ").trim();
  return Array.from(collapsed).slice(0, MAX_WORD_LENGTH).join("").trim();
}

export function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

/** The meaning units of a stored item, or null when the shape is wrong. */
export function parseUnits(value: unknown): MeaningUnit[] | null {
  if (!Array.isArray(value)) return null;
  const units: MeaningUnit[] = [];
  for (const entry of value) {
    if (!isRecord(entry)) return null;
    const id = cleanString(entry.id);
    const source = cleanString(entry.source);
    const meaning = cleanString(entry.meaning);
    if (!id || !source || !meaning || !isOneOf(IMPORTANCES, entry.importance)) {
      return null;
    }
    units.push({ id, source, meaning, importance: entry.importance });
  }
  return units.length > 0 ? units : null;
}
