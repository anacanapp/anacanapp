// v4 "Yeni Dizayn" goldens of the mommy home (design artboard `Main`, 390x844): the body on the v4 page gradient
// below a 47px status bar, as the shell shows it (the shell's bottom nav is not part of this widget).
import 'package:anacan/core/i18n/date_utils.dart' show ensureDateLocales;
import 'package:anacan/design/design.dart';
import 'package:anacan/domain/js_compat.dart';
import 'package:anacan/features/baby/hooks/use_children.dart';
import 'package:anacan/features/home_mommy/mommy_dashboard.dart';
import 'package:anacan/features/home_mommy/widgets/mommy_aptek_rail.dart';
import 'package:flutter/widgets.dart' hide FocusManager;
import 'package:flutter_test/flutter_test.dart';

import '../../design/harness.dart';
import 'support/mommy_fixture.dart';
import 'support/mommy_v4_fonts.dart';
import 'support/mommy_harness.dart';

/// Fixture catalogue rows for the Aptek rail (test data, not app content).
final fixtureAptekOffer = MommyAptekOffer(
  subtitle: 'Əlavə qidaya keçid üçün',
  items: const [
    MommyAptekItem(id: 'p1', name: 'Fixture məhsul A, 120 ml', price: '9,80 ₼', cash: '+0,09 ₼ bonus'),
    MommyAptekItem(id: 'p2', name: 'Fixture məhsul B', price: '5,40 ₼', cash: '+0,05 ₼ bonus'),
    MommyAptekItem(id: 'p3', name: 'Fixture məhsul C', price: '14,90 ₼'),
  ],
  qtyOf: (_) => 0,
  setQty: (_, _) async {},
);

void main() {
  setUpAll(() async {
    await ensureDateLocales();
    await loadMommyV4Fonts();
  });
  tearDown(DomainClock.reset);

  Future<void> golden(WidgetTester tester, String name, {String? section, double offset = 0, String? tab, Brightness brightness = Brightness.light}) async {
    resetChildrenSeedGuard();
    final h = MommyHarness(babyBirthDate: '2026-05-20');
    seedMommyFixture(h);
    h.aptekOffer = fixtureAptekOffer;
    if (tab != null) seedParentingPremium(h);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    await tester.pumpWidget(mommyApp(
      overrides: h.overrides,
      scroll: false,
      brightness: brightness,
      child: Stack(children: [
        const Positioned.fill(child: V4PageBackground()),
        Positioned.fill(
          child: SingleChildScrollView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 47, 20, 130),
            child: const MommyDashboard(),
          ),
        ),
      ]),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (tab != null) {
      await tester.ensureVisible(find.byKey(ValueKey('reading-tab-$tab')));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey('reading-tab-$tab')));
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (section != null) {
      final ctx = tester.element(find.byKey(ValueKey(section)));
      await tester.runAsync(() => Scrollable.ensureVisible(ctx));
      await tester.pump();
      if (offset != 0) {
        controller.jumpTo(controller.offset + offset);
        await tester.pump();
      }
    }
    await settleSvgs(tester);
    await expectLater(find.byType(WidgetsApp), matchesGoldenFile('goldens/v4_$name.png'));
    await h.finish(tester);
  }

  testWidgets('v4 mommy home top', (tester) => golden(tester, 'main_top'));
  testWidgets('v4 mommy home trackers + milestones', (tester) => golden(tester, 'main_trackers', section: 'care-sleep', offset: -60));
  testWidgets('v4 mommy home, Premium: Tərbiyə tab selected',
      (tester) => golden(tester, 'main_reading_edu', section: 'parenting-tip', offset: -120, tab: 'edu'));
  testWidgets('v4 mommy home, Premium: Tərbiyə tab selected (dark)',
      (tester) => golden(tester, 'main_reading_edu_dark', section: 'parenting-tip', offset: -120, tab: 'edu', brightness: Brightness.dark));
  testWidgets('v4 mommy home aptek + milestones', (tester) => golden(tester, 'main_bottom', section: 'mommy-aptek', offset: -40));
}
