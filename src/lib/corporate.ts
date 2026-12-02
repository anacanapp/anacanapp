import { supabase } from '@/integrations/supabase/client';
import type { CorporateText } from '@/data/corporate';

// Company programme (supabase/migrations/20261202120000_corporate_program.sql, functions/corporate-join).
// An employee joins with a company code (/sirket/<CODE> QR link or typed) or a verified work e-mail; Premium then comes
// from a web_subscriptions row 'corp_<member>' that lives until the contract ends. The company sees counts only.

export const CORP_CODE_RE = /^[A-Z0-9][A-Z0-9-]{3,31}$/;
export const normalizeCorpCode = (raw: string | null | undefined): string | null => {
  const code = (raw ?? '').trim().toUpperCase().replace(/\s+/g, '');
  return CORP_CODE_RE.test(code) ? code : null;
};

export type CorpJoin = { ok: true; account: string | null; ends_at: string | null; already: boolean };
export type CorpFail = { ok: false; error: string; retry_in?: number };
export type CorpResult = CorpJoin | CorpFail | { ok: true; sent: true; account: string };

export async function corporateJoin(body: Record<string, unknown>): Promise<CorpResult> {
  try {
    const { data, error } = await supabase.functions.invoke('corporate-join', { body });
    const value = data as CorpResult | null;
    if (!error && value && typeof value.ok === 'boolean') return value;
    return { ok: false, error: 'unavailable' };
  } catch { return { ok: false, error: 'unavailable' }; }
}

export type CorpMembership = { account: string | null; ends_at?: string | null; live?: boolean; joined_at?: string };
export async function fetchCorporateMembership(): Promise<CorpMembership> {
  const rpc = supabase.rpc as unknown as (name: string) => Promise<{ data: unknown; error: { message: string } | null }>;
  const { data, error } = await rpc('corporate_my_membership_v1');
  if (error) return { account: null };
  return (data as CorpMembership | null) ?? { account: null };
}

/** Errors that will not change by trying again: a saved QR code is dropped. */
export const CORP_FINAL = new Set(['corp_code_not_found', 'corp_code_inactive', 'corp_code_full', 'corp_not_found', 'corp_inactive',
  'corp_full', 'corp_other_employer']);

export function corpErrorText(text: CorporateText, result: CorpFail): string {
  switch (result.error) {
    case 'corp_code_not_found': case 'corp_not_found': return text.err_code;
    case 'corp_code_inactive': return text.err_code_off;
    case 'corp_code_full': return text.err_code_full;
    case 'corp_full': return text.err_full;
    case 'corp_inactive': return text.err_inactive;
    case 'corp_other_employer': return text.err_other;
    case 'corp_domain_not_found': return text.err_domain;
    case 'corp_email_invalid': return text.err_email;
    case 'wrong_code': return text.err_wrong;
    case 'expired': case 'no_code': return text.err_expired;
    case 'too_many': return text.err_too_many;
    case 'rate_limited': return text.err_wait.replace('{seconds}', String(result.retry_in ?? 60));
    case 'send_failed': return text.err_send;
    default: return text.err_failed;
  }
}

/** Code from a /sirket/<CODE> link (web path, universal link or anacan:// scheme) or ?kod=. */
export function corpCodeFromUrl(url: string): string | null {
  try {
    const parsed = new URL(url, 'https://app.anacan.az');
    const path = parsed.protocol === 'anacan:' ? `/${parsed.host}${parsed.pathname}` : parsed.pathname;
    const match = path.match(/^\/sirket(?:\/([^/?#]+))?\/?$/i);
    if (!match) return null;
    return normalizeCorpCode(match[1] ? decodeURIComponent(match[1]) : parsed.searchParams.get('kod'));
  } catch { return null; }
}

const KEY = 'anacan:corp-code';
const TTL_MS = 30 * 24 * 3600 * 1000;
export const CORP_PENDING_EVENT = 'anacan:corp-pending';
export function savePendingCorp(raw: string, now = Date.now()): string | null {
  const code = normalizeCorpCode(raw);
  if (!code) return null;
  try { localStorage.setItem(KEY, JSON.stringify({ code, at: now })); } catch { /* storage blocked */ }
  try { window.dispatchEvent(new CustomEvent(CORP_PENDING_EVENT)); } catch { /* no window */ }
  return code;
}
export function readPendingCorp(now = Date.now()): string | null {
  try {
    const value = JSON.parse(localStorage.getItem(KEY) ?? 'null') as { code?: string; at?: number } | null;
    if (!value || typeof value.at !== 'number' || now - value.at > TTL_MS) { if (value) localStorage.removeItem(KEY); return null; }
    return normalizeCorpCode(value.code);
  } catch { return null; }
}
export function clearPendingCorp(): void { try { localStorage.removeItem(KEY); } catch { /* storage blocked */ } }

export const PREMIUM_QUERY_KEYS = ['premium-access-v1', 'subscription', 'household-premium', 'corporate-membership'];
