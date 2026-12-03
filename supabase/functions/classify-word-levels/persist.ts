// Database reads and writes of classify-word-levels.
//
// Everything runs with the service role, which bypasses RLS: every query is
// scoped to the caller's user_id.

import { type ServiceConfig, serviceHeaders } from "../_shared/service.ts";
import type { StoredWord, WordLevel, WordRow } from "./prompt.ts";

function isWordRow(value: unknown): value is StoredWord {
  const row = value as Partial<StoredWord> | null;
  return typeof row?.id === "string" && typeof row.word === "string" &&
    row.word.trim().length > 0 && typeof row.language === "string";
}

/** 1–6, or null for anything else (no level yet). */
function storedBand(value: unknown): number | null {
  return typeof value === "number" && Number.isInteger(value) && value >= 1 && value <= 6
    ? value
    : null;
}

/**
 * The caller's words among [ids] with their level (null = none yet), or
 * null when the read fails.
 */
export async function readWords(
  config: ServiceConfig,
  userId: string,
  ids: string[],
): Promise<StoredWord[] | null> {
  const query = `id=in.(${ids.join(",")})&user_id=eq.${userId}` +
    "&select=id,word,language,cefr_band";
  try {
    const res = await fetch(`${config.url}/rest/v1/vocabulary_items?${query}`, {
      headers: serviceHeaders(config),
    });
    if (!res.ok) {
      console.error("Word read failed:", res.status, await res.text());
      return null;
    }
    const rows = await res.json();
    return Array.isArray(rows)
      ? rows.filter(isWordRow).map(({ id, word, language, cefr_band }) => ({
        id,
        word,
        language,
        cefr_band: storedBand(cefr_band),
      }))
      : null;
  } catch (error) {
    console.error("Word read failed:", error);
    return null;
  }
}

/**
 * Stores [levels] on the caller's [words] (the rows that were classified),
 * one request per word, only while the word still has no level and the
 * spelling and language it was classified under: a word edited meanwhile
 * lost its level to the database, and the app has it classified again.
 *
 * Returns the levels that were written, or null when every request failed;
 * a failed request only leaves its own word untagged.
 */
export async function writeLevels(
  config: ServiceConfig,
  userId: string,
  levels: WordLevel[],
  words: WordRow[],
): Promise<WordLevel[] | null> {
  const byId = new Map(words.map((row) => [row.id, row]));
  const writes = levels.flatMap((level) => {
    const row = byId.get(level.vocabulary_id);
    return row ? [{ level, row }] : [];
  });
  if (writes.length === 0) return [];

  const results = await Promise.all(writes.map(async ({ level, row }) => {
    const query = `id=eq.${row.id}&user_id=eq.${userId}&cefr_band=is.null` +
      `&word=eq.${encodeURIComponent(row.word)}` +
      `&language=eq.${encodeURIComponent(row.language)}&select=id`;
    try {
      const res = await fetch(`${config.url}/rest/v1/vocabulary_items?${query}`, {
        method: "PATCH",
        headers: serviceHeaders(config, {
          "Content-Type": "application/json",
          Prefer: "return=representation",
        }),
        body: JSON.stringify({ cefr_band: level.cefr_band }),
      });
      if (!res.ok) {
        console.error("Level write failed:", res.status, await res.text());
        return null;
      }
      const rows = await res.json();
      // No row: tagged or edited meanwhile, or deleted.
      return Array.isArray(rows) && rows.length > 0 ? level : undefined;
    } catch (error) {
      console.error("Level write failed:", error);
      return null;
    }
  }));
  if (results.every((result) => result === null)) return null;
  return results.filter((result): result is WordLevel => result !== null && result !== undefined);
}
