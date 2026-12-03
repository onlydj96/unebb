// Database reads and writes of classify-word-levels.
//
// Everything runs with the service role, which bypasses RLS: every query is
// scoped to the caller's user_id.

import { type ServiceConfig, serviceHeaders } from "../_shared/service.ts";
import type { StoredWord, WordLevel } from "./prompt.ts";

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
 * Stores [levels], one request per band, on the caller's words that still
 * have none (generate-explanation may have tagged one meanwhile). Returns
 * the levels that were written; a failed request only leaves its words
 * untagged.
 */
export async function writeLevels(
  config: ServiceConfig,
  userId: string,
  levels: WordLevel[],
): Promise<WordLevel[]> {
  const byBand = new Map<number, string[]>();
  for (const { vocabulary_id, cefr_band } of levels) {
    byBand.set(cefr_band, [...(byBand.get(cefr_band) ?? []), vocabulary_id]);
  }
  const written: WordLevel[] = [];
  for (const [band, ids] of byBand) {
    const query = `id=in.(${ids.join(",")})&user_id=eq.${userId}&cefr_band=is.null` +
      "&select=id";
    try {
      const res = await fetch(`${config.url}/rest/v1/vocabulary_items?${query}`, {
        method: "PATCH",
        headers: serviceHeaders(config, {
          "Content-Type": "application/json",
          Prefer: "return=representation",
        }),
        body: JSON.stringify({ cefr_band: band }),
      });
      if (!res.ok) {
        console.error("Level write failed:", res.status, await res.text());
        continue;
      }
      const rows = await res.json();
      if (!Array.isArray(rows)) continue;
      for (const row of rows) {
        const id = (row as { id?: unknown })?.id;
        if (typeof id === "string") written.push({ vocabulary_id: id, cefr_band: band });
      }
    } catch (error) {
      console.error("Level write failed:", error);
    }
  }
  return written;
}
