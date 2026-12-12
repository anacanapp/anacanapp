// Shared helpers of the Supermama functions (supermama-pay, supermama-video, supermama-widget, supermama-crm).
// Business rules live in the database (supermama_* RPCs); these functions only add what needs the service role:
// signed storage URLs, payment providers and the public website endpoint. Never log personal data or provider payloads.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.49.1';

export type Admin = ReturnType<typeof createClient>;
export const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function serviceClient(): Admin {
  return createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    { auth: { persistSession: false, autoRefreshToken: false } });
}

/** A client that acts as the caller (their JWT), so RPCs apply the caller's own staff/admin checks. */
export function callerClient(authorization: string): Admin {
  return createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
    auth: { persistSession: false, autoRefreshToken: false }, global: { headers: { Authorization: authorization } },
  });
}

/** CORS for functions called by the app and the CRM with a user token (both are first-party web origins). */
export const userCors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Content-Type': 'application/json', 'Cache-Control': 'no-store',
};

export const reply = (status: number, body: Record<string, unknown>, headers: Record<string, string> = userCors) =>
  new Response(JSON.stringify(body), { status, headers });

/** The stable code of a database refusal (SM_FEATURE_OFF, SM_RATE_LIMIT, ...), never the raw database message. */
export function smErrorCode(message: unknown): string {
  const match = typeof message === 'string' ? /\b(SM_[A-Z_]+|ADMIN_ONLY)\b/.exec(message) : null;
  return match ? match[1] : 'SM_UNAVAILABLE';
}

export async function readJson(req: Request, maxBytes = 8192): Promise<Record<string, unknown> | null> {
  try {
    const raw = await req.text();
    if (raw.length > maxBytes) return null;
    const value = JSON.parse(raw);
    return value && typeof value === 'object' && !Array.isArray(value) ? value as Record<string, unknown> : null;
  } catch { return null; }
}

export async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('');
}

/** Origins allowed to call the public widget endpoint: the CRM host (which serves the widget iframe), env extras and
 *  the partner's own site origins saved in the CRM settings. Only exact https origins are accepted. */
export function allowedWidgetOrigins(saved: unknown): string[] {
  const env = (Deno.env.get('SUPERMAMA_WIDGET_ORIGINS') || 'https://super.anacan.az').split(/[\s,]+/);
  const list = [...env, ...(Array.isArray(saved) ? saved : [])];
  return [...new Set(list.filter((o): o is string => typeof o === 'string' && /^https:\/\/[a-z0-9.-]+(:\d{2,5})?$/.test(o)))];
}

/** Store products per course, from SUPERMAMA_STORE_PRODUCTS = {"<course uuid>": {"ios": "...", "android": "..."}}. */
export function storeProducts(): Record<string, { ios?: string; android?: string }> {
  try {
    const value = JSON.parse(Deno.env.get('SUPERMAMA_STORE_PRODUCTS') || '{}');
    if (!value || typeof value !== 'object' || Array.isArray(value)) return {};
    const out: Record<string, { ios?: string; android?: string }> = {};
    for (const [course, ids] of Object.entries(value as Record<string, unknown>)) {
      if (!UUID.test(course) || !ids || typeof ids !== 'object') continue;
      const entry = ids as Record<string, unknown>;
      const pick = (v: unknown) => typeof v === 'string' && /^[A-Za-z0-9._:-]{3,160}$/.test(v) ? v : undefined;
      out[course] = { ios: pick(entry.ios), android: pick(entry.android) };
    }
    return out;
  } catch { return {}; }
}
