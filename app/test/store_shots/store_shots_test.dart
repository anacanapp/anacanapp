// Store screenshots of the v4 design in every app language (ASO). Not a regression test: it only runs when
// STORE_LANG is set, and writes PNGs (1170×2622, the 390×874 phone at @3x) to test/store_shots/out/<lang>/:
//
//   STORE_LANG=en flutter test test/store_shots/store_shots_test.dart --update-goldens
//
// Names, posts and the AI conversation come from scripts/store-screenshots/real-app/demo/<lang>.json (the same demo
// data as the earlier store set). scripts/store-screenshots/v2/render.mjs frames them (SHOTS_DIR=test/store_shots/out/<lang>).
// Scripts outside Latin / Cyrillic / Arabic need a Noto font from the host (apt: fonts-noto-core fonts-noto-cjk).
import 'dart:convert';
import 'dart:io';

import 'package:anacan/core/auth/auth.dart' show Profile;
import 'package:anacan/core/cache/cache.dart';
import 'package:anacan/core/i18n/date_utils.dart' show ensureDateLocales;
import 'package:anacan/design/design.dart';
import 'package:anacan/design/gallery.dart' show GalleryFrame;
import 'package:anacan/domain/js_compat.dart' show DomainClock;
import 'package:anacan/features/ai_chat/ai_chat_inputs.dart' show aiChatClockProvider;
import 'package:anacan/features/ai_chat/ai_chat_screen.dart';
import 'package:anacan/features/community/community_slots.dart';
import 'package:anacan/features/community/ui/community_post_feed.dart' show communityOnlineProvider;
import 'package:anacan/features/community/ui/community_screen.dart';
import 'package:anacan/features/community_stories/data/stories_backend.dart';
import 'package:anacan/features/community_stories/register.dart' show buildCommunityStoriesBar;
import 'package:anacan/features/home/dashboard.dart';
import 'package:anacan/features/home_flow/flow_dashboard.dart';
import 'package:anacan/features/home_mommy/mommy_dashboard.dart';
import 'package:anacan/features/baby/hooks/use_children.dart' show resetChildrenSeedGuard;
import 'package:anacan/shell/nav/ids.dart';
import 'package:anacan/shell/shell_inputs.dart' show BottomNavStyle;
import 'package:anacan/shell/widgets/bottom_nav_capsule.dart' show BottomNavBar;
import 'package:anacan/state/state.dart' show userStoreProvider;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide FocusManager;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:shared_preferences/shared_preferences.dart';

import '../features/ai_chat/support.dart' show AiChatEnv;
import '../features/community/support/community_fakes.dart' show FakeCommunityBackend, communityOverrides, flushCommunity;
import '../features/community/v4_cemiyyet_golden_test.dart' show V4CommunityFrame;
import '../features/community_stories/support/stories_fakes.dart' show FakeStoryStorage;
import '../features/home/bump_v4_golden_test.dart' show bumpV4Overrides, seedV4Content, loadBumpV4Fonts;
import '../features/home/home_fixtures.dart' show fixtureNow, fixtureLmp;
import '../features/home/home_test_support.dart';
import '../features/home_flow/flow_test_support.dart' show FlowTestEnv;
import '../features/home_mommy/mommy_v4_golden_test.dart' show fixtureAptekOffer;
import '../features/home_mommy/support/mommy_fixture.dart' show seedMommyFixture;
import '../features/home_mommy/support/mommy_harness.dart' show MommyHarness, childRow;

const Size _phone = Size(390, 874);
final String _lang = Platform.environment['STORE_LANG'] ?? '';
late Map<String, dynamic> _demo;

String _clean(Object? s) => '$s'.trim();

String get _mother => '${(_demo['names'] as Map)['mother']}';
String get _baby => '${(_demo['names'] as Map)['baby']}';
String get _cycle => '${(_demo['names'] as Map)['cycle']}';
bool get _rtl => _lang == 'ar';

/// Fallback fonts for the store shots (flutter_test has no system font fallback). v4 text falls back from Plus Jakarta
/// Sans to the Inter and Nunito slots; the shell script empties those slots (STORE_SKIP_FONTS) so they can hold:
/// a script font in the Inter slot for languages Inter does not cover, and colour emoji in the Nunito slot.
const String _noto = '/usr/share/fonts/truetype/noto';
const String _cjk = '/usr/share/fonts/opentype/noto';
final Map<String, List<String>> _scriptFonts = {
  'ja': ['$_cjk/NotoSansCJK-Regular.ttc', '$_cjk/NotoSansCJK-Bold.ttc'],
  'zh': ['$_cjk/NotoSansCJK-Regular.ttc', '$_cjk/NotoSansCJK-Bold.ttc'],
  'ko': ['$_cjk/NotoSansCJK-Regular.ttc', '$_cjk/NotoSansCJK-Bold.ttc'],
  'hi': ['$_noto/NotoSansDevanagari-Regular.ttf', '$_noto/NotoSansDevanagari-Bold.ttf'],
  'ka': ['$_noto/NotoSansGeorgian-Regular.ttf', '$_noto/NotoSansGeorgian-Bold.ttf'],
  'ar': [for (final f in Directory('assets/fonts/noto_sans_arabic').listSync()) if (f.path.endsWith('.ttf')) f.path],
};

Future<void> _family(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future<ByteData>.value(ByteData.view(Uint8List.fromList(File(f).readAsBytesSync()).buffer)));
  }
  await loader.load();
}

Future<void> _loadScriptFont() async {
  final skip = (Platform.environment['STORE_SKIP_FONTS'] ?? '').split(',');
  final script = _scriptFonts[_lang];
  if (script != null && skip.contains('Inter')) await _family('Inter', script);
  if (skip.contains('Nunito')) await _family('Nunito', ['$_noto/NotoColorEmoji.ttf']);
}

void _surface(WidgetTester tester) {
  tester.view.physicalSize = _phone * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3);
  addTearDown(tester.view.reset);
}

Future<void> _shot(WidgetTester tester, Finder root, String name) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await settleSvgs(tester);
  await expectLater(root, matchesGoldenFile('out/$_lang/$name.png'));
}

/// Theme in the store language around [child] (RTL for Arabic).
Widget _app(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      home: DefaultAssetBundle(bundle: DiskAssetBundle(), child: GalleryFrame(rtl: _rtl, child: child)),
    );

void _bottomNavFree() {}

void main() {
  if (_lang.isEmpty) {
    test('store shots (set STORE_LANG to render)', () {}, skip: 'STORE_LANG not set');
    return;
  }

  setUpAll(() async {
    _demo = jsonDecode(File('../scripts/store-screenshots/real-app/demo/$_lang.json').readAsStringSync()) as Map<String, dynamic>;
    await _loadScriptFont();
    await loadBumpV4Fonts();
    await ensureDateLocales();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> realI18n() => installRealI18n(active: _lang, languages: [_lang]);

  testWidgets('flow-top', (tester) async {
    final env = FlowTestEnv(now: DateTime(2026, 12, 2, 10), lastPeriod: DateTime(2026, 11, 26));
    addTearDown(env.dispose);
    env.repo.periodLogs = [
      for (final d in ['2026-11-26', '2026-11-27', '2026-11-28', '2026-11-29', '2026-11-30']) {'id': 'p$d', 'log_date': d, 'flow_intensity': 'medium'},
    ];
    await realI18n();
    final s = env.container.read(userStoreProvider.notifier);
    s.setLanguage(_lang);
    s.setAuth(true, 'u1', null, _cycle);
    _surface(tester);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: env.container,
      child: _app(RepaintBoundary(
        key: const ValueKey('shot'),
        child: V4PageBackground(
          child: Stack(children: [
            const Positioned.fill(
              child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(20, 60, 20, 130), child: FlowDashboard()),
            ),
            Positioned(left: 0, right: 0, bottom: 0, child: BottomNavBar(activeTab: ShellTab.home, onTabChange: (_) {}, style: BottomNavStyle.v4)),
          ]),
        ),
      )),
    ));
    await goldenSettle(tester);
    await _shot(tester, find.byKey(const ValueKey('shot')), 'flow-top');
    await tester.pumpWidget(const SizedBox());
    env.container.read(queryClientProvider).dispose();
  });

  testWidgets('bump-home', (tester) async {
    final env = HomeTestEnv(now: fixtureNow, lastPeriod: fixtureLmp, storiesSetting: 'on', name: _mother, extra: bumpV4Overrides(fixtureNow));
    addTearDown(env.dispose);
    registerBumpHomeBody();
    seedV4Content(env.repo);
    // The live pregnancy_daily_content row of day 171 (week 24), with its per-language columns.
    env.repo.pregnancyContent[171] = (jsonDecode(File('test/store_shots/pregnancy_day_171.json').readAsStringSync()) as Map).cast<String, dynamic>();
    await realI18n();
    env.container.read(userStoreProvider.notifier).setLanguage(_lang);
    _surface(tester);
    await tester.pumpWidget(env.wrap(
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: Stack(children: [
          const Positioned.fill(child: V4PageBackground()),
          SingleChildScrollView(padding: const EdgeInsets.only(top: 47, bottom: 130), child: Dashboard(now: () => fixtureNow)),
          Positioned(left: 0, right: 0, bottom: 0, child: BottomNavBar(activeTab: ShellTab.home, onTabChange: (_) {}, style: BottomNavStyle.v4)),
        ]),
      ),
      scroll: false,
      rtl: _rtl,
    ));
    await goldenSettle(tester);
    await _shot(tester, find.byKey(const ValueKey('shot')), 'bump-home');
  });

  testWidgets('mommy-home', (tester) async {
    resetChildrenSeedGuard();
    final h = MommyHarness(babyBirthDate: '2026-05-20');
    seedMommyFixture(h);
    h.repo.children = [childRow('c1', name: _baby, birth: '2026-05-20', due: '2026-05-20', gender: 'girl')];
    h.aptekOffer = fixtureAptekOffer;
    // Live content rows (day 192 info and message, development tips) with their per-language columns.
    final live = (jsonDecode(File('test/store_shots/mommy_day_192.json').readAsStringSync()) as Map).cast<String, dynamic>();
    h.repo.dailyInfo = {192: (live['info'] as Map).cast<String, dynamic>()};
    h.repo.messages = {192: (live['msg'] as Map).cast<String, dynamic>()};
    h.repo.tips = [for (final t in live['tips'] as List) (t as Map).cast<String, dynamic>()];
    final container = ProviderContainer(overrides: h.overrides);
    addTearDown(container.dispose);
    await realI18n();
    container.read(userStoreProvider.notifier).setLanguage(_lang);
    _surface(tester);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: _app(RepaintBoundary(
        key: const ValueKey('shot'),
        child: Stack(children: [
          const Positioned.fill(child: V4PageBackground()),
          const Positioned.fill(
            child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(20, 47, 20, 130), child: MommyDashboard()),
          ),
          Positioned(left: 0, right: 0, bottom: 0, child: BottomNavBar(activeTab: ShellTab.home, onTabChange: (_) {}, style: BottomNavStyle.v4)),
        ]),
      )),
    ));
    await _shot(tester, find.byKey(const ValueKey('shot')), 'mommy-home');
    await h.finish(tester);
  });

  testWidgets('ai-bump', (tester) async {
    final env = AiChatEnv(extra: [aiChatClockProvider.overrideWithValue(() => DateTime(2026, 11, 20, 9))]);
    final s = env.container.read(userStoreProvider.notifier);
    s.setLanguage(_lang);
    s.setLifeStage('bump');
    s.setAuth(true, 'user-1', null, _mother);
    env.history.rows.addAll([
      {'id': 'r1', 'user_id': 'user-1', 'chat_type': 'woman', 'role': 'user', 'content': _clean(_demo['ai_question']), 'created_at': '2026-11-20T08:58:00Z'},
      {
        'id': 'r2', 'user_id': 'user-1', 'chat_type': 'woman', 'role': 'assistant', //
        'content': _clean((_demo['ai_answer'] as List).join()), 'created_at': '2026-11-20T08:59:00Z',
      },
    ]);
    await realI18n();
    _surface(tester);
    addTearDown(env.container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: env.container,
      child: _app(RepaintBoundary(
        key: const ValueKey('shot'),
        child: V4PageBackground(
          child: Stack(children: [
            const Positioned(left: 0, right: 0, top: 47, bottom: 110, child: AIChatScreen()),
            Positioned(left: 0, right: 0, bottom: 0, child: BottomNavBar(activeTab: ShellTab.ai, onTabChange: (_) {}, style: BottomNavStyle.v4)),
          ]),
        ),
      )),
    ));
    await _shot(tester, find.byKey(const ValueKey('shot')), 'ai-bump');
    await env.finish(tester);
  });

  testWidgets('community', (tester) async {
    final now = DateTime.now().toUtc();
    String ago(int minutes) => now.subtract(Duration(minutes: minutes)).toIso8601String();
    final authors = (_demo['authors'] as List).cast<String>();
    final texts = [for (final t in _demo['posts'] as List) _clean(t)];
    final members = <String, Map<String, dynamic>>{
      for (var i = 0; i < 3; i++)
        'u${i + 1}': {'user_id': 'u${i + 1}', 'name': authors[i], 'life_stage': i == 2 ? 'mommy' : 'bump', 'is_premium': false, 'is_verified': false},
      for (var i = 1; i <= 4; i++) 's$i': {'user_id': 's$i', 'name': authors[(i - 1) % 3].split(' ').first, 'avatar_url': null},
    };
    final posts = <Map<String, dynamic>>[
      for (var i = 0; i < 3; i++)
        {
          'id': 'post-$i', 'user_id': 'u${i + 1}', 'content': texts[i], 'language': _lang, 'media_urls': <String>[], //
          'is_anonymous': false, 'is_active': true, 'is_pinned': false, 'comments_locked': false, 'group_id': null,
          'tagged_group_ids': <String>[], 'likes_count': [24, 41, 17][i], 'comments_count': [8, 12, 15][i],
          'created_at': ago([5, 22, 60][i]), 'updated_at': ago([5, 22, 60][i]),
        },
    ];
    final stories = <Map<String, dynamic>>[
      for (var i = 1; i <= 4; i++)
        {'id': 'st$i', 'user_id': 's$i', 'media_type': 'image', 'media_url': '/s$i.png', 'created_at': ago(30 + i), 'likes_count': 0, 'view_count': 0},
    ];
    final backend = FakeCommunityBackend();
    backend.onGetUser = () async => 'viewer';
    backend.onProfileCards = (ids) async => members;
    backend.onRpc = (fn, params) async => fn == 'get_community_feed_v2' ? posts : null;
    backend.onSelect = (q) async => q.table == 'community_stories' ? stories : const <Map<String, dynamic>>[];
    await realI18n();
    _surface(tester);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...communityOverrides(
          backend: backend,
          userId: 'viewer',
          language: _lang,
          profile: Profile({'id': 'p-viewer', 'user_id': 'viewer', 'name': _mother}),
          client: QueryClient(defaults: const QueryDefaults(retry: noRetry)),
        ),
        storyStorageProvider.overrideWithValue(FakeStoryStorage()),
        communityStoriesBarProvider.overrideWithValue(buildCommunityStoriesBar),
        communityOnlineProvider.overrideWithValue(true),
        communityNotificationsUnreadProvider.overrideWithValue(3),
        communityDmUnreadProvider.overrideWithValue(0),
      ],
      child: _app(const RepaintBoundary(
        key: ValueKey('shot'),
        child: V4CommunityFrame(sliver: CommunityScreen(onOpenNotifications: _bottomNavFree)),
      )),
    ));
    await _shot(tester, find.byKey(const ValueKey('shot')), 'community');
    await flushCommunity(tester);
    DomainClock.reset();
  });
}
