// supermama-pay — buying a Supermama video course.
//
//   GET                                   → { epoint: boolean } whether web card payment can start (merchant live)
//   POST { action: 'epoint_start', course_id, promo?, language? }
//        The order is priced by supermama_svc_order_create_v1 from the course and the promo code (never from the client).
//        A 100 % promo is granted at once ({ free: true }); otherwise an Epoint checkout URL is returned. Access is granted
//        only by the signed Epoint Result callback (epoint-payment → _shared/supermama-result.ts), which re-checks the
//        amount with get-status and the order owner.
//   POST { action: 'store_confirm', course_id, platform: 'ios' | 'android' }
//        After a native store purchase: the purchase is looked up server to server in RevenueCat (non-subscription
//        transactions of the configured product for this course) and granted once per store transaction.
//   POST { action: 'order_status', order_id } → status of the caller's own order (payment return page).
// Every path also respects the feature flags (courses + purchase) inside the database.
import { requireUser } from '../_shared/auth.ts';
import { epointAmount, epointConfig, epointLanguage, epointRequest, isCheckoutUrl } from '../_shared/epoint.ts';
import { fetchRevenueCatSubscriber } from '../_shared/revenuecat-sync.ts';
import { readJson, reply, serviceClient, smErrorCode, storeProducts, userCors, UUID } from '../_shared/supermama.ts';

const APP = 'https://app.anacan.az';
const STATUS: Record<string, number> = {
  SM_FEATURE_OFF: 403, SM_ALREADY_OWNED: 409, SM_COURSE_NOT_FOUND: 404, SM_RATE_LIMIT: 429,
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: userCors });
  const admin = serviceClient();
  if (req.method === 'GET') {
    const config = await epointConfig(admin);
    return reply(200, { epoint: config.merchantLive });
  }
  if (req.method !== 'POST') return reply(405, { error: 'method_not_allowed' });
  const auth = await requireUser(req);
  if (auth.error) return auth.error;
  const userId = auth.user.id;
  const body = await readJson(req, 4096);
  if (!body) return reply(400, { error: 'invalid_payload' });
  const action = body.action;

  if (action === 'order_status') {
    if (typeof body.order_id !== 'string' || !UUID.test(body.order_id)) return reply(400, { error: 'invalid_order' });
    const { data } = await admin.rpc('supermama_svc_order_get_v1', { p_order: body.order_id });
    const order = data && typeof data === 'object' ? data as Record<string, unknown> : null;
    if (!order || order.user_id !== userId) return reply(404, { error: 'not_found' });
    return reply(200, { status: order.status, course_id: order.course_id, amount: order.amount });
  }

  const courseId = typeof body.course_id === 'string' && UUID.test(body.course_id) ? body.course_id : null;
  if (!courseId) return reply(400, { error: 'invalid_course' });

  if (action === 'epoint_start') {
    const config = await epointConfig(admin);
    if (!config.merchantLive) return reply(503, { error: 'payments_unavailable' });
    const promo = typeof body.promo === 'string' && body.promo.trim() ? body.promo.trim().slice(0, 32) : null;
    const language = typeof body.language === 'string' ? body.language : 'az';
    const { data, error } = await admin.rpc('supermama_svc_order_create_v1', { p_user: userId, p_course: courseId, p_promo: promo, p_platform: 'web' });
    if (error) {
      const code = smErrorCode(error.message);
      return reply(STATUS[code] ?? 400, { error: code });
    }
    const order = data as { order_id: string; amount: number; free: boolean };
    if (order.free) return reply(200, { free: true, order_id: order.order_id });
    try {
      const { ok, result } = await epointRequest(config, 'request', {
        amount: epointAmount(Number(order.amount)), currency: 'AZN', language: epointLanguage(language), order_id: order.order_id,
        description: 'Anacan · Supermama video kurs',
        success_redirect_url: `${APP}/payment/success?kind=supermama&order=${order.order_id}`,
        error_redirect_url: `${APP}/payment/error?kind=supermama&order=${order.order_id}`,
      });
      const url = typeof result.redirect_url === 'string' ? result.redirect_url : '';
      if (!ok || result.status !== 'success' || !isCheckoutUrl(url)) throw new Error('epoint_no_url');
      return reply(200, { checkout_url: url, order_id: order.order_id, amount: order.amount });
    } catch {
      await admin.rpc('supermama_svc_order_failed_v1', { p_order: order.order_id, p_status: 'request_failed' });
      return reply(502, { error: 'checkout_unavailable' });
    }
  }

  if (action === 'store_confirm') {
    const platform = body.platform === 'ios' || body.platform === 'android' ? body.platform : null;
    if (!platform) return reply(400, { error: 'invalid_platform' });
    const productId = storeProducts()[courseId]?.[platform];
    if (!productId) return reply(503, { error: 'store_product_not_configured' });
    const rc = await fetchRevenueCatSubscriber(userId);
    if (!rc.data) return reply(503, { error: 'store_unavailable' });
    const allowSandbox = Deno.env.get('SUPERMAMA_ALLOW_SANDBOX') === 'true';
    const purchases = (rc.data.subscriber.non_subscriptions?.[productId] ?? [])
      .filter((p) => !p.refunded_at && typeof p.store_transaction_id === 'string' && (allowSandbox || !p.is_sandbox));
    if (!purchases.length) return reply(404, { error: 'purchase_not_found' });
    for (const purchase of purchases) {
      const { data, error } = await admin.rpc('supermama_svc_store_grant_v1', {
        p_user: userId, p_course: courseId, p_provider: platform === 'ios' ? 'app_store' : 'play_store', p_product: productId,
        p_transaction: purchase.store_transaction_id, p_amount: purchase.price?.amount ?? null, p_currency: purchase.price?.currency ?? null,
      });
      if (error) return reply(503, { error: 'grant_failed' });
      if (data === 'granted' || data === 'duplicate') return reply(200, { ok: true, result: data });
      if (data === 'feature_off') return reply(403, { error: 'SM_FEATURE_OFF' });
      if (data === 'course_not_found') return reply(404, { error: 'SM_COURSE_NOT_FOUND' });
    }
    return reply(409, { error: 'purchase_not_grantable' });
  }
  return reply(400, { error: 'unsupported_action' });
});
