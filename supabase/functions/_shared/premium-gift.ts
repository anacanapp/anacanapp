// Premium gift orders (anacan.az/website/premium/hediyye/) share the Epoint merchant Result URL with books, cakes and
// passes. epoint-payment checks the callback signature; here the payment is confirmed with get-status, the paid amount
// must equal the server price on the order, and only then premium_gift_issue_v1 creates the one-time gift code
// (a promo_campaigns row with gift = true, redeemed in the app through promo-redeem). The giver gets the code by e-mail
// too, so a closed tab never loses a paid gift.
import { epointRequest, type EpointConfig } from './epoint.ts';

const ORDER_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const GIFT_LANGS = ['az', 'en', 'ru', 'tr'] as const;
export type GiftLang = typeof GIFT_LANGS[number];
export const giftLang = (value: unknown): GiftLang => (GIFT_LANGS as readonly string[]).includes(value as string) ? value as GiftLang : 'az';
export const GIFT_SITE = 'https://anacan.az/website/premium/hediyye/';
export const REDEEM_LINK = 'https://app.anacan.az/h/';

export async function sha256Hex(value: string) {
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)));
  return [...digest].map(byte => byte.toString(16).padStart(2, '0')).join('');
}

// deno-lint-ignore no-explicit-any
export async function isGiftOrder(admin: any, orderId: unknown): Promise<boolean> {
  if (typeof orderId !== 'string' || !ORDER_ID.test(orderId)) return false;
  const { data } = await admin.from('premium_gift_orders').select('id').eq('id', orderId).maybeSingle();
  return !!data;
}

export type GiftResult = 'paid' | 'duplicate' | 'failed' | 'not_found' | 'not_confirmed' | 'grant_failed';

// deno-lint-ignore no-explicit-any
export async function applyGiftResult(admin: any, config: EpointConfig, payload: Record<string, unknown>): Promise<GiftResult> {
  const orderId = typeof payload.order_id === 'string' && ORDER_ID.test(payload.order_id) ? payload.order_id : null;
  if (!orderId) return 'not_found';
  const { data: order } = await admin.from('premium_gift_orders')
    .select('id,plan,amount,status,email,giver_name,recipient_name,message,language').eq('id', orderId).maybeSingle();
  if (!order) return 'not_found';
  if (order.status === 'paid') return 'duplicate';
  const now = new Date().toISOString();
  if (payload.status !== 'success') {
    await admin.from('premium_gift_orders').update({ status: 'failed', provider_status: String(payload.status ?? 'unknown').slice(0, 40), updated_at: now })
      .eq('id', orderId).eq('status', 'pending');
    return 'failed';
  }
  const { result: status } = await epointRequest(config, 'get-status', { order_id: orderId });
  const paid = Number(status.amount ?? payload.amount);
  if (status.status !== 'success' || !Number.isFinite(paid) || Math.abs(paid - Number(order.amount)) > 0.001) return 'not_confirmed';
  const transaction = typeof payload.transaction === 'string' ? payload.transaction.slice(0, 128)
    : typeof status.transaction === 'string' ? status.transaction.slice(0, 128) : null;
  const { data: issued, error } = await admin.rpc('premium_gift_issue_v1', { p_order: orderId, p_transaction: transaction, p_amount: paid });
  if (error || !issued?.code) {
    console.error('[premium-gift] issue failed:', error?.message?.slice(0, 120) ?? 'no code');
    return 'grant_failed';
  }
  if (issued.duplicate === true) return 'duplicate';
  await admin.from('analytics_events').insert({ user_id: null, event_name: 'premium_gift_purchased', event_category: 'commerce', platform: 'server',
    event_data: { order_id: orderId, plan: order.plan, value: Number(order.amount), currency: 'AZN', language: order.language } });
  const sent = await sendGiftEmail({ to: order.email, code: String(issued.code), plan: order.plan, lang: giftLang(order.language),
    recipient: order.recipient_name, giver: order.giver_name, orderId });
  if (sent) await admin.from('premium_gift_orders').update({ email_sent_at: new Date().toISOString() }).eq('id', orderId);
  return 'paid';
}

const escapeHtml = (value: string) => value.replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[char]!));

const EMAIL_COPY: Record<GiftLang, { subject: string; title: string; intro: (plan: string, to: string | null) => string; how: string; steps: string[];
  link: string; valid: string; plans: { monthly: string; yearly: string }; footer: string }> = {
  az: {
    subject: 'Anacan Premium hədiyyəniz hazırdır 🎁', title: 'Hədiyyəniz hazırdır 🎁',
    intro: (plan, to) => `Təşəkkür edirik! ${to ? `<b>${to}</b> üçün ` : ''}<b>${plan}</b> Anacan Premium hədiyyə kodu aşağıdadır.`,
    how: 'Necə aktivləşdirmək olar', steps: ['Anacan tətbiqini yükləyib daxil olun.', 'Profil › Hədiyyə kodu bölməsinə kodu yazın, ya da aşağıdakı linki açın.', 'Premium dərhal aktivləşir.'],
    link: 'Hədiyyəni aç', valid: 'Kod bir dəfə istifadə olunur və 12 ay ərzində aktivləşdirilə bilər.',
    plans: { monthly: '1 aylıq', yearly: '1 illik' }, footer: 'Sifariş',
  },
  en: {
    subject: 'Your Anacan Premium gift is ready 🎁', title: 'Your gift is ready 🎁',
    intro: (plan, to) => `Thank you! Here is the gift code for <b>${plan}</b> of Anacan Premium${to ? ` for <b>${to}</b>` : ''}.`,
    how: 'How to activate', steps: ['Install the Anacan app and sign in.', 'Enter the code in Profile › Gift code, or open the link below.', 'Premium starts right away.'],
    link: 'Open the gift', valid: 'The code works once and can be activated within 12 months.',
    plans: { monthly: '1 month', yearly: '1 year' }, footer: 'Order',
  },
  ru: {
    subject: 'Ваш подарок Anacan Premium готов 🎁', title: 'Подарок готов 🎁',
    intro: (plan, to) => `Спасибо! Ниже код подарка: Anacan Premium на <b>${plan}</b>${to ? ` для <b>${to}</b>` : ''}.`,
    how: 'Как активировать', steps: ['Установите приложение Anacan и войдите.', 'Введите код в разделе Профиль › Подарочный код или откройте ссылку ниже.', 'Premium включится сразу.'],
    link: 'Открыть подарок', valid: 'Код действует один раз, активировать его можно в течение 12 месяцев.',
    plans: { monthly: '1 месяц', yearly: '1 год' }, footer: 'Заказ',
  },
  tr: {
    subject: 'Anacan Premium hediyeniz hazır 🎁', title: 'Hediyeniz hazır 🎁',
    intro: (plan, to) => `Teşekkürler! ${to ? `<b>${to}</b> için ` : ''}<b>${plan}</b> Anacan Premium hediye kodu aşağıda.`,
    how: 'Nasıl etkinleştirilir', steps: ['Anacan uygulamasını indirip giriş yapın.', 'Profil › Hediye kodu bölümüne kodu yazın ya da aşağıdaki bağlantıyı açın.', 'Premium hemen başlar.'],
    link: 'Hediyeyi aç', valid: 'Kod bir kez kullanılır ve 12 ay içinde etkinleştirilebilir.',
    plans: { monthly: '1 aylık', yearly: '1 yıllık' }, footer: 'Sipariş',
  },
};

export async function sendGiftEmail(input: { to: string; code: string; plan: 'monthly' | 'yearly'; lang: GiftLang; recipient: string | null;
  giver: string | null; orderId: string }): Promise<boolean> {
  const key = Deno.env.get('CUSTOMERIO_APP_API_KEY');
  const from = Deno.env.get('GIFT_EMAIL_FROM') || Deno.env.get('BOOKS_EMAIL_FROM') || Deno.env.get('EMAIL_VERIFICATION_FROM');
  if (!key || !from) return false;
  const host = Deno.env.get('CUSTOMERIO_REGION') === 'us' ? 'https://api.customer.io' : 'https://api-eu.customer.io';
  const t = EMAIL_COPY[input.lang];
  const plan = t.plans[input.plan];
  const link = REDEEM_LINK + encodeURIComponent(input.code);
  const to = input.recipient ? escapeHtml(input.recipient) : null;
  const html = `<!doctype html><html lang="${input.lang}"><body style="margin:0;background:#FFF7F3;font-family:Arial,sans-serif">
<table role="presentation" width="100%" style="background:#FFF7F3;padding:24px 12px"><tr><td align="center">
<table role="presentation" width="100%" style="max-width:520px;background:#fff;border-radius:20px;padding:28px">
<tr><td style="font:800 22px Arial,sans-serif;color:#333;padding-bottom:8px">${t.title}</td></tr>
<tr><td style="font:15px/1.55 Arial,sans-serif;color:#555;padding-bottom:18px">${t.intro(plan, to)}</td></tr>
<tr><td align="center" style="background:#FF5A5F;border-radius:16px;padding:22px 12px">
<div style="font:600 12px Arial,sans-serif;color:#ffe3e4;letter-spacing:2px;text-transform:uppercase">Anacan Premium · ${escapeHtml(plan)}</div>
<div style="font:800 28px 'Courier New',monospace;color:#fff;letter-spacing:3px;padding-top:8px">${escapeHtml(input.code)}</div></td></tr>
<tr><td style="font:700 15px Arial,sans-serif;color:#333;padding-top:20px">${t.how}</td></tr>
<tr><td style="font:14px/1.6 Arial,sans-serif;color:#555">${t.steps.map((step, i) => `${i + 1}. ${step}`).join('<br>')}</td></tr>
<tr><td align="center" style="padding:18px 0 6px"><a href="${escapeHtml(link)}" style="display:inline-block;background:#333;color:#fff;text-decoration:none;font:700 14px Arial,sans-serif;padding:12px 22px;border-radius:999px">${t.link}</a></td></tr>
<tr><td style="font:13px/1.6 Arial,sans-serif;color:#777;padding-top:10px">${t.valid}</td></tr>
<tr><td style="font:12px Arial,sans-serif;color:#aaa;border-top:1px solid #f1e6e2;padding-top:16px">${t.footer} ${escapeHtml(input.orderId.slice(0, 8))} · Anacan · anacan.az</td></tr>
</table></td></tr></table></body></html>`;
  const text = `${t.title.replace(/ 🎁$/, '')}\n\nAnacan Premium · ${plan}\n${input.code}\n\n${t.steps.map((step, i) => `${i + 1}. ${step}`).join('\n')}\n${link}\n\n${t.valid}`;
  try {
    const response = await fetch(`${host}/v1/send/email`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ to: input.to, from, subject: t.subject, body: html, plaintext_body: text,
        identifiers: { email: input.to }, send_to_unsubscribed: true, tracked: false }),
      signal: AbortSignal.timeout(15_000),
    });
    if (!response.ok) console.error('[premium-gift] e-mail failed:', response.status);
    return response.ok;
  } catch (e) {
    console.error('[premium-gift] e-mail failed:', e instanceof Error ? e.message.slice(0, 80) : 'unknown');
    return false;
  }
}
