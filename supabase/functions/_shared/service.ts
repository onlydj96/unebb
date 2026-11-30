// Service-role access to the database (PostgREST) and Storage.
//
// The service role bypasses Row Level Security: every query made with it
// must be scoped to the caller (`user_id=eq.<caller>`, `<caller>/…` paths).

export interface ServiceConfig {
  url: string; // SUPABASE_URL
  key: string; // SUPABASE_SERVICE_ROLE_KEY
}

/** The project URL and service key from the function's environment. */
export function serviceConfig(): ServiceConfig | null {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  return url && key ? { url: url.replace(/\/+$/, ""), key } : null;
}

export function serviceHeaders(
  config: ServiceConfig,
  extra: Record<string, string> = {},
): Record<string, string> {
  return { apikey: config.key, Authorization: `Bearer ${config.key}`, ...extra };
}
