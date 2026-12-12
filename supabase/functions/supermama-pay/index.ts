// supermama-pay — buying a Supermama video course.
//
// Courses are paid only by Epoint card checkout, on the web and in the native apps (no App Store / Google Play).
//   GET                                   → { epoint: boolean } whether card payment can start (merchant live)
//   POST { action: 'epoint_start', course_id, promo?, language?, platform?: 'web' | 'ios' | 'android' }
//        The order is priced by supermama_svc_order_create_v1 from the course and the promo code (never from the client).
//        A 100 % promo is granted at once ({ free: true }); otherwise an Epoint checkout URL is returned. Access is granted
//        only by the signed Epoint Result callback (epoint-payment → _shared/supermama-result.ts), which re-checks the
//        amount with get-status and the order owner.
//   POST { action: 'order_status', order_id } → status of the caller's own order (payment return page).
// Every path also respects the feature flags (courses + purchase) inside the database.
import { requireUser } from '../_shared/auth.ts';
import { epointAmount, epointConfig, epointLanguage, epointRequest, isCheckoutUrl } from '../_shared/epoint.ts';
import { readJson, reply, serviceClient, smErrorCode, userCors, UUID } from '../_shared/supermama.ts';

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
    // Reporting only: the server prices the order the same way on every platform.
    const platform = body.platform === 'ios' || body.platform === 'android' ? body.platform : 'web';
    const { data, error } = await admin.rpc('supermama_svc_order_create_v1', { p_user: userId, p_course: courseId, p_promo: promo, p_platform: platform });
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

  return reply(400, { error: 'unsupported_action' });
});
