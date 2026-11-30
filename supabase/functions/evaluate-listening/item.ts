// Loads the reference of one listening item for evaluate-listening.

import { type ServiceConfig, serviceHeaders } from "../_shared/service.ts";
import { parseStoredItem, type StoredItem } from "./prompts.ts";

export type ItemLookup =
  | { ok: true; item: StoredItem }
  | { ok: false; status: 404 | 500; message: string };

/**
 * The caller's item [itemId]. The query is scoped to [userId] because the
 * service role bypasses RLS: another learner's item is "not found", and the
 * reference never comes from the client.
 */
export async function loadItem(
  config: ServiceConfig,
  userId: string,
  itemId: string,
): Promise<ItemLookup> {
  const query = `id=eq.${itemId}&user_id=eq.${userId}` +
    "&select=language,native_language,text,translation,units";
  let rows: unknown;
  try {
    const res = await fetch(`${config.url}/rest/v1/listening_items?${query}`, {
      headers: serviceHeaders(config),
    });
    if (!res.ok) {
      console.error("Item read failed:", res.status, await res.text());
      return { ok: false, status: 500, message: "Database read failed" };
    }
    rows = await res.json();
  } catch (error) {
    console.error("Item read failed:", error);
    return { ok: false, status: 500, message: "Database read failed" };
  }
  const row = Array.isArray(rows) ? rows[0] : null;
  if (!row) return { ok: false, status: 404, message: "Listening item not found" };
  const item = parseStoredItem(row);
  if (!item) {
    console.error("Malformed listening item:", itemId);
    return { ok: false, status: 500, message: "Listening item is malformed" };
  }
  return { ok: true, item };
}
