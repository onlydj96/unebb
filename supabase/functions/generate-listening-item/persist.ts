// Database and Storage writes of generate-listening-item.
//
// Everything runs with the service role, which bypasses RLS: reads filter on
// the caller's user_id, writes set it, and audio lives under the caller's
// folder (<user_id>/<item_id>.wav).

import { type ServiceConfig, serviceHeaders } from "../_shared/service.ts";

export const AUDIO_BUCKET = "listening-audio";
/** Long enough for any session; the app replays from the same URL. */
export const SIGNED_URL_TTL_SECONDS = 6 * 60 * 60;

export function audioPath(userId: string, itemId: string): string {
  return `${userId}/${itemId}.wav`;
}

/**
 * The full URL of a signed object. Storage answers with a path relative to
 * `/storage/v1` (`/object/sign/<bucket>/<path>?token=…`).
 */
export function signedUrlFrom(projectUrl: string, signedPath: string): string {
  const path = signedPath.startsWith("/") ? signedPath : `/${signedPath}`;
  return encodeURI(`${projectUrl}/storage/v1${path}`);
}

/**
 * The caller's last [limit] sentences in [language], newest first — the
 * generator is asked not to repeat them. A failed read only costs variety,
 * so it yields [].
 */
export async function recentTexts(
  config: ServiceConfig,
  userId: string,
  language: string,
  limit = 10,
): Promise<string[]> {
  const query = `user_id=eq.${userId}&language=eq.${encodeURIComponent(language)}` +
    `&select=text&order=created_at.desc&limit=${limit}`;
  try {
    const res = await fetch(`${config.url}/rest/v1/listening_items?${query}`, {
      headers: serviceHeaders(config),
    });
    if (!res.ok) {
      console.error("Recent items read failed:", res.status, await res.text());
      return [];
    }
    const rows = await res.json();
    return Array.isArray(rows)
      ? rows
        .map((row) => (row as { text?: unknown })?.text)
        .filter((text): text is string => typeof text === "string" && text.trim().length > 0)
      : [];
  } catch (error) {
    console.error("Recent items read failed:", error);
    return [];
  }
}

/** The caller's deck word an item is built around, or why it is missing. */
export type WordRead =
  | { found: true; word: string; language: string }
  | { found: false; failed: boolean };

/**
 * The word and language of the caller's vocabulary item [vocabularyId]:
 * `failed` when the read itself failed, otherwise not found (another user's
 * word, or deleted).
 */
export async function readWord(
  config: ServiceConfig,
  userId: string,
  vocabularyId: string,
): Promise<WordRead> {
  const query = `id=eq.${vocabularyId}&user_id=eq.${userId}&select=word,language`;
  try {
    const res = await fetch(`${config.url}/rest/v1/vocabulary_items?${query}`, {
      headers: serviceHeaders(config),
    });
    if (!res.ok) {
      console.error("Word read failed:", res.status, await res.text());
      return { found: false, failed: true };
    }
    const rows = await res.json();
    const row = (Array.isArray(rows) ? rows[0] : null) as
      | { word?: unknown; language?: unknown }
      | null;
    const word = typeof row?.word === "string" ? row.word.trim() : "";
    if (!word || typeof row?.language !== "string") return { found: false, failed: false };
    return { found: true, word, language: row.language };
  } catch (error) {
    console.error("Word read failed:", error);
    return { found: false, failed: true };
  }
}

export async function uploadAudio(
  config: ServiceConfig,
  path: string,
  wav: Uint8Array<ArrayBuffer>,
): Promise<boolean> {
  try {
    const res = await fetch(`${config.url}/storage/v1/object/${AUDIO_BUCKET}/${path}`, {
      method: "POST",
      headers: serviceHeaders(config, {
        "Content-Type": "audio/wav",
        "x-upsert": "false",
        "cache-control": "max-age=3600",
      }),
      body: wav,
    });
    if (!res.ok) {
      console.error("Audio upload failed:", res.status, await res.text());
      return false;
    }
    return true;
  } catch (error) {
    console.error("Audio upload failed:", error);
    return false;
  }
}

/** Best effort: removes an uploaded file whose item row could not be written. */
export async function deleteAudio(config: ServiceConfig, path: string): Promise<void> {
  try {
    const res = await fetch(`${config.url}/storage/v1/object/${AUDIO_BUCKET}/${path}`, {
      method: "DELETE",
      headers: serviceHeaders(config),
    });
    if (!res.ok) console.error("Audio cleanup failed:", res.status, await res.text());
  } catch (error) {
    console.error("Audio cleanup failed:", error);
  }
}

/** A signed URL for [path], valid for SIGNED_URL_TTL_SECONDS, or null. */
export async function signAudioUrl(
  config: ServiceConfig,
  path: string,
): Promise<string | null> {
  try {
    const res = await fetch(`${config.url}/storage/v1/object/sign/${AUDIO_BUCKET}/${path}`, {
      method: "POST",
      headers: serviceHeaders(config, { "Content-Type": "application/json" }),
      body: JSON.stringify({ expiresIn: SIGNED_URL_TTL_SECONDS }),
    });
    if (!res.ok) {
      console.error("Audio signing failed:", res.status, await res.text());
      return null;
    }
    const json = await res.json();
    const signed = json?.signedURL ?? json?.signedUrl;
    return typeof signed === "string" && signed ? signedUrlFrom(config.url, signed) : null;
  } catch (error) {
    console.error("Audio signing failed:", error);
    return null;
  }
}

/** The listening_items row of one generated item. */
export interface ItemRow {
  id: string;
  user_id: string;
  language: string;
  native_language: string;
  topic: string;
  difficulty: number;
  spec: Record<string, unknown>;
  focus: string | null;
  text: string;
  display_text: string;
  translation: string;
  units: unknown[];
  features: string[];
  voice: string;
  audio_path: string;
  audio_duration_ms: number;
  /** The deck word the text was built around (v2); null in v1 items. */
  vocabulary_id: string | null;
  /** That word as it was, and where the text carries it. */
  target: { word: string; form: string; display_form: string } | null;
}

export async function insertItem(config: ServiceConfig, row: ItemRow): Promise<boolean> {
  try {
    const res = await fetch(`${config.url}/rest/v1/listening_items`, {
      method: "POST",
      headers: serviceHeaders(config, {
        "Content-Type": "application/json",
        Prefer: "return=minimal",
      }),
      body: JSON.stringify(row),
    });
    if (!res.ok) {
      console.error("Item insert failed:", res.status, await res.text());
      return false;
    }
    return true;
  } catch (error) {
    console.error("Item insert failed:", error);
    return false;
  }
}
