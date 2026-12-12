// Pure validation helpers for admin-partner-venue-save (no Deno APIs, so the
// frontend test suite can exercise them too).

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export const isUuid = (value: unknown): value is string => typeof value === 'string' && UUID.test(value);

/** Venue PINs are typed by venue staff on the verify page (max 12 chars, trimmed). */
export function validatePin(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const pin = value.trim();
  return /^\S{4,12}$/.test(pin) ? pin : null;
}

type Field =
  | { kind: 'text'; required?: boolean; max: number }
  | { kind: 'url'; max: number }
  | { kind: 'int'; min: number; max: number; nullable?: boolean }
  | { kind: 'number'; nullable: true }
  | { kind: 'bool' }
  | { kind: 'countries' };

/** Only the columns the admin form edits. pin_hash and ids are never accepted here. */
export const VENUE_FIELDS: Record<string, Field> = {
  name: { kind: 'text', required: true, max: 200 },
  category_key: { kind: 'text', required: true, max: 64 },
  description: { kind: 'text', max: 4000 },
  logo_url: { kind: 'url', max: 1000 },
  cover_url: { kind: 'url', max: 1000 },
  address: { kind: 'text', max: 300 },
  city: { kind: 'text', max: 120 },
  phone: { kind: 'text', max: 60 },
  website: { kind: 'url', max: 1000 },
  instagram: { kind: 'text', max: 120 },
  discount_label: { kind: 'text', required: true, max: 200 },
  discount_value: { kind: 'number', nullable: true },
  discount_terms: { kind: 'text', max: 4000 },
  redemption_cooldown_hours: { kind: 'int', min: 0, max: 87_600 },
  redemption_lifetime_limit: { kind: 'int', min: 0, max: 1_000_000, nullable: true },
  qr_ttl_seconds: { kind: 'int', min: 1, max: 86_400 },
  is_active: { kind: 'bool' },
  is_featured: { kind: 'bool' },
  sort_order: { kind: 'int', min: -1_000_000, max: 1_000_000 },
  countries: { kind: 'countries' },
};

export const VENUE_COLUMNS = ['id', ...Object.keys(VENUE_FIELDS)].join(', ');

export type VenuePayloadResult = { ok: true; value: Record<string, unknown> } | { ok: false; field: string };

export function buildVenuePayload(input: unknown): VenuePayloadResult {
  if (!input || typeof input !== 'object' || Array.isArray(input)) return { ok: false, field: 'venue' };
  const source = input as Record<string, unknown>;
  const value: Record<string, unknown> = {};
  for (const [key, field] of Object.entries(VENUE_FIELDS)) {
    if (!(key in source)) {
      if (field.kind === 'text' && field.required) return { ok: false, field: key };
      continue;
    }
    const raw = source[key];
    switch (field.kind) {
      case 'text': {
        if (raw === null || raw === '') {
          if (field.required) return { ok: false, field: key };
          value[key] = null;
          break;
        }
        if (typeof raw !== 'string' || raw.length > field.max) return { ok: false, field: key };
        if (field.required && !raw.trim()) return { ok: false, field: key };
        value[key] = raw;
        break;
      }
      case 'url': {
        if (raw === null || raw === '') { value[key] = null; break; }
        if (typeof raw !== 'string' || raw.length > field.max) return { ok: false, field: key };
        let parsed: URL;
        try { parsed = new URL(raw.trim()); } catch { return { ok: false, field: key }; }
        if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') return { ok: false, field: key };
        value[key] = raw.trim();
        break;
      }
      case 'int': {
        if (raw === null && field.nullable) { value[key] = null; break; }
        if (typeof raw !== 'number' || !Number.isInteger(raw) || raw < field.min || raw > field.max) return { ok: false, field: key };
        value[key] = raw;
        break;
      }
      case 'number': {
        if (raw === null || raw === '') { value[key] = null; break; }
        if (typeof raw !== 'number' || !Number.isFinite(raw)) return { ok: false, field: key };
        value[key] = raw;
        break;
      }
      case 'bool': {
        if (typeof raw !== 'boolean') return { ok: false, field: key };
        value[key] = raw;
        break;
      }
      case 'countries': {
        if (raw === null) { value[key] = null; break; }
        if (!Array.isArray(raw) || raw.length > 300 || !raw.every((c) => typeof c === 'string' && /^[A-Z]{2}$/.test(c))) {
          return { ok: false, field: key };
        }
        value[key] = [...new Set(raw as string[])];
        break;
      }
    }
  }
  return { ok: true, value };
}
