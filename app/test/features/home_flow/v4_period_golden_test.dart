// v4 "Yeni Dizayn" goldens of the cycle home (artboard PeriodMain) and the cycle calendar / statistics screen
// (artboard PeriodStat) at 390x844, with the artboards' date (2 Dec 2026, cycle day 7). Compare with
// design-src/shots/PeriodMain.png and PeriodStat.png.
import 'package:anacan/core/cache/cache.dart' show queryClientProvider;
import 'package:anacan/design/design.dart';
import 'package:anacan/design/gallery.dart' show GalleryFrame;
import 'package:anacan/features/home_flow/flow_cycle_screen.dart';
import 'package:anacan/features/home_flow/flow_dashboard.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'flow_test_support.dart';

FlowTestEnv _env({bool withHistory = false}) {
  final env = FlowTestEnv(now: DateTime(2026, 12, 2, 10), lastPeriod: DateTime(2026, 11, 26));
  final r = env.repo;
  r.periodLogs = [
    for (final d in ['2026-11-26', '2026-11-27', '2026-11-28', '2026-11-29', '2026-11-30']) {'id': 'p$d', 'log_date': d, 'flow_intensity': 'medium'},
  ];
  r.tips = [
    {'id': 't1', 'title': 'Enerji yüksəlir', 'content': 'Estrogen artır: yeni işlərə başlamaq üçün yaxşı vaxtdır.', 'emoji': '⚡', 'category': 'general', 'phase': 'follicular'},
    {'id': 't2', 'title': 'Yeni məşqlər sınayın', 'content': 'Bədən intensiv yükə hazırdır: HIIT, qaçış və ya ağırlıq məşqi.', 'emoji': '🏃', 'category': 'exercise', 'phase': 'follicular'},
    {'id': 't3', 'title': 'Protein gücü', 'content': 'Toyuq, balıq, yumurta və paxlalılar əzələ bərpasını dəstəkləyir.', 'emoji': '🥗', 'category': 'nutrition', 'phase': 'follicular'},
  ];
  r.insights = [
    {'id': 'i1', 'title': '7-ci gün', 'content': 'Follikulyar faza.', 'emoji': '🌱'},
    {'id': 'i2', 'title': 'Mif və fakt', 'content': '…', 'emoji': '💜'},
    {'id': 'i3', 'title': 'Normal tsikl', 'content': '…', 'emoji': '🌼'},
    {'id': 'i4', 'title': 'Gigiyena', 'content': '…', 'emoji': '🕒'},
    {'id': 'i5', 'title': 'PMS', 'content': '…', 'emoji': '🙂'},
  ];
  r.reminders = [
    {'id': 'r1', 'reminder_type': 'period_start', 'days_before': 2, 'time_of_day': '09:00:00', 'is_enabled': true},
    {'id': 'r2', 'reminder_type': 'ovulation', 'days_before': 1, 'time_of_day': '09:00:00', 'is_enabled': true},
    {'id': 'r3', 'reminder_type': 'fertile_start', 'days_before': 1, 'time_of_day': '09:00:00', 'is_enabled': true},
  ];
  if (withHistory) {
    r.cycles = [
      {'id': 'c6', 'cycle_number': 6, 'start_date': '2026-10-22', 'end_date': null, 'cycle_length': null, 'period_length': 4, 'created_at': ''},
      {'id': 'c5', 'cycle_number': 5, 'start_date': '2026-08-30', 'end_date': '2026-10-22', 'cycle_length': 53, 'period_length': 6, 'created_at': ''},
      {'id': 'c4', 'cycle_number': 4, 'start_date': '2026-07-20', 'end_date': '2026-08-31', 'cycle_length': 42, 'period_length': 1, 'created_at': ''},
      {'id': 'c3', 'cycle_number': 3, 'start_date': '2026-06-25', 'end_date': '2026-07-20', 'cycle_length': 25, 'period_length': 2, 'created_at': ''},
    ];
  }
  return env;
}

/// The shell's home tab: viewport-fixed v4 gradient, 20px gutters, design top padding 60 (status bar + 13).
Widget _home(FlowTestEnv env, ScrollController controller) => UncontrolledProviderScope(
      container: env.container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: GalleryFrame(
          child: RepaintBoundary(
            key: const ValueKey('golden-root'),
            child: V4PageBackground(
              child: SingleChildScrollView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(20, 60, 20, 130),
                child: const FlowDashboard(),
              ),
            ),
          ),
        ),
      ),
    );

Widget _screen(FlowTestEnv env, FlowCycleTab tab) => UncontrolledProviderScope(
      container: env.container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: GalleryFrame(
          child: RepaintBoundary(key: const ValueKey('golden-root'), child: FlowCycleScreen(initialTab: tab)),
        ),
      ),
    );

void main() {
  flowSetUpAll();

  void surface(WidgetTester tester, {double height = 844}) {
    tester.view.physicalSize = Size(390, height);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 47);
    addTearDown(tester.view.reset);
  }

  Future<void> shoot(WidgetTester tester, FlowTestEnv env, String name) async {
        await goldenSettle(tester);
    await expectLater(find.byKey(const ValueKey('golden-root')), matchesGoldenFile('goldens/$name.png'));
    // Queries whose observers left during the test keep a gc timer; cancel them before the invariant check.
    await tester.pumpWidget(const SizedBox());
    env.container.read(queryClientProvider).dispose();
  }

  for (final (i, offset) in [0.0, 700.0, 1400.0].indexed) {
    testWidgets('v4 PeriodMain p$i', (tester) async {
      final env = _env();
      addTearDown(env.dispose);
      surface(tester);
      final controller = ScrollController();
      await tester.pumpWidget(_home(env, controller));
            await goldenSettle(tester);
      if (offset > 0) {
        controller.jumpTo(offset.clamp(0, controller.position.maxScrollExtent));
        await tester.pump();
        await settleSvgs(tester);
      }
      await shoot(tester, env, i == 0 ? 'v4_period_main' : 'v4_period_main_p$i');
    });
  }

  for (final (tab, name) in [
    (FlowCycleTab.calendar, 'v4_period_stat'),
    (FlowCycleTab.stats, 'v4_period_stat_stats'),
    (FlowCycleTab.reminders, 'v4_period_stat_reminders'),
    (FlowCycleTab.stats, 'v4_period_stat_stats_full'),
  ]) {
    testWidgets('v4 PeriodStat $name', (tester) async {
      final env = _env(withHistory: tab == FlowCycleTab.stats);
      addTearDown(env.dispose);
      surface(tester, height: name.endsWith('_full') ? 1900 : 844);
      await tester.pumpWidget(_screen(env, tab));
      await shoot(tester, env, name);
    });
  }
}
