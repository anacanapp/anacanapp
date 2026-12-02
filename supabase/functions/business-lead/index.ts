// business-lead — request form of anacan.az/az|ru|en business page (no account needed).
//
// Public, origin-locked to anacan.az (WEBSITE_ORIGINS). The row goes to business_leads through business_lead_insert_v1
// (service role; at most 5 requests per hour per hashed IP); the IP itself is never stored. The team is told by e-mail
// (Customer.io transactional, BUSINESS_LEAD_TO, default info@anacan.az) and sees every request in Admin › Korporativ.
// Outcomes the visitor must see come back as 200 {ok:false, error}. Never log the form contents.
import { createClient } from 'npm:@supabase/supabase-js@2';
import { WEBSITE_ORIGINS } from '../_shared/dodo.ts';

const cors = (origin: string) => ({
  'Access-Control-Allow-Origin': origin, 'Vary': 'Origin',
  'Access-Control-Allow-Headers': 'content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Content-Type': 'application/json', 'Cache-Control': 'no-store',
});
const EMAIL = /^[^@\s]{1,64}@[^@\s]+\.[^@\s]{2,}$/;
const SIZES = new Set(['1–49', '50–249', '250–999', '1000+']);
const str = (v: unknown, max: number) => typeof v === 'string' ? v.trim().slice(0, max) : '';
const esc = (v: string) => v.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('');
}

async function notify(lead: Record<string, string | boolean>, id: string): Promise<boolean> {
  const key = Deno.env.get('CUSTOMERIO_APP_API_KEY');
  const from = Deno.env.get('EMAIL_VERIFICATION_FROM');
  const to = Deno.env.get('BUSINESS_LEAD_TO') || 'info@anacan.az';
  if (!key || !from) return false;
  const host = Deno.env.get('CUSTOMERIO_REGION') === 'us' ? 'https://api.customer.io' : 'https://api-eu.customer.io';
  const rows: Array<[string, string]> = [
    ['Şirkət', String(lead.company)], ['Əlaqə şəxsi', String(lead.name)], ['Vəzifə', String(lead.role || '—')],
    ['E-poçt', String(lead.email)], ['Telefon', String(lead.phone || '—')], ['İşçi sayı', String(lead.company_size || '—')],
    ['Görüş istəyir', lead.wants_meeting ? `Bəli${lead.preferred_time ? ` (${lead.preferred_time})` : ''}` : 'Xeyr'],
    ['Dil', String(lead.language)], ['Qeyd', String(lead.message || '—')],
  ];
  const html = `<!doctype html><html lang="az"><body style="font-family:Inter,Arial,sans-serif;color:#333">
<h2 style="color:#bd353d">Yeni korporativ müraciət</h2><table cellpadding="6" style="border-collapse:collapse">
${rows.map(([k, v]) => `<tr><td style="color:#786b63;vertical-align:top">${esc(k)}</td><td>${esc(v).replace(/\n/g, '<br>')}</td></tr>`).join('')}
</table><p style="color:#786b63;font-size:13px">Admin › Korporativ › Müraciətlər · ${esc(id)}</p></body></html>`;
  const text = rows.map(([k, v]) => `${k}: ${v}`).join('\n');
  const response = await fetch(`${host}/v1/send/email`, {
    method: 'POST', headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ to, from, reply_to: String(lead.email), subject: `Korporativ müraciət: ${String(lead.company).slice(0, 80)}`,
      body: html, plaintext_body: text, identifiers: { email: to }, send_to_unsubscribed: true, tracked: false }),
    signal: AbortSignal.timeout(15_000),
  });
  if (!response.ok) console.error('[business-lead] notify failed:', response.status);
  return response.ok;
}

Deno.serve(async (req) => {
  const origin = req.headers.get('origin') || '';
  if (!WEBSITE_ORIGINS.includes(origin)) return new Response(JSON.stringify({ error: 'forbidden' }), { status: 403, headers: { 'Content-Type': 'application/json' } });
  const headers = cors(origin);
  const reply = (body: Record<string, unknown>, status = 200) => new Response(JSON.stringify(body), { status, headers });
  if (req.method === 'OPTIONS') return new Response(null, { headers });
  if (req.method !== 'POST') return reply({ error: 'method_not_allowed' }, 405);

  let body: Record<string, unknown> = {};
  try {
    const raw = await req.text();
    if (raw.length > 6000) return reply({ ok: false, error: 'too_long' });
    body = JSON.parse(raw);
  } catch { return reply({ ok: false, error: 'invalid' }); }
  // Honeypot: a hidden field people never fill.
  if (str(body.website, 200)) return reply({ ok: true });

  const lead = {
    company: str(body.company, 120), name: str(body.name, 100), role: str(body.role, 100), email: str(body.email, 254).toLowerCase(),
    phone: str(body.phone, 30), company_size: SIZES.has(str(body.company_size, 30)) ? str(body.company_size, 30) : '',
    wants_meeting: body.wants_meeting === true, preferred_time: str(body.preferred_time, 60), message: str(body.message, 2000),
    language: ['az', 'ru', 'en'].includes(String(body.language)) ? String(body.language) : 'az', source_page: str(body.source_page, 200),
  };
  if (!lead.company || !lead.name || !EMAIL.test(lead.email)) return reply({ ok: false, error: 'invalid' });

  const ip = (req.headers.get('x-forwarded-for') || '').split(',')[0].trim();
  const salt = Deno.env.get('BUSINESS_LEAD_SALT') || 'anacan-business-lead';
  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await admin.rpc('business_lead_insert_v1', { p: { ...lead, ip_hash: ip ? await sha256(`${salt}:${ip}`) : '' } });
  if (error) return reply({ ok: false, error: error.message?.includes('LEAD_RATE_LIMIT') ? 'rate_limited' : 'unavailable' });
  const id = String(data?.id ?? '');
  try { if (await notify(lead, id)) await admin.rpc('business_lead_notified_v1', { p_id: id }); } catch { /* the lead is saved; admin shows it */ }
  return reply({ ok: true });
});
