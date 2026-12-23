// supermama-widget — public request form for the Supermama website (no account needed).
//
//   GET  → { enabled, services, origins } for the form (only while the website_widget flag is on); origins are the
//          partner's own public sites, used by the form page to refuse being framed elsewhere
//   POST { name, phone, email?, service_id?, contact_pref?, preferred_time?, message?, consent: true, company? }
// The form lives in an iframe served from super.anacan.az (supermama-widget.html, loaded by widget/embed.js on the partner's site).
// CORS: only exact origins (SUPERMAMA_WIDGET_ORIGINS, default https://super.anacan.az, plus the website origins the
// partner saved in the CRM). `company` is a honeypot people never see. The IP is only kept as a salted sha256 for the
// rate limit (5 per hour per IP, 500 per day in total, in supermama_svc_widget_lead_v1); the route also has a
// per-minute public limit in the catalog. Never log form contents.
import { drainSupermamaNotifications } from '../_shared/supermama-notify.ts';
import { allowedWidgetOrigins, readJson, serviceClient, sha256Hex, smErrorCode } from '../_shared/supermama.ts';

const str = (v: unknown, max: number) => typeof v === 'string' ? v.trim().slice(0, max) : '';

Deno.serve(async (req) => {
  const origin = req.headers.get('origin') || '';
  const admin = serviceClient();
  const { data: config } = await admin.rpc('supermama_svc_widget_config_v1');
  const cfg = (config && typeof config === 'object' ? config : {}) as { enabled?: boolean; origins?: unknown; services?: unknown };
  if (!allowedWidgetOrigins(cfg.origins).includes(origin)) {
    return new Response(JSON.stringify({ error: 'forbidden' }), { status: 403, headers: { 'Content-Type': 'application/json' } });
  }
  const headers = {
    'Access-Control-Allow-Origin': origin, 'Vary': 'Origin', 'Access-Control-Allow-Headers': 'content-type',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS', 'Content-Type': 'application/json', 'Cache-Control': 'no-store',
  };
  const send = (body: Record<string, unknown>, status = 200) => new Response(JSON.stringify(body), { status, headers });
  if (req.method === 'OPTIONS') return new Response(null, { headers });
  if (req.method === 'GET') {
    return send({ enabled: cfg.enabled === true, services: cfg.enabled ? cfg.services ?? [] : [], origins: Array.isArray(cfg.origins) ? cfg.origins : [] });
  }
  if (req.method !== 'POST') return send({ error: 'method_not_allowed' }, 405);
  if (cfg.enabled !== true) return send({ ok: false, error: 'off' });

  const body = await readJson(req, 4000);
  if (!body) return send({ ok: false, error: 'invalid' });
  // Honeypot: bots fill every field; the answer looks like success so they do not retry.
  if (str(body.company, 200)) return send({ ok: true });
  if (body.consent !== true) return send({ ok: false, error: 'consent' });

  const ip = (req.headers.get('x-forwarded-for') || '').split(',')[0].trim();
  const salt = Deno.env.get('SUPERMAMA_WIDGET_SALT') || 'anacan-supermama-widget';
  const lead = {
    name: str(body.name, 80), phone: str(body.phone, 30), email: str(body.email, 254), service_id: str(body.service_id, 36),
    contact_pref: str(body.contact_pref, 10), preferred_time: str(body.preferred_time, 10), message: str(body.message, 1000), consent: 'true',
  };
  const { error } = await admin.rpc('supermama_svc_widget_lead_v1', { p: lead, p_ip_hash: await sha256Hex(`${salt}:${ip || 'none'}`) });
  if (error) {
    const code = smErrorCode(error.message);
    const known: Record<string, string> = {
      SM_RATE_LIMIT: 'rate_limited', SM_PHONE_INVALID: 'phone', SM_NAME_INVALID: 'name', SM_EMAIL_INVALID: 'email', SM_CONSENT_REQUIRED: 'consent', SM_FEATURE_OFF: 'off',
    };
    return send({ ok: false, error: known[code] ?? 'unavailable' });
  }
  // Tell the studio staff now (the 15-minute timer retries anything left). Never fails the visitor's request.
  try { await drainSupermamaNotifications(admin, 10); } catch { /* retried by the timer */ }
  return send({ ok: true });
});
