// v4 "Yeni Dizayn" goldens of the bump home (HamileMain artboard) and the pregnancy week page (HamileHefte
// artboard) at 390×844, dpr 1. The status bar is simulated by a 47 px top inset (the shell provides it in the app);
// the shell's floating bottom nav is not part of these widgets. Compared by eye with design-src/shots/*.png.
import 'dart:io';

import 'package:anacan/core/auth/auth.dart' show authUserProvider;
import 'package:anacan/core/i18n/i18n.dart' show ensureDateLocales;
import 'package:anacan/design/design.dart';
import 'package:anacan/domain/aptek/aptek_pricing.dart' show defaultAptekConfig;
import 'package:anacan/features/baby_chat/register.dart' show babyChatCardSlot;
import 'package:anacan/features/baby_chat/use_baby_chat.dart' show babyChatClockProvider;
import 'package:anacan/features/commerce/aptek/aptek_data.dart';
import 'package:anacan/features/commerce/aptek/aptek_entry.dart' show AptekHomeCard;
import 'package:anacan/features/commerce/commerce_backend.dart';
import 'package:anacan/features/commerce/common/commerce_ui.dart' show commerceImageProvider;
import 'package:anacan/features/home/bump/fetus_hero_image.dart';
import 'package:anacan/features/home/bump/pregnancy_week_screen.dart';
import 'package:anacan/features/home/dashboard.dart';
import 'package:anacan/features/home/home_slots.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import '../baby_chat/support.dart' show FixedBabyChatClock;
import '../commerce/support.dart' show FakeCommerceBackend;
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

/// What the real app wires around the bump body: the baby chat slot, the Aptek store (test catalogue: newborn
/// products for the pregnancy offer) and grey image boxes.
List<Override> bumpV4Overrides(DateTime now) {
  final backend = FakeCommerceBackend()
    ..products = [
      {'id': 'p1', 'name': 'Anti-kolik butulka, 150 ml', 'category': 'feeding', 'price': 12.9, 'original_price': 15.9, 'min_age_months': 0, 'sales_count': 40},
      {'id': 'p2', 'name': 'Silikon əmzik, 0-6 ay', 'category': 'feeding', 'price': 6.5, 'min_age_months': 0, 'sales_count': 30},
      {'id': 'p3', 'name': 'Körpə yaş salfetləri', 'category': 'care', 'price': 3.2, 'min_age_months': 0, 'sales_count': 20},
    ];
  return [
    homeSlotsProvider.overrideWithValue(
      HomeSlots(babyChatCard: babyChatCardSlot, aptekHomeCard: (context, stage) => AptekHomeCard(stage: stage)),
    ),
    authUserProvider.overrideWithValue(User(id: 'u1', appMetadata: const {}, userMetadata: const {}, aud: 'authenticated', createdAt: '2026-01-01T00:00:00Z')),
    babyChatClockProvider.overrideWith(() => FixedBabyChatClock(now)),
    commerceBackendProvider.overrideWithValue(backend),
    commerceBackendUrlProvider.overrideWithValue('https://api.test'),
    commerceImageProvider.overrideWithValue((context, src, fit) => const SizedBox.shrink()),
    aptekAvailableProvider.overrideWith(
      (ref) => AptekAvailability(available: true, config: defaultAptekConfig.copyWith(enabled: true, placements: {'home': true})),
    ),
  ];
}

void seedV4Content(FakeHomeRepository r) {
  seedBumpFixtures(r);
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
    final env = HomeTestEnv(now: fixtureNow, lastPeriod: fixtureLmp, storiesSetting: 'on', extra: bumpV4Overrides(fixtureNow));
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
