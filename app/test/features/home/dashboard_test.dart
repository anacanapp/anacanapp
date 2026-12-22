// Ported from: (widget coverage of src/components/Dashboard.tsx — block order and visibility per stage and data
// state; no React test exists for the frame. src/components/DashboardHomeBlocks.test.tsx covers ParentingHomeCard /
// BooksHomeCarousel, which belong to the mommy and books features and are not ported here.)
import 'dart:async';

import 'package:anacan/core/i18n/i18n.dart' show ensureDateLocales;
import 'package:anacan/features/home/dashboard.dart';
import 'package:anacan/features/home/home_slots.dart';
import 'package:anacan/features/home/home_stage_registry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/i18n_fakes.dart';
import 'home_fixtures.dart';
import 'home_test_support.dart';

double _y(WidgetTester tester, Key key) => tester.getTopLeft(find.byKey(key)).dy;

void main() {
  setUpAll(ensureDateLocales);
  setUp(installTestI18n);

  Future<HomeTestEnv> pumpHome(
    WidgetTester tester, {
    String stage = 'bump',
    Map<String, dynamic>? profile,
    Object? stories,
    HomeSlots? slots,
    void Function(FakeHomeRepository r)? seed,
    bool settleAll = true,
  }) async {
    final env = HomeTestEnv(
      now: fixtureNow,
      stage: stage,
      lastPeriod: fixtureLmp,
      profile: profile,
      storiesSetting: stories,
      extra: [if (slots != null) homeSlotsProvider.overrideWithValue(slots)],
    );
    addTearDown(env.dispose);
    registerBumpHomeBody();
    seedBumpFixtures(env.repo);
    seed?.call(env.repo);
    phoneSurface(tester, height: 3200);
    await tester.pumpWidget(env.wrap(Dashboard(now: () => fixtureNow)));
    if (settleAll) await settle(tester);
    return env;
  }

  group('bump home', () {
    testWidgets('orders the blocks like the v4 HamileMain artboard', (tester) async {
      await pumpHome(tester);
      final keys = <Key>[
        const ValueKey('bump-header'),
        const ValueKey('bump-hero'),
        const ValueKey('bump-read-baby'),
        const ValueKey('quick-vitamin'),
        const ValueKey('day-plan'),
        const ValueKey('trimester-tips'),
        const ValueKey('dev-0-on'),
        const ValueKey('medical-disclaimer'),
      ];
      final ys = [for (final k in keys) _y(tester, k)];
      for (var i = 1; i < ys.length; i++) {
        expect(ys[i], greaterThan(ys[i - 1]), reason: '${keys[i]} after ${keys[i - 1]}');
      }
      expect(find.byKey(const ValueKey('dashboard-topbar')), findsNothing);
      expect(find.text('Həftə 24 · Gün 2\n2-ci trimester'), findsOneWidget);
      expect(find.text('171. gün · 109 gün qaldı'), findsOneWidget);
      expect(find.text('Hazırda qarğıdalı boydayam'), findsOneWidget);
      expect(find.text('Boyu təxminən 30 sm, çəkisi 830 qr.'), findsOneWidget);
      expect(find.text('Bədəndəki dəyişikliklər'), findsOneWidget);
      expect(find.text('Günün tövsiyəsi'), findsOneWidget);
      expect(find.text('Həftə 24 Tövsiyəsi'), findsOneWidget);
      expect(find.text('61%'), findsOneWidget);
      // Organ milestones: eyes (8), ears (16), fingers (10), kicks (18) reached; hair (22) reached at week 24.
      expect(find.byKey(const ValueKey('dev-4-on')), findsOneWidget);
      // Not on the artboard: appointments calendar and the blog rail.
      expect(find.byKey(const ValueKey('upcoming-add')), findsNothing);
      // Pregnancy milestones list: behind pregnancy_milestones_enabled (default off).
      expect(find.byKey(const ValueKey('bump-upcoming')), findsNothing);
      // Week 24: no kick item yet; vitamins / kicks not wired in tests -> water, walk, mood.
      expect(find.byKey(const ValueKey('day-plan-kick')), findsNothing);
      expect(find.text('3 addım qalıb'), findsOneWidget);
      expect(find.byKey(const ValueKey('blog-rail')), findsNothing);
      expect(find.text('Bu gün 0/4 yerinə yetirildi'), findsOneWidget);
    });

    testWidgets('trimester tips tick per day (device-local)', (tester) async {
      final env = await pumpHome(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('tip-t2')));
      await tester.tap(find.byKey(const ValueKey('tip-t2')));
      await tester.pump();
      expect(find.text('Bu gün 1/4 yerinə yetirildi'), findsOneWidget);
      expect(env.store.keys.where((k) => k.startsWith('anacan_bump_checks_v1:u1:tips:')), hasLength(1));
      await tester.tap(find.byKey(const ValueKey('tip-t2')));
      await tester.pump();
      expect(find.text('Bu gün 0/4 yerinə yetirildi'), findsOneWidget);
      // LocalStore write debounce.
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('hides data blocks while empty and on errors (no skeleton except the blog card)', (tester) async {
      await pumpHome(
        tester,
        seed: (r) {
          r.trimesterTipRows = [];
          r.pregnancyContent = {};
          r.weeklyTipRows = [];
          r.blogRows = [];
        },
      );
      expect(find.byKey(const ValueKey('trimester-tips')), findsNothing);
      expect(find.text('Bədəndəki dəyişikliklər'), findsNothing);
      expect(find.byKey(const ValueKey('bump-read-more')), findsNothing);
      expect(find.byKey(const ValueKey('blog-rail')), findsNothing);
      // The hero falls back to FRUIT_SIZES.
      expect(find.byKey(const ValueKey('bump-hero-headline')), findsOneWidget);
      expect(find.byKey(const ValueKey('medical-disclaimer')), findsOneWidget);
    });

    testWidgets('data blocks appear once loaded (no blog rail on the bump home)', (tester) async {
      final gate = Completer<void>();
      final env = await pumpHome(tester, seed: (r) => r.readGate = gate, settleAll: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('trimester-tips')), findsNothing);
      env.repo.readGate = null;
      gate.complete();
      await settle(tester);
      expect(find.byKey(const ValueKey('trimester-tips')), findsOneWidget);
      expect(find.byKey(const ValueKey('blog-rail')), findsNothing);
    });

    testWidgets('error from the backend leaves the hero and static blocks', (tester) async {
      await pumpHome(tester, seed: (r) => r.readError = StateError('offline'));
      expect(find.byKey(const ValueKey('bump-hero')), findsOneWidget);
      expect(find.byKey(const ValueKey('trimester-tips')), findsNothing);
      expect(find.byKey(const ValueKey('quick-vitamin')), findsOneWidget);
    });

    testWidgets('water tap shows the new count before the server answers', (tester) async {
      final env = await pumpHome(tester);
      expect(find.text('0 / 10'), findsOneWidget);
      env.repo.gate = Completer<void>();
      await tester.ensureVisible(find.byKey(const ValueKey('bump-water-add')));
      await tester.tap(find.byKey(const ValueKey('bump-water-add')));
      await tester.pump();
      await tester.pump();
      expect(find.text('1 / 10'), findsOneWidget);
      expect(env.outbox.readOutbox('u1'), hasLength(1));
      env.repo.gate!.complete();
      env.repo.gate = null;
      await settle(tester);
      expect(find.text('1 / 10'), findsOneWidget);
      expect(env.repo.dailyRows[fixtureToday]?['water_intake'], 1);
      expect(env.outbox.readOutbox('u1'), isEmpty);
      expect(find.text('Su əlavə edildi! 💧'), findsOneWidget);
    });

    testWidgets('quick tiles open the tools from the dashboard', (tester) async {
      final env = await pumpHome(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('quick-vitamin')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('quick-vitamin')));
      await tester.tap(find.byKey(const ValueKey('quick-exercise')));
      await tester.tap(find.byKey(const ValueKey('quick-mood')));
      await tester.tap(find.byKey(const ValueKey('bump-stats')));
      // The old top bar's messages button now lives in the mode switcher menu.
      await tester.ensureVisible(find.byKey(const ValueKey('bump-mode')));
      await tester.tap(find.byKey(const ValueKey('bump-mode')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bump-mode-menu')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bump-mode-chat')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bump-mode-menu')), findsNothing);
      expect(env.nav.map((n) => '$n'), ['tool:vitamin-tracker', 'tool:safety', 'tool:mood-diary', 'screen:calendar', 'chat:null']);
    });

    testWidgets('"Bu həftə" tabs switch the reading card; links open the week page', (tester) async {
      await pumpHome(tester);
      expect(find.byKey(const ValueKey('bump-read-baby')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('bump-read-tab-body')));
      await tester.tap(find.byKey(const ValueKey('bump-read-tab-body')));
      await tester.pump();
      expect(find.byKey(const ValueKey('bump-read-body')), findsOneWidget);
      expect(find.text('Bel ağrısı və ayaqlarda yüngül şişkinlik ola bilər.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bump-read-more')));
      await settle(tester);
      expect(find.byKey(const ValueKey('pregnancy-week-screen')), findsOneWidget);
      expect(find.byKey(const ValueKey('week-panel-body')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pregnancy-week-back')));
      await settle(tester);
      expect(find.byKey(const ValueKey('pregnancy-week-screen')), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('bump-week-guide')));
      await tester.tap(find.byKey(const ValueKey('bump-week-guide')));
      await settle(tester);
      expect(find.byKey(const ValueKey('week-panel-baby')), findsOneWidget);
    });

    testWidgets('red flag banner for a high reading today opens the BP tool', (tester) async {
      final env = await pumpHome(
        tester,
        seed: (r) => r.bpRows = [
          {'systolic': 150, 'diastolic': 95, 'measured_at': fixtureNow.subtract(const Duration(hours: 1)).toUtc().toIso8601String()},
        ],
      );
      expect(find.byKey(const ValueKey('red-flag-banner')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('red-flag-banner')));
      expect(env.nav.single.toString(), 'tool:blood-pressure');
    });

    testWidgets('stories row only when the setting allows it', (tester) async {
      await pumpHome(tester, stories: 'on');
      expect(find.byKey(const ValueKey('dashboard-stories')), findsOneWidget);
      // v4: "Kəşf et" stories sit below the bump body.
      expect(_y(tester, const ValueKey('dashboard-stories')), greaterThan(_y(tester, const ValueKey('quick-vitamin'))));
    });

    testWidgets('recap card, partner card and slots render in their places', (tester) async {
      final env = await pumpHome(
        tester,
        profile: {'linked_partner_id': 'p1'},
        seed: (r) => r.recapResult = {'available': true, 'year': 2026},
        slots: HomeSlots(
          partnerCareCard: (c, stage) => const SizedBox(key: ValueKey('slot-partner'), height: 10),
          bannerSlot: (c, p) => SizedBox(key: ValueKey('slot-$p'), height: 10),
          dailySummaryAutoSync: (c) => const SizedBox(key: ValueKey('slot-sync')),
        ),
      );
      expect(find.byKey(const ValueKey('recap-home-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('slot-sync')), findsOneWidget);
      expect(_y(tester, const ValueKey('slot-home_top')), lessThan(_y(tester, const ValueKey('bump-hero'))));
      expect(_y(tester, const ValueKey('slot-partner')), greaterThan(_y(tester, const ValueKey('quick-vitamin'))));
      expect(_y(tester, const ValueKey('slot-home_bottom')), greaterThan(_y(tester, const ValueKey('slot-partner'))));
      await tester.tap(find.byKey(const ValueKey('recap-home-card')));
      expect(env.nav.single.toString(), 'screen:recap');
    });
  });

  group('other stages', () {
    testWidgets('flow / mommy bodies come from the stage registry (nothing until registered)', (tester) async {
      await pumpHome(tester, stage: 'flow');
      expect(find.byKey(const ValueKey('bump-hero')), findsNothing);
      // v4: the flow body draws its own headline, so the frame has no greeting top bar.
      expect(find.byKey(const ValueKey('dashboard-topbar')), findsNothing);
      expect(find.byKey(const ValueKey('medical-disclaimer')), findsOneWidget);
    });

    testWidgets('a registered mommy body sits between the top blocks and the blog', (tester) async {
      registerHomeStageBody('mommy', (context) => const SizedBox(key: ValueKey('mommy-body'), height: 50));
      await pumpHome(
        tester,
        stage: 'mommy',
        slots: HomeSlots(childSelectorCompact: (c) => const SizedBox(key: ValueKey('child-selector'), width: 40, height: 40)),
      );
      // v4: MommyDashboard draws its own header (child pill inside the body), so the frame has no top bar.
      expect(find.byKey(const ValueKey('child-selector')), findsNothing);
      expect(find.byKey(const ValueKey('dashboard-chat')), findsNothing);
      expect(_y(tester, const ValueKey('mommy-body')), lessThan(_y(tester, const ValueKey('medical-disclaimer'))));
    });

    testWidgets('pregnancy-loss recovery shows only the recovery home', (tester) async {
      await pumpHome(
        tester,
        stage: 'flow',
        stories: 'on',
        profile: {'loss_recovery_active': true},
        slots: HomeSlots(recoveryHome: (c) => const SizedBox(key: ValueKey('recovery'), height: 20)),
      );
      expect(find.byKey(const ValueKey('recovery')), findsOneWidget);
      expect(find.text('Leyla 🤍'), findsOneWidget);
      expect(find.byKey(const ValueKey('dashboard-stories')), findsNothing);
      expect(find.byKey(const ValueKey('blog-rail')), findsNothing);
      expect(find.byKey(const ValueKey('medical-disclaimer')), findsNothing);
    });
  });
}
