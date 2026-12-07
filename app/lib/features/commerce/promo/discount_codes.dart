// Influencer discount codes (docs/DISCOUNT_CODES.md) share the code input of the QR gift campaigns: the signup field,
// Profile › "Hədiyyə kodu" and the `/h/<CODE>` link. [redeemCode] asks `discount_campaign_public_v1` first; a known
// discount code is applied with `discount_apply_v1` (the paywall then shows the code's offering), anything else goes
// to promo-redeem as before. The two kinds never share a code (server trigger discount_code_clash).
import '../../premium/discount.dart' show ActiveDiscount;
import '../../settings/copy/feature_copy.dart' show FeatureText;
import '../commerce_backend.dart';
import 'promo.dart';

/// 'DISCOUNT_NOT_FOUND' | 'DISCOUNT_INACTIVE' | 'DISCOUNT_NOT_STARTED' | 'DISCOUNT_EXPIRED' | 'DISCOUNT_FULL'
/// | 'DISCOUNT_NOT_NEW_USER' | 'DISCOUNT_USER'
const List<String> discountErrorCodes = [
  'DISCOUNT_NOT_FOUND', 'DISCOUNT_INACTIVE', 'DISCOUNT_NOT_STARTED', 'DISCOUNT_EXPIRED', 'DISCOUNT_FULL', //
  'DISCOUNT_NOT_NEW_USER', 'DISCOUNT_USER',
];

/// Refusals that will not change by trying again later: the saved code is dropped.
const Set<String> discountFinalErrors = {'DISCOUNT_NOT_FOUND', 'DISCOUNT_INACTIVE', 'DISCOUNT_EXPIRED', 'DISCOUNT_FULL', 'DISCOUNT_NOT_NEW_USER'};

/// The outcome of a typed or linked code: a QR gift ([gift]) or a discount ([discount]).
class CodeResult {
  const CodeResult.gift(PromoResult this.gift) : discount = null, discountError = null;
  const CodeResult.discount(ActiveDiscount this.discount) : gift = null, discountError = null;
  const CodeResult.discountFailed(String this.discountError) : gift = null, discount = null;

  final PromoResult? gift;
  final ActiveDiscount? discount;
  final String? discountError;

  bool get ok => discount != null || (gift?.ok ?? false);

  /// The error code of a failed result ('PROMO_…', 'DISCOUNT_…', 'grant_failed', …), else null.
  String? get error => ok ? null : discountError ?? gift?.code;

  bool get isFinalError => error != null && (promoFinalErrors.contains(error) || discountFinalErrors.contains(error));
}

String discountErrorCode(Object? value) {
  final text = value is String ? value : value is Map ? '${value['message'] ?? value['error'] ?? ''}' : value == null ? '' : errorText(value);
  for (final code in discountErrorCodes) {
    if (text.contains(code)) return code;
  }
  return 'grant_failed';
}

/// `discount_campaign_public_v1` state ('not_found' for QR and unknown codes). Throws on a network/server error.
Future<String> discountCodeState(CommerceBackend backend, String code) async {
  final res = await backend.rpc('discount_campaign_public_v1', {'p_code': code});
  if (res.error != null) throw res.error!;
  final v = res.data;
  return v is Map && v['state'] is String ? v['state'] as String : 'not_found';
}

Future<CodeResult> applyDiscountCode(CommerceBackend backend, String code) async {
  try {
    final res = await backend.rpc('discount_apply_v1', {'p_code': code});
    final card = res.error == null ? ActiveDiscount.fromJson(res.data) : null;
    if (card != null) return CodeResult.discount(card);
    return CodeResult.discountFailed(discountErrorCode(res.error ?? res.data));
  } catch (e) {
    return CodeResult.discountFailed(discountErrorCode(e));
  }
}

/// The signed-in user's discount from the server: the card, null when there is none, or [DiscountSync.unknown] on
/// a network/server error (the saved discount is then kept).
Future<DiscountSync> fetchMyDiscount(CommerceBackend backend) async {
  try {
    final res = await backend.rpc('discount_my_active_v1');
    if (res.error != null) return const DiscountSync.unknown();
    return DiscountSync.known(ActiveDiscount.fromJson(res.data));
  } catch (_) {
    return const DiscountSync.unknown();
  }
}

class DiscountSync {
  const DiscountSync.known(this.card) : known = true;
  const DiscountSync.unknown() : known = false, card = null;
  final bool known;
  final ActiveDiscount? card;
}

/// One entry point for every code the person types or opens.
Future<CodeResult> redeemCode(CommerceBackend backend, String code) async {
  String state;
  try {
    state = await discountCodeState(backend, code);
  } catch (_) {
    // A server without the discount RPCs (older backend) or a failed lookup: QR gifts keep working as before.
    state = 'not_found';
  }
  if (state != 'not_found') return applyDiscountCode(backend, code);
  return CodeResult.gift(await redeemPromo(backend, code));
}

/// The message for a failed code, in the promo copy pack.
String codeErrorText(FeatureText text, String code) {
  switch (code) {
    case 'DISCOUNT_NOT_FOUND':
    case 'DISCOUNT_NOT_STARTED':
      return text('err_not_found');
    case 'DISCOUNT_INACTIVE':
    case 'DISCOUNT_EXPIRED':
    case 'DISCOUNT_FULL':
      return text('err_expired');
    case 'DISCOUNT_NOT_NEW_USER':
      return text('err_new');
    case 'DISCOUNT_USER':
      return text('err_failed');
    default:
      return promoErrorText(text, code);
  }
}
