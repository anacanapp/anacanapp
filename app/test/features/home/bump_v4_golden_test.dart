// v4 "Yeni Dizayn" goldens of the bump home (HamileMain artboard) and the pregnancy week page (HamileHefte
// artboard) at 390×844, dpr 1. The status bar is simulated by a 47 px top inset (the shell provides it in the app);
// the shell's floating bottom nav is not part of these widgets. Compared by eye with design-src/shots/*.png.
import 'dart:io';

import 'package:anacan/core/i18n/i18n.dart' show ensureDateLocales;
import 'package:anacan/design/design.dart';
import 'package:anacan/features/home/bump/fetus_hero_image.dart';
import 'package:anacan/features/home/bump/pregnancy_week_screen.dart';
import 'package:anacan/features/home/dashboard.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'home_fixtures.dart';
import 'home_test_support.dart';

bool _uiFontLoaded = false;

/// The bundled test fonts plus the v4 UI family (Plus Jakarta Sans UI), which test/design/harness.dart does not load.
Future<void> loadBumpV4Fonts() async {
  await loadAnacanFonts();
  if (_uiFontLoaded) return;
  _uiFontLoaded = true;
  final loader = FontLoader(AFonts.ui);
  final files = Directory('assets/fonts/plus_jakarta_sans').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    loader.addFont(Future<ByteData>.value(ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer)));
  }
  await loader.load();
}

void seedV4Content(FakeHomeRepository r) {
  seedBumpFixtures(r);
  // The shared blog rail below the bump body is not part of the artboard.
  r.blogRows = [];
  r.pregnancyContent[171] = {
    ...r.pregnancyContent[171]!,
    'baby_development':
        'Körpənin eşitmə qabiliyyəti inkişaf edir. O, sizin səsinizi və ürək döyüntülərinizi eşidir, ağciyərləri isə nəfəs almağa hazırlaşır.',
    'body_changes': 'Bel ağrısı və ayaqlarda yüngül şişkinlik ola bilər. Gün ərzində ayaqlarınızı qaldırıb dincəlin.',
    'mother_tips': 'Rahat ayaqqabı geyinin və uzun müddət ayaq üstə qalmayın.',
    'mother_symptoms': ['Bel ağrısı', 'Ayaq şişkinliyi', 'Yorğunluq'],
    'nutrition_tip': 'Dəmirlə zəngin qidalara üstünlük verin.',
    'recommended_foods': ['Mərcimək', 'Ispanaq', 'Qoz'],
    'tests_to_do': ['Qlükoza testi (OGTT)', 'Ümumi qan analizi'],
    'doctor_visit_tip': 'Həkiminizlə qlükoza testinin vaxtını razılaşdırın.',
  };
}

void main() {
  setUpAll(() async {
    await loadBumpV4Fonts();
    await ensureDateLocales();
  });
  setUp(() async {
    await installRealI18n();
    resetIllustrationCacheForTests();
  });

  Future<HomeTestEnv> pump(WidgetTester tester, Widget child, {bool scroll = true}) async {
    final env = HomeTestEnv(now: fixtureNow, lastPeriod: fixtureLmp);
    addTearDown(env.dispose);
    registerBumpHomeBody();
    seedV4Content(env.repo);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      env.wrap(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true, padding: const EdgeInsets.only(top: 47)),
            child: scroll
                ? Stack(children: [
                    const Positioned.fill(child: V4PageBackground()),
                    SingleChildScrollView(
                      key: const ValueKey('test-scroll'),
                      // Shell: status bar inset on top, floating nav (pb 130) at the bottom.
                      padding: const EdgeInsets.only(top: 47, bottom: 130),
                      child: child,
                    ),
                  ])
                : child,
          ),
        ),
        scroll: false,
      ),
    );
    await goldenSettle(tester);
    return env;
  }

  testWidgets('v4 HamileMain (bump home, week 24)', (tester) async {
    await pump(tester, Dashboard(now: () => fixtureNow));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v4_hamile_main.png'));
  });

  testWidgets('v4 HamileMain lower half', (tester) async {
    await pump(tester, Dashboard(now: () => fixtureNow));
    final pos = tester.state<ScrollableState>(find.descendant(of: find.byKey(const ValueKey('test-scroll')), matching: find.byType(Scrollable)).first).position;
    pos.jumpTo(760.0.clamp(0, pos.maxScrollExtent));
    await tester.pump();
    await settleSvgs(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v4_hamile_main_2.png'));
  });

  testWidgets('v4 HamileHefte (pregnancy week page, week 24)', (tester) async {
    await pump(tester, const PregnancyWeekScreen(), scroll: false);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v4_hamile_hefte.png'));
  });
}
