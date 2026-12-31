import 'package:anacan/native/purchases/in_app_purchase.dart';
import 'package:flutter_test/flutter_test.dart';

// The native adapter finds the typed StoreKit / Play package behind a package map by identity (Expando).
// A cast view (`Map.cast`) is a new object every time, so the purchase path must hand back the SDK's own map.
void main() {
  test('RcPackage.raw is the SDK map itself, not a cast view', () {
    final sdkMap = <String, Object?>{'identifier': r'$rc_monthly', 'packageType': 'MONTHLY', 'product': <String, Object?>{'identifier': 'm'}};
    final pkg = mapRcPackage(sdkMap);
    expect(identical(pkg.raw, sdkMap), isTrue);
    // The paywall passes `pkg.js` on; wrapping it again keeps the identity.
    final again = RcPackage(pkg.js);
    expect(identical(again.raw, sdkMap), isTrue);
  });
}
