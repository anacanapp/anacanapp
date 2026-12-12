// Ported from: src/lib/supermama/purchase.ts (purchaseChannel, startWebCheckout), src/lib/supermama/pricing.ts
//              (formatAzn, promoFromUrl), src/components/supermama/SupermamaPaymentReturn.tsx (order status polling)
//
// Buying a course: Supermama video courses are paid only by Epoint card checkout, in the native app too (there is no
// App Store / Google Play product for them). supermama-pay `epoint_start` prices the order on the server from the
// course and the promo code and answers with the Epoint checkout URL (or `free` for a 100 % promo); the app opens it in
// the system browser. Access is granted only by the signed Epoint callback on the server; the app asks
// `order_status` when it comes back to the foreground or when the person taps "check payment", and reloads the course
// once the server says `paid`. The client never decides access.
import 'dart:async';

import '../../../core/i18n/count_format.dart' show formatIntlNumber;
import '../../../shell/links/js_url.dart' show JsUrl;
import 'api.dart';

/// 'epoint' | 'none'.
typedef SmPurchaseChannel = String;

/// `purchaseChannel`: Epoint card checkout when the server says the merchant is live (GET supermama-pay
/// `{epoint: true}`), otherwise none ("not available on this device yet").
SmPurchaseChannel purchaseChannel({required bool epointReady}) => epointReady ? 'epoint' : 'none';

/// The answer of [startEpointCheckout] (`WebOutcome`): `redirect` (open [url]), `free` (granted at once) or `error`.
class SmCheckout {
  const SmCheckout.redirect(String this.url, this.orderId)
      : kind = 'redirect',
        code = null;
  const SmCheckout.free([this.orderId])
      : kind = 'free',
        url = null,
        code = null;
  const SmCheckout.error(String this.code)
      : kind = 'error',
        url = null,
        orderId = null;

  final String kind;
  final String? url, orderId, code;
}

/// `startWebCheckout(api, courseId, promo, language)`: only an https checkout URL is ever opened.
Future<SmCheckout> startEpointCheckout(SupermamaApi api, String courseId, String? promo, String language) async {
  try {
    final result = await api.epointStart(courseId, promo, language);
    if (result.free) return SmCheckout.free(result.orderId);
    final url = result.checkoutUrl;
    if (url != null && url.startsWith('https://') && result.orderId.isNotEmpty) return SmCheckout.redirect(url, result.orderId);
    return const SmCheckout.error('checkout_unavailable');
  } catch (error) {
    return SmCheckout.error(error is SmError ? error.code : 'SM_UNAVAILABLE');
  }
}

/// Copy key for a refused checkout (CoursePage `buy`): already owned, a promo refusal (`SM_PROMO_*` →
/// `promo_err_PROMO_*`) when that text exists, otherwise "the purchase did not go through".
String smCheckoutErrorKey(String code, bool Function(String key) hasText) {
  if (code == 'SM_ALREADY_OWNED') return 'already_owned';
  final promoKey = 'promo_err_${code.replaceFirst(RegExp('^SM_'), '')}';
  return hasText(promoKey) ? promoKey : 'purchase_failed';
}

/// 'paid' | 'pending' | 'failed'.
typedef SmPayOutcome = String;

/// Order states that will never turn into `paid` (supermama_orders.status).
const Set<String> kSmOrderFinalUnpaid = {'failed', 'refunded', 'cancelled'};

/// Default spacing of the [pollOrderStatus] attempts (ms before each one).
const List<int> kSmPayPollWaits = [0, 1500, 4000, 8000];

/// The return page's polling: the Epoint callback can reach the server a moment after the browser page closes, so the
/// server is asked a few times. A failed lookup (network, not found yet) keeps waiting, like the React return page.
Future<SmPayOutcome> pollOrderStatus(
  SupermamaApi api,
  String orderId, {
  List<int> waits = kSmPayPollWaits,
  Future<void> Function(Duration)? sleep,
}) async {
  final wait = sleep ?? (d) => Future<void>.delayed(d);
  for (final ms in waits) {
    if (ms > 0) await wait(Duration(milliseconds: ms));
    try {
      final status = (await api.orderStatus(orderId)).status;
      if (status == 'paid') return 'paid';
      if (kSmOrderFinalUnpaid.contains(status)) return 'failed';
    } catch (_) {
      // keep waiting
    }
  }
  return 'pending';
}

final RegExp _promoCode = RegExp(r'^[A-Z0-9][A-Z0-9-]{2,31}$');

/// `promoFromUrl(search)`: the promo code of a QR link `/tool/supermama?promo=CODE` (https app link or
/// `anacan://tool/supermama?promo=CODE`); null when absent, malformed or another page.
String? supermamaPromoFromUrl(String url) {
  final parsed = JsUrl.parse(url, base: 'https://app.anacan.az');
  if (parsed == null) return null;
  final path = parsed.protocol == 'anacan:' ? '/${parsed.hostname}${parsed.pathname}' : parsed.pathname;
  if (!RegExp(r'^/tool/supermama/?$').hasMatch(path)) return null;
  final code = parsed.searchParams.get('promo')?.trim().toUpperCase() ?? '';
  return _promoCode.hasMatch(code) ? code : null;
}

/// `formatAzn(value, language)`: two decimals in the app language's number format, then ` ₼`.
String formatAzn(num value, String language) => '${formatIntlNumber(language, value, maximumFractionDigits: 2, minimumFractionDigits: 2)} ₼';
