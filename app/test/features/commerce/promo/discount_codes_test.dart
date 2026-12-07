// Influencer discount codes (docs/DISCOUNT_CODES.md): routing between discount and QR gift codes, the saved
// discount per user, and the redeemer/dialog paths.
import 'package:anacan/core/data/data.dart' show DbResult;
import 'package:anacan/features/commerce/promo/discount_codes.dart';
import 'package:anacan/features/commerce/promo/promo.dart';
import 'package:anacan/features/commerce/promo/promo_redeemer.dart';
import 'package:anacan/features/premium/discount.dart';
import 'package:anacan/state/local_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException, PostgrestException;

import '../support.dart';

const _card = {
  'kind': 'discount',
  'code': 'LEYLA',
  'title': 'Leyla ilə -50%',
  'offering_id': 'influencer_50',
  'percent_off': 50,
  'ends_at': '2027-01-31T20:00:00Z',
  'source': 'influencer:leyla',
};

FakeCommerceBackend _discountBackend({Object? apply = _card, Object? applyError, String state = 'active', Object? mine}) => FakeCommerceBackend(
      onRpc: (fn, _) {
        switch (fn) {
          case 'discount_campaign_public_v1':
            return DbResult<Object?>(data: {'state': state, 'code': 'LEYLA'});
          case 'discount_apply_v1':
            return applyError != null ? DbResult<Object?>(error: applyError) : DbResult<Object?>(data: apply);
          case 'discount_my_active_v1':
            return DbResult<Object?>(data: mine);
        }
        return const DbResult<Object?>(data: null);
      },
    );

void main() {
  group('ActiveDiscount', () {
    test('reads a complete card and rejects broken ones', () {
      final d = ActiveDiscount.fromJson(_card)!;
      expect(d.code, 'LEYLA');
      expect(d.offeringId, 'influencer_50');
      expect(d.source, 'influencer:leyla');
      expect(d.percentOff, 50);
      expect(d.endsAt, DateTime.utc(2027, 1, 31, 20));
      expect(ActiveDiscount.fromJson(d.toJson()), d);
      expect(ActiveDiscount.fromJson({..._card, 'code': 'leyla'}), isNull);
      expect(ActiveDiscount.fromJson({..._card, 'offering_id': 'has space'}), isNull);
      expect(ActiveDiscount.fromJson({..._card, 'title': '  '}), isNull);
      expect(ActiveDiscount.fromJson('x'), isNull);
      expect(ActiveDiscount.fromJson({..._card, 'source': 'BAD SOURCE', 'percent_off': 120})!.source, 'influencer:leyla');
      expect(ActiveDiscount.fromJson({..._card, 'percent_off': 120})!.percentOff, isNull);
    });

    test('the purchase source matches the server', () {
      expect(discountSource('EXPO-26'), 'influencer:expo-26');
    });
  });

  group('DiscountNotifier', () {
    ProviderContainer container(LocalStore store, {String user = 'user-1', DateTime? now}) {
      final c = ProviderContainer(overrides: [
        ...baseOverrides(store: store, user: testUser(id: user)),
        activeDiscountProvider.overrideWith(() => DiscountNotifier(clock: () => now ?? DateTime.utc(2026, 12, 7))),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('keeps the discount per user and drops stale or expired ones', () {
      final store = LocalStore.memory();
      final card = ActiveDiscount.fromJson(_card)!;
      container(store).read(activeDiscountProvider.notifier).set(card);
      expect(container(store).read(activeDiscountProvider), card);
      expect(container(store, user: 'user-2').read(activeDiscountProvider), isNull, reason: 'another account');
      expect(container(store, now: DateTime.utc(2027, 1, 20)).read(activeDiscountProvider), isNull, reason: 'older than 30 days');
      expect(container(store, now: DateTime.utc(2027, 2, 1)).read(activeDiscountProvider), isNull, reason: 'campaign ended');
      container(store).read(activeDiscountProvider.notifier).set(null);
      expect(store.readJson(kDiscountStoreKey), isNull);
    });
  });

  group('redeemCode', () {
    test('applies a known discount code', () async {
      final backend = _discountBackend();
      final r = await redeemCode(backend, 'LEYLA');
      expect(r.ok, isTrue);
      expect(r.discount!.offeringId, 'influencer_50');
      expect(backend.rpcCalls.map((c) => c.$1), ['discount_campaign_public_v1', 'discount_apply_v1']);
      expect(backend.invokeCalls, isEmpty);
    });

    test('maps server refusals and tells which are final', () async {
      final full = await redeemCode(_discountBackend(applyError: const PostgrestException(message: 'DISCOUNT_FULL', code: '22023')), 'LEYLA');
      expect(full.error, 'DISCOUNT_FULL');
      expect(full.isFinalError, isTrue);
      final user = await redeemCode(_discountBackend(applyError: const PostgrestException(message: 'DISCOUNT_USER', code: '42501')), 'LEYLA');
      expect(user.error, 'DISCOUNT_USER');
      expect(user.isFinalError, isFalse);
      final broken = await redeemCode(_discountBackend(apply: {'code': 'LEYLA'}), 'LEYLA');
      expect(broken.error, 'grant_failed');
    });

    test('sends QR codes to promo-redeem, also when the discount lookup fails', () async {
      for (final failing in [false, true]) {
        final backend = FakeCommerceBackend(
          onRpc: (_, _) => failing
              ? const DbResult<Object?>(error: PostgrestException(message: 'function not found', code: 'PGRST202'))
              : const DbResult<Object?>(data: {'state': 'not_found'}),
          onInvoke: (_, _) => const DbResult<Object?>(data: {'ok': true, 'duration': 'monthly'}),
        );
        final r = await redeemCode(backend, 'EXPO26');
        expect(r.gift!.ok, isTrue, reason: 'failing=$failing');
        expect(backend.invokeCalls.single.$1, 'promo-redeem');
      }
    });

    test('a gift failure stays a gift failure', () async {
      final backend = FakeCommerceBackend(
        onInvoke: (_, _) => const DbResult<Object?>(error: FunctionException(status: 409, details: {'error': 'PROMO_FULL'}), status: 409),
      );
      final r = await redeemCode(backend, 'EXPO26');
      expect(r.error, 'PROMO_FULL');
      expect(r.isFinalError, isTrue);
    });
  });

  group('fetchMyDiscount', () {
    test('known card, known none, unknown on error', () async {
      expect((await fetchMyDiscount(_discountBackend(mine: _card))).card?.code, 'LEYLA');
      final none = await fetchMyDiscount(_discountBackend());
      expect(none.known, isTrue);
      expect(none.card, isNull);
      final err = await fetchMyDiscount(FakeCommerceBackend(onRpc: (_, _) => const DbResult<Object?>(error: PostgrestException(message: 'x'))));
      expect(err.known, isFalse);
    });
  });

  group('PromoRedeemer with discount codes', () {
    screenTest('applies a saved discount code, stores it and drops the code', (tester) async {
      final backend = _discountBackend(mine: _card);
      final store = LocalStore.memory();
      savePendingPromo(store, 'LEYLA');
      await pumpApp(tester, const PromoRedeemer(), overrides: commerceOverrides(backend, store: store));
      await tester.pumpAndSettle();
      expect(readPendingPromo(store), isNull);
      expect(backend.invokeCalls, isEmpty);
      expect(find.text('Leyla ilə -50%: endirim aktivdir. Yeni qiyməti Premium səhifəsində görəcəksiniz.'), findsOneWidget);
      final saved = store.readJson(kDiscountStoreKey) as Map;
      expect(saved['user'], 'user-1');
      expect((saved['card'] as Map)['offering_id'], 'influencer_50');
    });

    screenTest('a final refusal drops the code and explains it', (tester) async {
      final backend = _discountBackend(applyError: const PostgrestException(message: 'DISCOUNT_EXPIRED', code: '22023'));
      final store = LocalStore.memory();
      savePendingPromo(store, 'LEYLA');
      await pumpApp(tester, const PromoRedeemer(), overrides: commerceOverrides(backend, store: store));
      await tester.pumpAndSettle();
      expect(readPendingPromo(store), isNull);
      expect(find.text('Kampaniya artıq bitib.'), findsOneWidget);
    });

    screenTest('the profile dialog applies a typed discount code', (tester) async {
      final backend = _discountBackend();
      final store = LocalStore.memory();
      await pumpApp(
        tester,
        Builder(builder: (context) => GestureDetector(onTap: () => showPromoCodeDialog(context), child: const Text('open'))),
        overrides: commerceOverrides(backend, store: store),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('promo-code-input')), 'leyla');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('promo-apply')));
      await tester.pumpAndSettle();
      expect(backend.rpcCalls.map((c) => c.$1), containsAllInOrder(['discount_campaign_public_v1', 'discount_apply_v1']));
      expect(backend.invokeCalls, isEmpty);
      expect((store.readJson(kDiscountStoreKey) as Map)['user'], 'user-1');
    });
  });
}
