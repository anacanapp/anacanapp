// corporate-join — an employee joins their employer's Anacan programme (20261202120000_corporate_program.sql).
//
// Actions (signed-in user):
//   { action: 'code', code }            join with a company code / QR code
//   { action: 'email_start', email }    work e-mail on a company domain → 6-digit code by e-mail
//   { action: 'email_confirm', email, code }  verify the code and join
// After a join the entitlement is synced at once (the web_subscriptions row 'corp_<member>' is merged like a web pass).
// Outcomes the person must see come back as 200 {ok:false, error} because the functions router replaces non-2xx bodies.
// The work e-mail is never stored in clear text: only sha256(lower(email)) on the member row and the OTP row.
// Never log codes, e-mail addresses or keys.
import { createClient } from 'npm:@supabase/supabase-js@2';
import { requireUser } from '../_shared/auth.ts';
import { syncEntitlementForUser } from '../_shared/revenuecat-sync.ts';

const headers = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Content-Type': 'application/json', 'Cache-Control': 'no-store',
};
const json = (status: number, body: Record<string, unknown>) => new Response(JSON.stringify(body), { status, headers });
const outcome = (error: string, extra: Record<string, unknown> = {}) => json(200, { ok: false, error, ...extra });

const CODE_TTL_MS = 15 * 60_000;
const COOLDOWN_MS = 60_000;
const WINDOW_MS = 60 * 60_000;
const MAX_SENDS_PER_WINDOW = 5;
const MAX_ATTEMPTS = 5;
const EMAIL = /^[^@\s]{1,64}@[a-z0-9.-]+\.[a-z]{2,}$/;
const KNOWN = ['CORP_CODE_NOT_FOUND', 'CORP_CODE_INACTIVE', 'CORP_CODE_FULL', 'CORP_NOT_FOUND', 'CORP_INACTIVE', 'CORP_FULL',
  'CORP_OTHER_EMPLOYER', 'CORP_DOMAIN_NOT_FOUND', 'CORP_EMAIL_INVALID'];
const corpError = (message: string | undefined) => KNOWN.find((k) => message?.includes(k))?.toLowerCase() ?? null;

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('');
}
function equal(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}
const newCode = () => String(crypto.getRandomValues(new Uint32Array(1))[0] % 1_000_000).padStart(6, '0');
const esc = (v: string) => v.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));

const COPY: Record<string, { subject: string; heading: string; intro: string; expires: string; ignore: string }> = {
  az: { subject: 'Anacan iş yeri kodu: {code}', heading: 'İş e-poçtunuzu təsdiqləyin',
    intro: '{company} şirkətinin Anacan proqramına qoşulmaq üçün bu kodu tətbiqə daxil edin:', expires: 'Kod 15 dəqiqə etibarlıdır.',
    ignore: 'Bu sorğunu siz etməmisinizsə, məktubu nəzərə almayın.' },
  ru: { subject: 'Код Anacan для работы: {code}', heading: 'Подтвердите рабочую почту',
    intro: 'Чтобы подключиться к программе Anacan компании {company}, введите этот код в приложении:', expires: 'Код действует 15 минут.',
    ignore: 'Если вы не запрашивали код, просто проигнорируйте письмо.' },
  en: { subject: 'Your Anacan workplace code: {code}', heading: 'Confirm your work e-mail',
    intro: 'To join the {company} Anacan programme, enter this code in the app:', expires: 'The code is valid for 15 minutes.',
    ignore: 'If you did not ask for this, you can ignore this e-mail.' },
};

async function sendCode(userId: string, to: string, language: string, company: string, code: string): Promise<boolean> {
  const key = Deno.env.get('CUSTOMERIO_APP_API_KEY');
  const from = Deno.env.get('EMAIL_VERIFICATION_FROM');
  if (!key || !from) return false;
  const host = Deno.env.get('CUSTOMERIO_REGION') === 'us' ? 'https://api.customer.io' : 'https://api-eu.customer.io';
  const c = COPY[language] ?? COPY.az;
  const subject = c.subject.replace('{code}', code);
  const intro = c.intro.replace('{company}', company);
  const html = `<!doctype html><html lang="${language}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="margin:0;background:#fff4f1;font-family:Inter,Segoe UI,Roboto,Helvetica,Arial,sans-serif;color:#333">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="padding:32px 12px"><tr><td align="center">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:460px;background:#fff;border-radius:20px;padding:32px 28px">
<tr><td style="font-size:20px;font-weight:800;color:#ff5a5f;padding-bottom:18px">Anacan</td></tr>
<tr><td style="font-size:18px;font-weight:800;padding-bottom:8px">${esc(c.heading)}</td></tr>
<tr><td style="font-size:15px;line-height:1.55;color:#555;padding-bottom:20px">${esc(intro)}</td></tr>
<tr><td align="center" style="padding-bottom:20px"><div style="display:inline-block;font-size:34px;font-weight:800;letter-spacing:8px;background:#ffe7e1;border-radius:14px;padding:14px 22px" dir="ltr">${code}</div></td></tr>
<tr><td style="font-size:14px;color:#555;padding-bottom:10px">${esc(c.expires)}</td></tr>
<tr><td style="font-size:13px;color:#888">${esc(c.ignore)}</td></tr>
</table></td></tr></table></body></html>`;
  const text = `${c.heading}\n\n${intro}\n\n${code}\n\n${c.expires}\n${c.ignore}\n\nhttps://anacan.az`;
  const response = await fetch(`${host}/v1/send/email`, {
    method: 'POST', headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ to, from, subject, body: html, plaintext_body: text, identifiers: { id: userId },
      send_to_unsubscribed: true, tracked: false, disable_message_retention: true }),
    signal: AbortSignal.timeout(15_000),
  });
  if (!response.ok) console.error('[corporate-join] send failed:', response.status);
  return response.ok;
}

// deno-lint-ignore no-explicit-any
async function joined(userId: string, data: any) {
  try { await syncEntitlementForUser(userId); } catch { /* the next app open syncs too */ }
  return json(200, { ok: true, account: data?.account ?? null, ends_at: data?.ends_at ?? null, already: data?.already === true });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers });
  if (req.method !== 'POST') return json(405, { error: 'method_not_allowed' });
  const auth = await requireUser(req);
  if (auth.error) return auth.error;
  const userId = auth.user.id;

  let body: Record<string, unknown> = {};
  try {
    const raw = await req.text();
    if (raw.length > 1024) return json(413, { error: 'payload_too_large' });
    body = JSON.parse(raw);
  } catch { return json(400, { error: 'invalid_payload' }); }
  const action = body.action;
  const language = typeof body.language === 'string' && COPY[body.language] ? body.language : 'az';
  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    { auth: { persistSession: false, autoRefreshToken: false } });

  if (action === 'code') {
    const code = typeof body.code === 'string' ? body.code.trim().toUpperCase() : '';
    if (!/^[A-Z0-9][A-Z0-9-]{3,31}$/.test(code)) return outcome('corp_code_not_found');
    const { data, error } = await admin.rpc('corporate_join_code_v1', { p_user: userId, p_code: code });
    if (error) return outcome(corpError(error.message) ?? 'unavailable');
    return joined(userId, data);
  }

  const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';
  if (action !== 'email_start' && action !== 'email_confirm') return json(400, { error: 'invalid_action' });
  if (!EMAIL.test(email) || email.length > 254) return outcome('corp_email_invalid');
  const emailHash = await sha256(email);
  const { data: domain, error: domainError } = await admin.rpc('corporate_domain_account_v1', { p_email: email });
  if (domainError) return outcome(corpError(domainError.message) ?? 'unavailable');
  const accountId = String(domain?.account_id ?? '');
  const company = String(domain?.account ?? '');
  const { data: row } = await admin.from('corporate_email_otps').select('*').eq('user_id', userId).maybeSingle();
  const now = Date.now();

  if (action === 'email_start') {
    if (row?.last_sent_at && now - Date.parse(row.last_sent_at) < COOLDOWN_MS) {
      return outcome('rate_limited', { retry_in: Math.ceil((COOLDOWN_MS - (now - Date.parse(row.last_sent_at))) / 1000) });
    }
    const inWindow = row?.window_started_at && now - Date.parse(row.window_started_at) < WINDOW_MS;
    const sends = inWindow ? (row?.sends_in_window ?? 0) : 0;
    if (sends >= MAX_SENDS_PER_WINDOW) return outcome('rate_limited', { retry_in: Math.ceil((WINDOW_MS - (now - Date.parse(row!.window_started_at))) / 1000) });
    const code = newCode();
    const salt = crypto.randomUUID();
    const { error } = await admin.from('corporate_email_otps').upsert({
      user_id: userId, account_id: accountId, email_hash: emailHash, code_hash: await sha256(`${salt}:${code}`), salt, attempts: 0,
      expires_at: new Date(now + CODE_TTL_MS).toISOString(), last_sent_at: new Date(now).toISOString(),
      window_started_at: inWindow ? row!.window_started_at : new Date(now).toISOString(), sends_in_window: sends + 1,
    }, { onConflict: 'user_id' });
    if (error) return outcome('unavailable');
    if (!(await sendCode(userId, email, language, company, code))) return outcome('send_failed');
    return json(200, { ok: true, sent: true, account: company });
  }

  // email_confirm
  const code = typeof body.code === 'string' ? body.code.trim() : '';
  if (!row || row.email_hash !== emailHash || row.account_id !== accountId) return outcome('no_code');
  if (Date.parse(row.expires_at) < now) return outcome('expired');
  if (row.attempts >= MAX_ATTEMPTS) return outcome('too_many');
  if (!/^\d{6}$/.test(code) || !equal(await sha256(`${row.salt}:${code}`), row.code_hash)) {
    await admin.from('corporate_email_otps').update({ attempts: row.attempts + 1 }).eq('id', row.id);
    return outcome('wrong_code');
  }
  await admin.from('corporate_email_otps').delete().eq('id', row.id);
  const { data, error } = await admin.rpc('corporate_join_email_v1', { p_user: userId, p_account: accountId, p_email_hash: emailHash });
  if (error) return outcome(corpError(error.message) ?? 'unavailable');
  return joined(userId, data);
});
