// Widget coverage of the v4 pregnancy week page (HamileHefte artboard): real week / day / size data, week
// selection, content tabs from pregnancy_daily_content, tests checklist and the medical disclaimer.
import 'package:anacan/core/i18n/i18n.dart' show ensureDateLocales;
import 'package:anacan/features/home/bump/pregnancy_week_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/i18n_fakes.dart';
import 'home_fixtures.dart';
import 'home_test_support.dart';

void main() {
  setUpAll(ensureDateLocales);
  setUp(installTestI18n);

  Future<HomeTestEnv> pumpWeek(WidgetTester tester, {PregnancyWeekTab tab = PregnancyWeekTab.baby}) async {
    final env = HomeTestEnv(now: fixtureNow, lastPeriod: fixtureLmp);
    addTearDown(env.dispose);
    seedBumpFixtures(env.repo);
    env.repo.pregnancyContent[171] = {
      ...env.repo.pregnancyContent[171]!,
      'mother_symptoms': ['Bel ağrısı', 'Yorğunluq'],
      'mother_warnings': 'Güclü ağrı olarsa həkimə müraciət edin.',
      'tests_to_do': ['Qlükoza testi (OGTT)'],
      'doctor_visit_tip': 'Testin vaxtını razılaşdırın.',
    };
    env.repo.pregnancyContent[176] = {
      'id': 'c176',
      'pregnancy_day': 176,
      'baby_size_fruit': 'gül kələm',
      'baby_size_cm': 34,
      'baby_weight_gram': 900,
      'baby_development': 'Körpənin ağciyərləri inkişaf edir.',
    };
    phoneSurface(tester, height: 1600);
    await tester.pumpWidget(env.wrap(PregnancyWeekScreen(initialTab: tab), scroll: false));
    await settle(tester);
    return env;
  }

  testWidgets('shows the current week with the real day, size and progress', (tester) async {
    await pumpWeek(tester);
    expect(find.text('2-Cİ TRİMESTER'), findsOneWidget);
    expect(find.text('Həftə 24'), findsOneWidget);
    expect(find.text('Qarğıdalı boyda'), findsOneWidget);
    expect(find.text('171.'), findsOneWidget);
    expect(find.text('30 sm'), findsOneWidget);
    expect(find.text('830 qr'), findsOneWidget);
    expect(find.text('61%'), findsOneWidget);
    expect(find.text('109 gün qaldı'), findsOneWidget);
    expect(find.byKey(const ValueKey('week-panel-baby')), findsOneWidget);
    expect(find.text('Qlükoza testi (OGTT)'), findsOneWidget);
    expect(find.text('Testin vaxtını razılaşdırın.'), findsOneWidget);
  });

  testWidgets('symptoms tab lists the symptoms and the warning', (tester) async {
    await pumpWeek(tester, tab: PregnancyWeekTab.symptoms);
    expect(find.byKey(const ValueKey('week-panel-symptoms')), findsOneWidget);
    expect(find.text('Bel ağrısı'), findsOneWidget);
    expect(find.text('Güclü ağrı olarsa həkimə müraciət edin.'), findsOneWidget);
  });

  testWidgets('picking another week loads its first day', (tester) async {
    await pumpWeek(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('week-25')));
    await tester.tap(find.byKey(const ValueKey('week-25')));
    await settle(tester);
    expect(find.text('Həftə 25'), findsOneWidget);
    expect(find.text('176.'), findsOneWidget);
    expect(find.text('Gül kələm boyda'), findsOneWidget);
    expect(find.text('Körpənin ağciyərləri inkişaf edir.'), findsOneWidget);
    expect(find.text('104 gün qaldı'), findsOneWidget);
    // Let the previous day's query cache entry expire (gcTime 7 days).
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(days: 8));
  });

  testWidgets('disclaimer expands with the emergency number', (tester) async {
    await pumpWeek(tester);
    expect(find.textContaining('112'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('pregnancy-week-disclaimer-toggle')));
    await tester.tap(find.byKey(const ValueKey('pregnancy-week-disclaimer-toggle')));
    await tester.pump();
    expect(find.text('Bağla'), findsOneWidget);
    expect(find.textContaining('müraciət'), findsWidgets);
  });

  testWidgets('checklist ticks are kept per week and counted', (tester) async {
    final env = await pumpWeek(tester);
    expect(find.text('0/2'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('week-check-doctor')));
    await tester.tap(find.byKey(const ValueKey('week-check-doctor')));
    await tester.pump();
    expect(find.text('1/2'), findsOneWidget);
    expect(env.store.readJson('anacan_bump_checks_v1:u1:week:24'), ['doctor']);
    // LocalStore write debounce.
    await tester.pump(const Duration(milliseconds: 300));
  });
}
