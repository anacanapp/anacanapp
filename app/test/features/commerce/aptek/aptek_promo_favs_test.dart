// Ported from: src/components/aptek/AptekScreen.tsx (useCoupon, CartView, CheckoutView: the promo code) and
// src/lib/aptek-pricing.ts (couponProblem); favourites follow the prototype (`S.fav`, `.pc-fav`, `shopFavs()`),
// React has no Aptek favourites. Copy renders as its ui-copy key here (no dictionaries); tr() copy as its az default.
import 'package:anacan/core/data/data.dart' show DbResult;
import 'package:anacan/features/commerce/aptek/aptek_data.dart';
import 'package:anacan/features/commerce/aptek/aptek_screen.dart';
import 'package:anacan/state/local_store.dart';
import 'package:anacan/state/persisted_store.dart' show localStoreProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../support.dart';

Map<String, dynamic> _product(String id, {String name = 'Butulka', num price = 12, String kind = 'bottles'}) => {
  'id': id, 'sku': id, 'name': name, 'description': null, 'category': 'bottles', 'price': price, 'original_price': null, //
  'image_url': 'https://img/$id.png', 'images': null, 'brand': 'Philips', 'kind': kind, 'min_age_months': 0, 'tags': <String>[],
  'sales_count': 10, 'stock': 5, 'cashback_own': false,
};

Map<String, dynamic> _coupon({
  String code = 'ANACAN10',
  String type = 'percentage',
  num value = 10,
  List<String> applicableTo = const ['aptek'],
  bool active = true,
  String? expiresAt,
  num? maxUses,
  num? usedCount,
  num? minOrder,
}) => {
  'code': code, 'discount_type': type, 'discount_value': value, 'applicable_to': applicableTo, 'is_active': active, //
  'starts_at': null, 'expires_at': expiresAt, 'max_uses': maxUses, 'used_count': usedCount, 'min_order_amount': minOrder,
};

FakeCommerceBackend _backend({Object? orderError}) {
  final b = FakeCommerceBackend(
    onRpc: (fn, params) {
      if (fn == 'get_aptek_config') {
        return const DbResult<Object?>(
          data: {
            'enabled': true,
            'countries': ['AZ'],
            'placements': <String, Object?>{},
            'bundles': <Object?>[],
          },
        );
      }
      if (fn == 'place_aptek_order') {
        return orderError != null
            ? DbResult<Object?>(error: orderError)
            : const DbResult<Object?>(data: {'order_id': 'o1', 'order_number': 'AP-1001', 'total': 18});
      }
      return const DbResult<Object?>(data: null);
    },
  );
  b.products = [_product('a1', name: 'Anti-colic bottle', price: 20), _product('a2', name: 'Silicone cup', price: 8, kind: 'cups')];
  b.cartRows = [
    {'id': 'c1', 'product_id': 'a1', 'quantity': 1},
  ];
  return b;
}

Future<void> _enterCoupon(WidgetTester tester, String code) async {
  final field = find.byKey(const ValueKey('aptek-coupon'));
  await tester.ensureVisible(field);
  await tester.enterText(field, code);
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('aptek-coupon-apply')));
  await tester.pumpAndSettle();
}

Future<void> _fillAddress(WidgetTester tester) async {
  await tester.enterText(find.byKey(const ValueKey('aptek-address')), 'Bakı, Nizami küç. 10');
  await tester.enterText(find.byKey(const ValueKey('aptek-phone')), '+994 50 123 45 67');
  await tester.pump();
}

void main() {
  group('AptekPromoController (useCoupon)', () {
    test('applies a valid code and previews its discount', () async {
      final backend = FakeCommerceBackend()..coupon = _coupon();
      final promo = AptekPromoController(initialCode: 'anacan10');
      final applied = await promo.apply(backend, 20);
      expect(applied?.code, 'ANACAN10');
      expect(promo.error, isNull);
      expect(promo.activeFor(20)?.code, 'ANACAN10');
    });

    test('ports couponProblem texts: invalid, expired, used up, below the minimum', () async {
      final backend = FakeCommerceBackend();
      final promo = AptekPromoController(initialCode: 'NOPE');
      expect(await promo.apply(backend, 20), isNull);
      expect(promo.error, 'coupon_invalid');

      backend.coupon = _coupon(applicableTo: ['cakes']);
      await promo.apply(backend, 20);
      expect(promo.error, 'coupon_invalid');

      backend.coupon = _coupon(expiresAt: '2000-01-01T00:00:00Z');
      await promo.apply(backend, 20);
      expect(promo.error, 'coupon_expired');

      backend.coupon = _coupon(maxUses: 5, usedCount: 5);
      await promo.apply(backend, 20);
      expect(promo.error, 'coupon_used_up');

      backend.coupon = _coupon(minOrder: 30);
      await promo.apply(backend, 20);
      expect(promo.error, 'coupon_min_order');
      expect(promo.coupon, isNull);
    });

    test('a malformed code is invalid without a lookup', () async {
      final backend = FakeCommerceBackend()..coupon = _coupon();
      final promo = AptekPromoController(initialCode: 'A');
      expect(await promo.apply(backend, 20), isNull);
      expect(promo.error, 'coupon_invalid');
    });

    test('stops discounting when the cart drops below the minimum, and editing clears it', () async {
      final backend = FakeCommerceBackend()..coupon = _coupon(minOrder: 15);
      final promo = AptekPromoController(initialCode: 'ANACAN10');
      await promo.apply(backend, 20);
      expect(promo.activeFor(20), isNotNull);
      expect(promo.activeFor(10), isNull);
      expect(promo.problemFor(10), 'coupon_min_order');
      promo.edit('ANACAN1');
      expect(promo.coupon, isNull);
      expect(promo.problemFor(20), isNull);
    });

    test('reject and reset', () async {
      final backend = FakeCommerceBackend()..coupon = _coupon();
      final promo = AptekPromoController(initialCode: 'ANACAN10');
      await promo.apply(backend, 20);
      promo.reject();
      expect(promo.coupon, isNull);
      expect(promo.error, 'coupon_invalid');
      promo.reset();
      expect(promo.code, '');
      expect(promo.error, isNull);
    });
  });

  group('aptekFavoritesProvider', () {
    test('toggles ids and keeps them in the local store', () {
      final store = LocalStore.memory();
      final container = ProviderContainer(overrides: [localStoreProvider.overrideWithValue(store)]);
      addTearDown(container.dispose);
      final favs = container.read(aptekFavoritesProvider.notifier);
      expect(favs.toggle('a1'), true);
      expect(favs.toggle('a2'), true);
      expect(container.read(aptekFavoritesProvider), ['a1', 'a2']);
      expect(store.readJson(aptekFavoritesKey), ['a1', 'a2']);
      expect(favs.toggle('a1'), false);
      expect(store.readJson(aptekFavoritesKey), ['a2']);

      final again = ProviderContainer(overrides: [localStoreProvider.overrideWithValue(store)]);
      addTearDown(again.dispose);
      expect(again.read(aptekFavoritesProvider), ['a2']);
    });

    test('ignores a corrupt stored value', () {
      final store = LocalStore.memory({aptekFavoritesKey: '{"x":1}'});
      final container = ProviderContainer(overrides: [localStoreProvider.overrideWithValue(store)]);
      addTearDown(container.dispose);
      expect(container.read(aptekFavoritesProvider), isEmpty);
    });
  });

  group('AptekScreen promo code', () {
    screenTest('applied in the cart, previewed in the totals, saved and sent with the order', (tester) async {
      final backend = _backend()..coupon = _coupon();
      final store = LocalStore.memory();
      await pumpApp(
        tester,
        AptekScreen(onBack: () {}, initialScreen: 'aptek/cart'),
        overrides: commerceOverrides(backend, store: store),
        scroll: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('apply'), findsOneWidget);
      await _enterCoupon(tester, 'anacan10');
      expect(find.text('Tətbiq olundu'), findsOneWidget);
      expect(find.text('coupon_discount'), findsOneWidget);
      expect(find.textContaining('−2\u00a0₼'), findsWidgets);
      expect((store.readJson(aptekCheckoutKey) as Map)['coupon'], 'ANACAN10');

      await tester.tap(find.byKey(const ValueKey('aptek-checkout')));
      await tester.pumpAndSettle();
      // The checkout shows the same applied code.
      await tester.ensureVisible(find.byKey(const ValueKey('aptek-coupon-ok')));
      expect(find.text('Tətbiq olundu'), findsOneWidget);
      await _fillAddress(tester);
      await tester.tap(find.byKey(const ValueKey('aptek-place-order')));
      await tester.pumpAndSettle();
      final call = backend.rpcCalls.firstWhere((c) => c.$1 == 'place_aptek_order');
      expect(call.$2!['p_coupon'], 'ANACAN10');
      expect(find.text('success_text'), findsOneWidget);
      // The used code is not kept for the next order.
      expect((store.readJson(aptekCheckoutKey) as Map).containsKey('coupon'), false);
    });

    screenTest('entered at checkout, with clear errors', (tester) async {
      final backend = _backend()..coupon = _coupon(expiresAt: '2000-01-01T00:00:00Z');
      await pumpApp(tester, AptekScreen(onBack: () {}, initialScreen: 'aptek/cart'), overrides: commerceOverrides(backend), scroll: false);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('aptek-checkout')));
      await tester.pumpAndSettle();
      await _enterCoupon(tester, 'OLD');
      expect(find.text('coupon_expired'), findsOneWidget);
      expect(find.text('coupon_discount'), findsOneWidget); // section title only, no discount line
      expect(find.textContaining('−'), findsNothing);

      backend.coupon = _coupon(minOrder: 50);
      await _enterCoupon(tester, 'BIG50');
      expect(find.text('coupon_min_order'), findsOneWidget);

      backend.coupon = _coupon(code: 'MINUS5', type: 'fixed', value: 5);
      await _enterCoupon(tester, 'MINUS5');
      expect(find.text('coupon_expired'), findsNothing);
      expect(find.text('Tətbiq olundu'), findsOneWidget);
      expect(find.textContaining('−5\u00a0₼'), findsWidgets);

      await _fillAddress(tester);
      await tester.tap(find.byKey(const ValueKey('aptek-place-order')));
      await tester.pumpAndSettle();
      final call = backend.rpcCalls.firstWhere((c) => c.$1 == 'place_aptek_order');
      expect(call.$2!['p_coupon'], 'MINUS5');
    });

    screenTest('a code refused by the server shows the error at the field', (tester) async {
      final backend = _backend(orderError: const PostgrestException(message: 'APTEK_BAD_COUPON'))..coupon = _coupon();
      await pumpApp(tester, AptekScreen(onBack: () {}, initialScreen: 'aptek/cart'), overrides: commerceOverrides(backend), scroll: false);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('aptek-checkout')));
      await tester.pumpAndSettle();
      await _enterCoupon(tester, 'ANACAN10');
      await _fillAddress(tester);
      await tester.tap(find.byKey(const ValueKey('aptek-place-order')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('aptek-coupon-error')), findsOneWidget);
      expect(find.text('Tətbiq olundu'), findsNothing);
    });

    screenTest('the saved code is filled in again but not applied until tapped', (tester) async {
      final backend = _backend()..coupon = _coupon();
      final store = LocalStore.memory({aptekCheckoutKey: '{"coupon":"ANACAN10"}'});
      await pumpApp(
        tester,
        AptekScreen(onBack: () {}, initialScreen: 'aptek/cart'),
        overrides: commerceOverrides(backend, store: store),
        scroll: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('ANACAN10'), findsOneWidget);
      expect(find.text('coupon_discount'), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('aptek-coupon-apply')));
      await tester.tap(find.byKey(const ValueKey('aptek-coupon-apply')));
      await tester.pumpAndSettle();
      expect(find.text('coupon_discount'), findsOneWidget);
    });
  });

  group('AptekScreen favourites', () {
    screenTest('heart on the product page, favourites view from the header, empty state', (tester) async {
      final backend = _backend()..cartRows = [];
      final store = LocalStore.memory();
      await pumpApp(
        tester,
        AptekScreen(onBack: () {}, initialScreen: 'aptek/p:a1'),
        overrides: commerceOverrides(backend, store: store),
        scroll: false,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('aptek-product-fav')));
      await tester.pumpAndSettle();
      expect(store.readJson(aptekFavoritesKey), ['a1']);
      expect(find.bySemanticsLabel('Seçilmişlərdən çıxar'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('aptek-favs-button')));
      await tester.pumpAndSettle();
      expect(find.text('Seçilmişlər'), findsOneWidget);
      expect(find.text('Anti-colic bottle'), findsOneWidget);
      expect(find.text('Silicone cup'), findsNothing);

      // Un-heart from the card: the empty state shows.
      await tester.tap(find.byKey(const ValueKey('ap-fav-a1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('aptek-favs-empty')), findsOneWidget);
      expect(find.text('Seçilmiş məhsul yoxdur'), findsOneWidget);
      expect(store.readJson(aptekFavoritesKey), isEmpty);
    });

    screenTest('hearts on store cards are filled from the saved favourites', (tester) async {
      final backend = _backend();
      final store = LocalStore.memory({aptekFavoritesKey: '["a2","gone"]'});
      await pumpApp(tester, AptekScreen(onBack: () {}), overrides: commerceOverrides(backend, store: store), scroll: false);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('aptek-favs-button')));
      await tester.pumpAndSettle();
      expect(find.text('Silicone cup'), findsOneWidget);
      expect(find.text('Anti-colic bottle'), findsNothing);
      expect(find.text('products_n'), findsOneWidget);
    });
  });
}
