// premium-gift — anacan.az "Premium hədiyyə et" (website/premium/hediyye/), a guest checkout with Epoint (AZN).
// GET                       → { ready, currency, prices: {monthly, yearly}, was, kind } (the offer the website sells now:
//                              the running campaign, else the standard web price; web_premium_offer_v1)
// GET  ?order=<id>&k=<key>  → the giver's order: status, plan and, once paid, the gift code and card fields. Only the
//                              browser that started the order holds the key (its SHA-256 is on the order). A pending
//                              order is re-checked with Epoint get-status, so a late callback never hides a paid gift.
// POST { plan, email, giver_name?, recipient_name?, message?, theme?, language, consent }
//                           → creates the order at the server price and returns the Epoint payment page plus the key.
// The code is created only after the signed Epoint callback (epoint-payment) or get-status confirms the payment and
// the amount (premium_gift_issue_v1). The recipient redeems it in the app through promo-redeem.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.49.1';
import { epointConfig, epointLanguage, epointRequest, isCheckoutUrl } from '../_shared/epoint.ts';
import { WEBSITE_ORIGINS } from '../_shared/dodo.ts';
import { applyGiftResult, GIFT_SITE, giftLang, REDEEM_LINK, sha256Hex } from '../_shared/premium-gift.ts';

const EMAIL = /^[^\s@]{1,64}@[^\s@]{1,190}\.[a-z]{2,24}$/i;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const KEY = /^[A-Za-z0-9_-]{43}$/;
const THEMES = ['coral', 'night', 'mint', 'gold'];
export const GIFT_CONSENT_VERSION = 'gift-terms-v1';
const CONTROL = /[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2066-\u2069]/g;

function headersFor(origin: string | null) {
  return {
    'Access-Control-Allow-Origin': origin && WEBSITE_ORIGINS.includes(origin) ? origin : WEBSITE_ORIGINS[0],
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    Vary: 'Origin', 'Content-Type': 'application/json', 'Cache-Control': 'no-store',
  };
}
/** Plain one-line text: no control or direction marks, collapsed spaces, cut to max characters. */
export function cleanText(value: unknown, max: number, multiline = false): string {
  if (typeof value !== 'string') return '';
  let text = value.replace(/\r\n?/g, '\n').replace(CONTROL, (c) => (multiline && c === '\n' ? c : ' '));
  text = multiline ? text.split('\n').map((line) => line.replace(/\s+/g, ' ').trim()).join('\n').replace(/\n{3,}/g, '\n\n')
    : text.replace(/\s+/g, ' ');
  return [...text.trim()].slice(0, max).join('').trim();
}

// Status checks per isolate: Epoint get-status at most once every 8 s per order.
const lastCheck = new Map<string, number>();
const toBase64Url = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');

interface Offer { active: boolean; kind?: string; plans?: { monthly?: { price: number; was: number | null }; yearly?: { price: number; was: number | null } } }
function offerPrices(offer: unknown) {
  const o = (offer && typeof offer === 'object' ? offer : {}) as Offer;
  const price = (x: unknown) => { const n = Number(x); return Number.isFinite(n) && n >= 0.5 && n <= 500 ? Math.round(n * 100) / 100 : null; };
  const monthly = price(o.plans?.monthly?.price), yearly = price(o.plans?.yearly?.price);
  if (!o.active || !monthly || !yearly) return null;
  return { kind: o.kind === 'campaign' ? 'campaign' : 'standard', prices: { monthly, yearly },
    was: { monthly: price(o.plans?.monthly?.was), yearly: price(o.plans?.yearly?.was) } };
}

Deno.serve(async (req) => {
  const origin = req.headers.get('origin');
  const headers = headersFor(origin);
  const reply = (status: number, body: Record<string, unknown>) => new Response(JSON.stringify(body), { status, headers });
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers });
  if (origin && !WEBSITE_ORIGINS.includes(origin)) return reply(403, { error: 'origin_not_allowed' });

  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    { auth: { persistSession: false, autoRefreshToken: false } });
  const config = await epointConfig(admin);
  const url = new URL(req.url);

  if (req.method === 'GET' && !url.searchParams.has('order')) {
    const { data: offer } = await admin.rpc('web_premium_offer_v1');
    const view = offerPrices(offer);
    const ready = config.merchantLive && !!view;
    return reply(200, { ready, currency: 'AZN', prices: ready ? view!.prices : null, was: ready ? view!.was : null, kind: ready ? view!.kind : null });
  }

  if (req.method === 'GET') {
    const orderId = url.searchParams.get('order') ?? '', key = url.searchParams.get('k') ?? '';
    if (!UUID.test(orderId) || !KEY.test(key)) return reply(404, { error: 'not_found' });
    const select = 'id,plan,amount,status,giver_name,recipient_name,message,card_theme,language,campaign_id,view_token_hash,created_at,email_sent_at';
    let { data: order } = await admin.from('premium_gift_orders').select(select).eq('id', orderId).maybeSingle();
    if (!order || order.view_token_hash !== await sha256Hex(key)) return reply(404, { error: 'not_found' });
    // Pending and older than a few seconds: ask Epoint directly (the callback may still be on its way).
    const now = Date.now();
    if (order.status === 'pending' && config.merchantLive && now - Date.parse(order.created_at) > 5_000
      && now - (lastCheck.get(orderId) ?? 0) > 8_000) {
      lastCheck.set(orderId, now);
      if (lastCheck.size > 2000) for (const [id, at] of lastCheck) if (now - at > 60_000) lastCheck.delete(id);
      try {
        const { result } = await epointRequest(config, 'get-status', { order_id: orderId });
        if (result.status === 'success') {
          await applyGiftResult(admin, config, { order_id: orderId, status: 'success', transaction: result.transaction, amount: result.amount });
        } else if (['failed', 'error', 'returned'].includes(String(result.status)) && now - Date.parse(order.created_at) > 60_000) {
          await applyGiftResult(admin, config, { order_id: orderId, status: String(result.status) });
        }
      } catch (e) {
        console.error('[premium-gift] status check failed:', e instanceof Error ? e.message.slice(0, 80) : 'unknown');
      }
      ({ data: order } = await admin.from('premium_gift_orders').select(select).eq('id', orderId).maybeSingle());
      if (!order) return reply(404, { error: 'not_found' });
    }
    let code: string | null = null, redeemed = false;
    if (order.status === 'paid' && order.campaign_id) {
      const { data: campaign } = await admin.from('promo_campaigns').select('code').eq('id', order.campaign_id).maybeSingle();
      code = campaign?.code ?? null;
      const { count } = await admin.from('promo_redemptions').select('id', { count: 'exact', head: true })
        .eq('campaign_id', order.campaign_id).eq('status', 'granted');
      redeemed = (count ?? 0) > 0;
    }
    return reply(200, { status: order.status, plan: order.plan, amount: Number(order.amount), currency: 'AZN',
      giver_name: order.giver_name, recipient_name: order.recipient_name, message: order.message, theme: order.card_theme,
      language: order.language, code, link: code ? REDEEM_LINK + code : null, redeemed, emailed: !!order.email_sent_at });
  }

  if (req.method !== 'POST') return reply(405, { error: 'method_not_allowed' });
  let body: Record<string, unknown>;
  try {
    const raw = await req.text();
    if (raw.length > 4096) return reply(413, { error: 'payload_too_large' });
    body = JSON.parse(raw);
    if (!body || typeof body !== 'object' || Array.isArray(body)) throw new Error();
  } catch { return reply(400, { error: 'invalid_payload' }); }

  const plan = body.plan === 'monthly' || body.plan === 'yearly' ? body.plan : null;
  if (!plan) return reply(400, { error: 'invalid_plan' });
  const email = cleanText(body.email, 254).toLowerCase();
  if (!EMAIL.test(email)) return reply(400, { error: 'invalid_email' });
  const giver = cleanText(body.giver_name, 40), recipient = cleanText(body.recipient_name, 40), message = cleanText(body.message, 240, true);
  if (giver && giver.length < 2) return reply(400, { error: 'invalid_giver_name' });
  if (body.consent !== GIFT_CONSENT_VERSION) return reply(400, { error: 'consent_required' });
  const theme = THEMES.includes(body.theme as string) ? body.theme as string : 'coral';
  const lang = giftLang(body.language);

  const { data: offer } = await admin.rpc('web_premium_offer_v1');
  const view = offerPrices(offer);
  if (!config.merchantLive || !view) return reply(503, { error: 'payments_unavailable' });
  const since = new Date(Date.now() - 60 * 60_000).toISOString();
  const { count } = await admin.from('premium_gift_orders').select('id', { count: 'exact', head: true }).eq('email', email).gte('created_at', since);
  if ((count ?? 0) >= 8) return reply(429, { error: 'too_many_orders' });

  const amount = view.prices[plan];
  const key = toBase64Url(crypto.getRandomValues(new Uint8Array(32)));
  const { data: order, error } = await admin.from('premium_gift_orders').insert({
    plan, amount, email, giver_name: giver || null, recipient_name: recipient || null, message: message || null, card_theme: theme,
    language: lang, view_token_hash: await sha256Hex(key), consent_version: GIFT_CONSENT_VERSION,
  }).select('id').single();
  if (error || !order) return reply(500, { error: 'order_not_saved' });

  const back = `${GIFT_SITE}index.html?lang=${lang}&order=${order.id}`;
  try {
    const { ok, httpStatus, result } = await epointRequest(config, 'request', {
      amount: amount.toFixed(2), currency: 'AZN', language: epointLanguage(lang), order_id: order.id,
      description: `Anacan Premium hədiyyə — ${plan === 'yearly' ? '12' : '1'} ay`,
      success_redirect_url: `${back}&odenis=ugurlu`, error_redirect_url: `${back}&odenis=xeta`,
    });
    const checkout = typeof result.redirect_url === 'string' ? result.redirect_url : '';
    if (!ok || result.status !== 'success' || !isCheckoutUrl(checkout)) {
      console.error('[premium-gift] epoint request rejected:', JSON.stringify({ http: httpStatus, status: result.status ?? null,
        message: typeof result.message === 'string' ? result.message.slice(0, 120) : null }));
      throw new Error('epoint_no_url');
    }
    const transaction = typeof result.transaction === 'string' ? result.transaction.slice(0, 128) : null;
    await admin.from('premium_gift_orders').update({ provider_transaction: transaction, updated_at: new Date().toISOString() }).eq('id', order.id);
    return reply(200, { checkout_url: checkout, order_id: order.id, key, amount, plan, currency: 'AZN' });
  } catch (e) {
    console.error('[premium-gift] payment start failed:', e instanceof Error ? e.message : 'unknown');
    await admin.from('premium_gift_orders').update({ status: 'failed', provider_status: 'request_failed', updated_at: new Date().toISOString() }).eq('id', order.id);
    return reply(502, { error: 'checkout_unavailable' });
  }
});
