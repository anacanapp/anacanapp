// Ported from: (Flutter-only) prototype `planItems()` / `dayPlan()` / `celebrate()`: the "Bu günün planı" card of
// the bump / mommy / flow homes: items, ticks derived from logged data, manual ticks per day, the once-a-day
// celebration.
import 'package:anacan/features/home/plan/day_plan.dart';
import 'package:anacan/features/home/plan/day_plan_card.dart';
import 'package:anacan/state/state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../home_test_support.dart';

const _vitDone = HomeTrackerToday(available: true, done: true, count: 2, total: 2);
const _vitHalf = HomeTrackerToday(available: true, count: 1, total: 2);
const _kickDone = HomeTrackerToday(available: true, done: true);

List<String> _ids(List<DayPlanItem> items) => [for (final i in items) i.id];

void main() {
  setUp(() async => installRealI18n());

  group('buildDayPlan', () {
    DayPlanInputs inputs(String stage, {int? week, HomeTrackerToday vit = HomeTrackerToday.unavailable, HomeTrackerToday kicks = HomeTrackerToday.unavailable, int water = 0, int goal = 10, bool mood = false, Set<String> manual = const {}}) =>
        DayPlanInputs(stage: stage, pregnancyWeek: week, vitamins: vit, kicks: kicks, water: water, waterGoal: goal, moodLogged: mood, manual: manual);

    test('bump: the kick item appears from week 28, only when the kick counter is wired', () {
      expect(_ids(buildDayPlan(inputs('bump', week: 27, vit: _vitHalf, kicks: _kickDone))), ['vit', 'water', 'walk', 'mood']);
      expect(_ids(buildDayPlan(inputs('bump', week: 28, vit: _vitHalf, kicks: _kickDone))), ['vit', 'water', 'kick', 'walk', 'mood']);
      expect(_ids(buildDayPlan(inputs('bump', week: 30))), ['water', 'walk', 'mood']);
    });

    test('mommy: tummy time and a walk with the baby are manual ticks; no kick item', () {
      final items = buildDayPlan(inputs('mommy', kicks: _kickDone, goal: 12, manual: {'tummy'}));
      expect(_ids(items), ['water', 'tummy', 'walk', 'mood']);
      expect(items[1].done, isTrue);
      expect(items[1].action, DayPlanAction.manual);
      expect(items[2].label, 'Körpə ilə gəzinti');
      expect(items[2].done, isFalse);
    });

    test('flow: vitamins (when scheduled), water, walk, mood', () {
      expect(_ids(buildDayPlan(inputs('flow', vit: _vitDone, goal: 8))), ['vit', 'water', 'walk', 'mood']);
    });

    test('done state comes from the logged data', () {
      final items = buildDayPlan(inputs('bump', week: 30, vit: _vitHalf, kicks: _kickDone, water: 10, mood: true));
      final byId = {for (final i in items) i.id: i};
      expect(byId['vit']!.done, isFalse);
      expect(byId['vit']!.sub, '1/2 qəbul edildi');
      expect(byId['water']!.done, isTrue);
      expect(byId['water']!.sub, '10/10 stəkan');
      expect(byId['kick']!.done, isTrue);
      expect(byId['mood']!.done, isTrue);
      expect(byId['walk']!.done, isFalse);
      expect(buildDayPlan(inputs('bump', week: 30, water: 9)).firstWhere((i) => i.id == 'water').done, isFalse);
    });

    test('tracked items open their tools', () {
      final items = buildDayPlan(inputs('bump', week: 30, vit: _vitHalf, kicks: _kickDone));
      expect({for (final i in items) i.id: i.toolId}, {
        'vit': 'vitamin-tracker',
        'water': 'nutrition',
        'kick': 'kick',
        'walk': null,
        'mood': 'mood-diary',
      });
    });

    test('no item carries a duration or count the app does not already track', () {
      for (final stage in ['bump', 'mommy', 'flow']) {
        for (final item in buildDayPlan(inputs(stage, week: 30, vit: _vitHalf, kicks: _kickDone))) {
          final text = '${item.label} ${item.sub ?? ''}';
          expect(RegExp(r'\d+\s*(dəq|saat|min)').hasMatch(text), isFalse, reason: text);
        }
      }
    });
  });

  group('device-local state', () {
    test('manual ticks are per user and per day; older days are dropped', () {
      final store = LocalStore.memory();
      expect(togglePlanManualTick(store, 'u1', '2026-11-26', 'walk'), {'walk'});
      expect(togglePlanManualTick(store, 'u1', '2026-11-27', 'tummy'), {'tummy'});
      expect(readPlanManualTicks(store, 'u1', '2026-11-26'), isEmpty);
      expect(readPlanManualTicks(store, 'u1', '2026-11-27'), {'tummy'});
      expect(readPlanManualTicks(store, 'u2', '2026-11-27'), isEmpty);
      expect(togglePlanManualTick(store, 'u1', '2026-11-27', 'tummy'), isEmpty);
    });

    test('the celebration is remembered once per day', () {
      final store = LocalStore.memory();
      expect(planCelebrated(store, 'u1', '2026-11-27'), isFalse);
      markPlanCelebrated(store, 'u1', '2026-11-27');
      expect(planCelebrated(store, 'u1', '2026-11-27'), isTrue);
      expect(planCelebrated(store, 'u1', '2026-11-28'), isFalse);
    });
  });

  group('DayPlanCard', () {
    late List<BuildContext> cheers;

    Future<HomeTestEnv> pumpCard(WidgetTester tester, String stage,
        {int? week, HomeTrackerToday vit = HomeTrackerToday.unavailable, HomeTrackerToday kicks = HomeTrackerToday.unavailable, Map<String, JsonRow> daily = const {}}) async {
      cheers = [];
      final env = HomeTestEnv(
        stage: stage,
        extra: [
          homeVitaminsTodayProvider.overrideWithValue(vit),
          homeKickSessionTodayProvider.overrideWithValue(kicks),
          dayPlanCelebrationProvider.overrideWithValue((context) async => cheers.add(context)),
        ],
      );
      addTearDown(env.dispose);
      env.repo.dailyRows.addAll({for (final e in daily.entries) e.key: {...e.value}});
      phoneSurface(tester);
      await tester.pumpWidget(env.wrap(DayPlanCard(stage: stage, pregnancyWeek: week), padded: true));
      await settle(tester);
      return env;
    }

    testWidgets('shows the ring, the steps left and the items', (tester) async {
      await pumpCard(tester, 'bump', week: 30, vit: _vitHalf, kicks: _kickDone, daily: {
        '2026-11-27': {'water_intake': 3, 'mood': 4},
      });
      expect(find.text('Bu günün planı'), findsOneWidget);
      expect(find.text('2/5'), findsOneWidget);
      expect(find.text('3 addım qalıb'), findsOneWidget);
      expect(find.text('3/10 stəkan'), findsOneWidget);
      for (final id in ['vit', 'water', 'kick', 'walk', 'mood']) {
        expect(find.byKey(ValueKey('day-plan-$id')), findsOneWidget);
      }
    });

    testWidgets('tapping a tracked item opens its tool', (tester) async {
      final env = await pumpCard(tester, 'bump', week: 30, vit: _vitHalf, kicks: _kickDone);
      for (final id in ['vit', 'water', 'kick', 'mood']) {
        await tester.tap(find.byKey(ValueKey('day-plan-$id')));
      }
      expect(env.nav.map((n) => '$n'), ['tool:vitamin-tracker', 'tool:nutrition', 'tool:kick', 'tool:mood-diary']);
    });

    testWidgets('manual items tick on tap and persist for the day', (tester) async {
      final env = await pumpCard(tester, 'mommy');
      expect(find.text('0/4'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('day-plan-walk')));
      await tester.pump();
      expect(find.text('1/4'), findsOneWidget);
      expect(env.nav, isEmpty);
      expect(readPlanManualTicks(env.store, 'u1', '2026-11-27'), {'walk'});
      await tester.tap(find.byKey(const ValueKey('day-plan-walk')));
      await tester.pump();
      expect(find.text('0/4'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('completing the last item celebrates once per day', (tester) async {
      final env = await pumpCard(tester, 'mommy', daily: {
        '2026-11-27': {'water_intake': 12, 'mood': 3},
      });
      await tester.tap(find.byKey(const ValueKey('day-plan-tummy')));
      await tester.pump();
      expect(find.text('1 addım qalıb'), findsOneWidget);
      expect(cheers, isEmpty);
      await tester.tap(find.byKey(const ValueKey('day-plan-walk')));
      await tester.pump();
      expect(find.text('Hamısı tamamlandı. Əla gün!'), findsOneWidget);
      // Confetti (2.2 s) and the card 500 ms after it.
      await tester.pump(const Duration(milliseconds: 600));
      expect(cheers, hasLength(1));
      await tester.pump(const Duration(seconds: 3));
      expect(planCelebrated(env.store, 'u1', '2026-11-27'), isTrue);

      // Un-tick and tick again: no second celebration today.
      await tester.tap(find.byKey(const ValueKey('day-plan-walk')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('day-plan-walk')));
      await tester.pump(const Duration(seconds: 3));
      expect(cheers, hasLength(1));
    });

    testWidgets('never celebrates while a tracker is still loading', (tester) async {
      await pumpCard(tester, 'flow', vit: const HomeTrackerToday(available: true, done: true, loading: true, count: 1, total: 1), daily: {
        '2026-11-27': {'water_intake': 8, 'mood': 3},
      });
      await tester.tap(find.byKey(const ValueKey('day-plan-walk')));
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('4/4'), findsOneWidget);
      expect(cheers, isEmpty);
    });

    testWidgets('the celebration card says Möhtəşəm! and closes', (tester) async {
      phoneSurface(tester);
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: GestureDetector(key: const ValueKey('open'), onTap: () => showDayPlanCelebration(context), child: const Text('open')),
          ),
        ),
      ));
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      expect(find.text('Möhtəşəm!'), findsOneWidget);
      expect(find.text('Bu günün planını tam tamamladınız.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('day-plan-cheer-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('day-plan-cheer')), findsNothing);
    });
  });
}
