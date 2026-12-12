// Ported from: src/lib/supermama/store.ts, src/lib/supermama/purchase.ts (native branch), src/lib/supermama/pricing.ts
//              (formatAzn)
//
// Buying a course in the native app: App Store / Google Play non-consumable products through RevenueCat, then the
// server confirms the transaction with RevenueCat and grants access (supermama-pay `store_confirm`). The client never
// decides access: it only reloads the course after the server said so.
//
// Epoint card checkout (the web build's channel) is not offered here: digital content in the native app is sold
// through the stores only, exactly like the React native build (`purchaseChannel` never returns 'epoint' on native).
// Promo codes therefore do not apply in the app (server: promo codes are for web payments only).
import '../../../core/i18n/count_format.dart' show formatIntlNumber;
import '../../../native/purchases/purchase_errors.dart' show classifyPurchaseError;
import 'api.dart';

/// `SUPERMAMA_STORE_ENTITLEMENT`. Until the products exist in both stores and in RevenueCat this stays a placeholder
/// and the app hides purchase.
const String kSupermamaStoreEntitlement = '{{NEEDED: RevenueCat entitlement id for Supermama courses}}';

/// `SUPERMAMA_STORE_PRODUCTS`: course id → store product ids. Fill in after the store setup in docs/SUPERMAMA.md
/// (the same ids as the React build and the `SUPERMAMA_STORE_PRODUCTS` function env).
const Map<String, ({String ios, String android})> kSupermamaStoreProducts = {
  // '<course uuid>': (ios: '{{NEEDED: App Store product id}}', android: '{{NEEDED: Google Play product id}}'),
};

final RegExp _configuredId = RegExp(r'^[A-Za-z0-9._:-]{3,160}$');

/// `isConfiguredId`.
bool isConfiguredId(String? value) => value != null && _configuredId.hasMatch(value);

/// `storeProductFor(courseId, platform, products, entitlement)`.
String? storeProductFor(
  String courseId,
  String platform, {
  Map<String, ({String ios, String android})> products = kSupermamaStoreProducts,
  String entitlement = kSupermamaStoreEntitlement,
}) {
  if (platform != 'ios' && platform != 'android') return null;
  if (!isConfiguredId(entitlement)) return null;
  final entry = products[courseId];
  final id = entry == null ? null : (platform == 'ios' ? entry.ios : entry.android);
  return isConfiguredId(id) ? id : null;
}

/// 'store' | 'none'.
typedef SmPurchaseChannel = String;

/// `purchaseChannel(courseId, platform, nativeStore, epointReady)` for the native app: store products configured on
/// iOS / Android, otherwise none (the web Epoint channel does not exist here).
SmPurchaseChannel purchaseChannel(
  String courseId,
  String platform,
  bool nativeStore, {
  Map<String, ({String ios, String android})> products = kSupermamaStoreProducts,
  String entitlement = kSupermamaStoreEntitlement,
}) =>
    nativeStore && storeProductFor(courseId, platform, products: products, entitlement: entitlement) != null ? 'store' : 'none';

/// 'granted' | 'cancelled' | 'pending' | 'failed'.
typedef SmStoreOutcome = String;

/// The store purchase of one non-subscription product (RevenueCat). Throws what the SDK throws.
typedef SmStoreBuy = Future<void> Function(String productId);

/// `buyWithStore(api, courseId)`.
Future<SmStoreOutcome> buyWithStore({
  required SupermamaApi api,
  required String courseId,
  required String platform,
  required bool nativeStore,
  required SmStoreBuy buy,
  Map<String, ({String ios, String android})> products = kSupermamaStoreProducts,
  String entitlement = kSupermamaStoreEntitlement,
  List<int> waits = const [0, 1500, 4000, 8000],
  Future<void> Function(Duration)? sleep,
}) async {
  if ((platform != 'ios' && platform != 'android') || !nativeStore) return 'failed';
  final productId = storeProductFor(courseId, platform, products: products, entitlement: entitlement);
  if (productId == null) return 'failed';
  try {
    await buy(productId);
  } catch (error) {
    final code = classifyPurchaseError(error);
    if (code == 'USER_CANCELLED') return 'cancelled';
    if (code == 'PURCHASE_PENDING') return 'pending';
    if (code != 'ALREADY_OWNED') return 'failed';
  }
  return confirmStorePurchase(api, courseId, platform, waits: waits, sleep: sleep);
}

/// `confirmStorePurchase`: the store receipt can reach RevenueCat a moment after the purchase sheet closes, so the
/// server is asked a few times.
Future<SmStoreOutcome> confirmStorePurchase(
  SupermamaApi api,
  String courseId,
  String platform, {
  List<int> waits = const [0, 1500, 4000, 8000],
  Future<void> Function(Duration)? sleep,
}) async {
  final wait = sleep ?? (d) => Future<void>.delayed(d);
  for (final ms in waits) {
    if (ms > 0) await wait(Duration(milliseconds: ms));
    try {
      if (await api.storeConfirm(courseId, platform)) return 'granted';
    } catch (error) {
      if (error is! SmError || error.code != 'purchase_not_found') return 'failed';
    }
  }
  return 'pending';
}

/// `formatAzn(value, language)`: two decimals in the app language's number format, then ` ₼`.
String formatAzn(num value, String language) => '${formatIntlNumber(language, value, maximumFractionDigits: 2, minimumFractionDigits: 2)} ₼';
