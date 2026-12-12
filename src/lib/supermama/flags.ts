// Supermama feature flags (app_settings key 'supermama', written in Admin › Supermama, read with supermama_flags_v1).
// The server already AND-s every key with `enabled`; parseFlags repeats it so a malformed answer is always "off".
// Flags only hide UI: every RPC and function checks the same flag on the server.

export const SUPERMAMA_FLAG_KEYS = [
  'enabled', 'home_card', 'services', 'booking', 'requests', 'courses', 'purchase', 'free_preview', 'ask_expert',
  'promo_codes', 'push_campaigns', 'community_label', 'banner', 'website_widget',
] as const;
export type SupermamaFlagKey = typeof SUPERMAMA_FLAG_KEYS[number];
export type SupermamaFlags = Record<SupermamaFlagKey, boolean>;

export const SUPERMAMA_FLAGS_OFF: SupermamaFlags = Object.freeze(
  Object.fromEntries(SUPERMAMA_FLAG_KEYS.map((key) => [key, false])) as SupermamaFlags,
);

/** Strict: only a real `true` turns a feature on, and nothing is on without `enabled`. Accepts a JSON-string record too. */
export function parseSupermamaFlags(raw: unknown): SupermamaFlags {
  let value = raw;
  if (typeof value === 'string') { try { value = JSON.parse(value); } catch { return SUPERMAMA_FLAGS_OFF; } }
  if (!value || typeof value !== 'object' || Array.isArray(value)) return SUPERMAMA_FLAGS_OFF;
  const record = value as Record<string, unknown>;
  const enabled = record.enabled === true;
  return Object.fromEntries(SUPERMAMA_FLAG_KEYS.map((key) => [key, enabled && record[key] === true])) as SupermamaFlags;
}

/** The partner page is reachable when the integration is on and at least one of its sections is. */
export function hubVisible(flags: SupermamaFlags): boolean {
  return flags.enabled && (flags.services || flags.booking || flags.requests || flags.courses || flags.ask_expert);
}
