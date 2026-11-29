// Ported from: (design test, Sakit) age → baby illustration mapping of the mommy hero card
import 'dart:io';

import 'package:anacan/core/i18n/date_utils.dart' show ensureDateLocales;
import 'package:anacan/design/sakit/sakit.dart';
import 'package:anacan/domain/js_compat.dart';
import 'package:anacan/features/baby/hooks/use_children.dart';
import 'package:anacan/features/home_mommy/mommy_dashboard.dart';
import 'package:anacan/features/home_mommy/widgets/mommy_hero_baby.dart';
import 'package:flutter/widgets.dart' hide FocusManager;
import 'package:flutter_test/flutter_test.dart';

import 'support/mommy_fixture.dart';
import 'support/mommy_harness.dart';

void main() {
  setUpAll(ensureDateLocales);
  tearDown(DomainClock.reset);

  for (final c in [('2026-05-20', 'baby_D_06_09'), ('2025-03-20', 'baby_D_18_24'), ('2026-10-01', 'baby_D_00_03')]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('hero baby ${c.$2} at 360 dp, text scale $scale: inside the card, clear of the headline', (tester) async {
        resetChildrenSeedGuard();
        final h = MommyHarness(babyBirthDate: c.$1);
        seedMommyFixture(h);
        h.repo.children[0] = childRow('c1', name: 'Aylin', birth: c.$1, due: c.$1, gender: 'girl');
        tester.view.physicalSize = const Size(360, 1600);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // Other home cards may overflow at large text scales; only errors from the hero card count here.
        final errors = <String>[];
        final previous = FlutterError.onError;
        FlutterError.onError = (details) => errors.add(details.toString());
        try {
          await tester.pumpWidget(mommyApp(overrides: h.overrides, child: const MommyDashboard()));
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        } finally {
          FlutterError.onError = previous;
        }
        expect(errors.where((s) => s.contains('mommy-hero')), isEmpty);
        if (scale == 1.0) expect(errors, isEmpty);
        final baby = find.byKey(ValueKey('mommy-hero-baby-${c.$2}'));
        expect(baby, findsOneWidget);
        final img = tester.getRect(baby);
        final hero = tester.getRect(find.byKey(const ValueKey('mommy-hero')));
        final headline = tester.getRect(find.byKey(const ValueKey('mommy-hero-headline')));
        expect(hero.contains(img.topLeft) && hero.contains(img.bottomRight - const Offset(0.01, 0.01)), isTrue, reason: '$img in $hero');
        expect(img.overlaps(headline), isFalse, reason: '$img vs $headline');
        await h.finish(tester);
      });
    }
  }

  test('age group boundaries', () {
    const expected = {
      0: 'baby_D_00_03',
      2: 'baby_D_00_03',
      3: 'baby_D_03_06',
      5: 'baby_D_03_06',
      6: 'baby_D_06_09',
      8: 'baby_D_06_09',
      9: 'baby_D_09_12',
      11: 'baby_D_09_12',
      12: 'baby_D_12_18',
      17: 'baby_D_12_18',
      18: 'baby_D_18_24',
      23: 'baby_D_18_24',
      24: 'baby_D_24_36',
      35: 'baby_D_24_36',
      36: 'baby_D_24_36',
      120: 'baby_D_24_36',
    };
    expected.forEach((months, art) => expect(mommyHeroBabyArt(months), art, reason: '$months months'));
  });

  test('unknown age keeps the orange baby mascot', () {
    expect(mommyHeroBabyArt(null), 'm_orange_baby');
    expect(mommyHeroBabyArt(-1), 'm_orange_baby');
  });

  test('every mapped illustration is a bundled asset', () {
    for (final months in [null, 0, 3, 6, 9, 12, 18, 24]) {
      expect(File(SakitArt.path(mommyHeroBabyArt(months))).existsSync(), isTrue, reason: '$months');
    }
  });
}
