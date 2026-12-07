// Influencer discount codes on the paywall (docs/DISCOUNT_CODES.md): the code's offering replaces the regular
// prices, the regular price is struck through, and the purchase carries the code's source. Without the offering in
// the store response the paywall stays on the regular prices.
import 'package:anacan/features/premium/discount.dart';
import 'package:anacan/features/premium/paywall_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../onboarding/support.dart';

const _discount = ActiveDiscount(code: 'LEYLA', title: 'Leyla ilə -50%', offeringId: 'influencer_50', source: 'influencer:leyla', percentOff: 50);

class _Fixed extends DiscountNotifier {
  @override
  ActiveDiscount? build() => _discount;
}

Map<String, Object?> _discountYear() => {
      'identifier': r'$rc_annual',
      'packageType': 'ANNUAL',
      'product': {
        'identifier': 'com.atlasoon.anacan.premium.yearly.influencer50',
        'price': 14.99,
        'priceString': r'$14.99',
        'currencyCode': 'USD',
        'subscriptionPeriod': 'P1Y',
      },
    };

Map<String, Object?> _discountMonth() => {
      'identifier': r'$rc_monthly',
      'packageType': 'MONTHLY',
      'product': {'identifier': 'com.atlasoon.anacan.premium.monthly.influencer50', 'price': 1.99, 'priceString': r'$1.99', 'currencyCode': 'USD', 'subscriptionPeriod': 'P1M'},
    };

Future<void> _pumpFor(WidgetTester tester, [int ms = 600]) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  Future<(OnboardingTestEnv, List<String>)> mount(WidgetTester tester, {required bool withOffering}) async {
    final env = OnboardingTestEnv(language: 'en', native: true, extra: [activeDiscountProvider.overrideWith(_Fixed.new)]);
    env.sdk.onGetOfferings = () => {
          'all': {
            'pricing_2026': {'availablePackages': [annualPackage(), monthlyPackage()]},
            if (withOffering) 'influencer_50': {'availablePackages': [_discountYear(), _discountMonth()]},
          },
          'current': null,
        };
    addTearDown(env.dispose);
    final done = <String>[];
    await tester.pumpWidget(env.wrap(SingleChildScrollView(child: PaywallCore(onPurchased: done.add))));
    await _pumpFor(tester);
    return (env, done);
  }

  testWidgets('shows the code, strikes the regular price and buys the discounted product with the code source', (tester) async {
    final (env, done) = await mount(tester, withOffering: true);
    expect(find.byKey(const ValueKey('paywall-discount')), findsOneWidget);
    expect(find.text('Leyla ilə -50%'), findsOneWidget);
    expect(find.text(r'$14.99/il'), findsOneWidget);
    expect(find.text(r'$19.99'), findsOneWidget, reason: 'today\'s regular yearly price struck through, not the renewal price');
    expect(find.text('25% QƏNAƏT'), findsOneWidget);
    expect(find.text(r'$3.99'), findsOneWidget, reason: 'regular monthly price struck through');
    final cta = find.text('Get Premium').last;
    await tester.ensureVisible(cta);
    await tester.pump();
    await tester.tap(cta, warnIfMissed: false);
    await _pumpFor(tester);
    expect(done, ['yearly']);
    final bought = env.sdk.callsOf('purchasePackage').single.args.single as Map;
    expect((bought['product'] as Map)['identifier'], 'com.atlasoon.anacan.premium.yearly.influencer50');
    expect(env.analytics.events.where((e) => e.$1 == 'paywall_clicked').single.$2.first, 'influencer:leyla');
  });

  testWidgets('keeps the regular prices when the store did not return the code offering', (tester) async {
    final (env, _) = await mount(tester, withOffering: false);
    expect(find.byKey(const ValueKey('paywall-discount')), findsNothing);
    expect(find.text(r'$14.99'), findsNothing);
    final cta = find.text('Get Premium').last;
    await tester.ensureVisible(cta);
    await tester.pump();
    await tester.tap(cta, warnIfMissed: false);
    await _pumpFor(tester);
    final bought = env.sdk.callsOf('purchasePackage').single.args.single as Map;
    expect((bought['product'] as Map)['identifier'], 'com.atlasoon.anacan.premium.yearly');
    expect(env.analytics.events.where((e) => e.$1 == 'paywall_clicked').single.$2.first, isNot(startsWith('influencer:')));
  });
}
