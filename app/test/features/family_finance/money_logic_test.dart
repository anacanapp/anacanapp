import 'package:anacan/features/family_finance/data/family_finance_store.dart';
import 'package:anacan/features/family_finance/data/ff_content.dart';
import 'package:anacan/features/family_finance/domain/calculators.dart';
import 'package:anacan/features/family_finance/domain/money.dart';
import 'package:anacan/features/tools/data/tool_config.dart';
import 'package:anacan/features/tools/hub/hub_categories.dart';
import 'package:anacan/features/tools/hub/hub_model.dart';
import 'package:anacan/shell/nav/ids.dart';
import 'package:anacan/state/local_store.dart';
import 'package:anacan/state/persisted_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 3, 10);

  group('formatting', () {
    test('ffNum reads like parseFloat', () {
      expect(ffNum('12.5'), 12.5);
      expect(ffNum('12,5'), 12.5);
      expect(ffNum(''), 0);
      expect(ffNum('abc'), 0);
      expect(ffNum(7), 7);
    });

    test('ffMoney groups thousands with a dot and rounds', () {
      expect(ffMoney(1500), '1.500 ₼');
      expect(ffMoney(1234567.6), '1.234.568 ₼');
      expect(ffMoney(0), '0 ₼');
      expect(ffMoney(-250), '-250 ₼');
    });

    test('dates and months', () {
      expect(ffIso(now), '2026-03-10');
      expect(ffYm(now), '2026-03');
      expect(ffAddMonths(now, -3), '2025-12');
      expect(ffAddMonths(now, 12), '2027-03');
      expect(ffMonthsTo('2026-09', now), 6);
      expect(ffDaysInMonth(DateTime(2028, 2, 1)), 29);
      expect(ffDaysLeft(now), 22);
      expect(ffMonthName(3), 'Mart');
    });
  });

  group('month record', () {
    test('expenses, stats and per-day budget', () {
      final d = FfMoneyData(income: 1000);
      expect(ffAddExpense(d, amount: 0, cat: 'erzaq', now: now), isNotNull);
      expect(ffAddExpense(d, amount: 100, cat: 'erzaq', note: ' bazar ', now: now), isNull);
      expect(ffAddExpense(d, amount: 50, cat: 'ev', date: '2026-02-20', now: now), isNull);
      expect(d.tx.first.note, 'bazar');
      final s = ffStats(d, now);
      expect(s.spent, 100);
      expect(s.left, 900);
      expect(s.byCategory['erzaq'], 100);
      expect(s.projection, closeTo(100 / 10 * 31, 1e-9));
      expect(ffPerDay(d, now), closeTo(900 / 22, 1e-9));
    });

    test('paying a bill adds an expense; undo and delete unlink it', () {
      final d = FfMoneyData(income: 1000);
      expect(ffAddBill(d, name: '', amount: 10, day: 5, cat: 'ev', kind: 'bill', now: now), isNotNull);
      expect(ffAddBill(d, name: 'TV', amount: 10, day: 5, cat: 'ev', kind: 'inst', now: now), isNotNull);
      expect(ffAddBill(d, name: 'Internet', amount: 25, day: 31, cat: 'ev', kind: 'bill', now: now), isNull);
      final b = d.bills.single;
      expect(b.day, 28);
      expect(ffUnpaidBills(d, now), [b]);
      expect(ffToggleBillPaid(d, b.id, now), isTrue);
      expect(d.tx.single.amount, 25);
      expect(ffBillPaid(b, now), isTrue);
      ffDeleteExpense(d, d.tx.single.id, now);
      expect(ffBillPaid(b, now), isFalse);
      expect(ffToggleBillPaid(d, b.id, now), isTrue);
      expect(ffToggleBillPaid(d, b.id, now), isFalse);
      expect(d.tx, isEmpty);
    });

    test('instalments count the remaining months', () {
      final d = FfMoneyData();
      ffAddBill(d, name: 'Soyuducu', amount: 55, day: 15, cat: 'ev', kind: 'inst', months: 6, now: now);
      final b = d.bills.single;
      expect(b.end, '2026-08');
      expect(ffInstalmentsLeft(b, now), 6);
      ffToggleBillPaid(d, b.id, now);
      expect(ffInstalmentsLeft(b, now), 5);
    });

    test('goals: monthly need and deposits', () {
      final d = FfMoneyData(income: 1000, limits: {'erzaq': 600});
      expect(ffAddGoal(d, name: 'Bağça', target: 0, now: now), isNotNull);
      expect(ffAddGoal(d, name: 'Bağça', target: 1200, months: 12, now: now), isNull);
      final g = d.goals.single;
      expect(g.due, '2027-03');
      expect(ffGoalNeed(g, now), 100);
      expect(ffDepositToGoal(d, g.id, 600, now), isNull);
      expect(ffGoalNeed(g, now), 50);
      expect(g.history.single.amount, 600);
      expect(ffLimitSummary(d), (total: 600.0, rest: 400.0, savingsShare: 40));
    });

    test('insights: empty fallback, top category and over-limit', () {
      expect(ffInsights(FfMoneyData(), now).single.icon, 'info');
      final d = FfMoneyData(income: 500, limits: {'erzaq': 100});
      ffAddExpense(d, amount: 150, cat: 'erzaq', now: now);
      ffAddExpense(d, amount: 50, cat: 'geyim', now: now);
      final ins = ffInsights(d, now);
      expect(ins.first.text, contains('Ərzaq'));
      expect(ins.where((i) => i.text.contains('limiti')), hasLength(1));
      expect(ffReportText(d, now), contains('Mart 2026'));
    });

    test('JSON round trip and version check', () {
      final d = FfMoneyData(income: 900);
      ffAddExpense(d, amount: 12.345, cat: 'korpe', now: now);
      ffAddGoal(d, name: 'Səyahət', target: 500, saved: 50, now: now);
      ffAddBill(d, name: 'Mobil', amount: 15, day: 3, cat: 'diger', kind: 'bill', now: now);
      ffToggleBillPaid(d, d.bills.single.id, now);
      final back = FfMoneyData.fromJson(d.toJson())!;
      expect(back.toJson(), d.toJson());
      expect(back.tx.first.amount, 12.35);
      expect(FfMoneyData.fromJson({'v': 2}), isNull);
      expect(FfMoneyData.fromJson('x'), isNull);
    });
  });

  group('calculators', () {
    Map<String, String> v(Map<String, String> m) => {...kFfCalcDefaults, ...m};

    test('every money field starts empty (no unsourced sample figures)', () {
      for (final k in ['inc', 'fix', 'bab', 'flex', 'b1', 'eE', 'eS', 'eC', 'gT', 'gS', 'gR', 'wD', 'wR', 'iP', 'iT', 'pM', 'pW', 'pG', 'pF']) {
        expect(kFfCalcDefaults[k], '', reason: k);
      }
    });

    test('budget', () {
      final r = ffBudget(v({'inc': '1000', 'fix': '500', 'bab': '200', 'flex': '100'}));
      expect(r.remaining, 200);
      expect(r.percents, [50, 20, 10, 20]);
      expect(r.suggestion, closeTo(60, 1e-9));
    });

    test('baby costs with empty fields total 0', () {
      expect(ffBabyCosts(kFfCalcDefaults).total, 0);
      final r = ffBabyCosts(v({'b1': '30', 'b2': '70'}));
      expect(r.total, 100);
      expect(r.yearly, 1200);
      expect(r.percents.take(2), [30, 70]);
    });

    test('emergency fund', () {
      final r = ffEmergency(v({'eE': '500', 'eS': '400', 'eC': '200'}));
      expect(r.target, 1500);
      expect(r.gap, 1100);
      expect(r.months, 6);
      expect(ffEmergencyAsGoal(v({'eE': '500', 'eS': '400', 'eC': '200'})), (target: 1500.0, saved: 400.0, months: 6));
    });

    test('savings goal without and with a typed rate', () {
      expect(ffSavingsGoal(v({'gT': '1200', 'gM': '24'})).perMonth, 50);
      final r = ffSavingsGoal(v({'gT': '1200', 'gM': '24', 'gR': '12'}));
      expect(r.withRate, isTrue);
      expect(r.perMonth, lessThan(50));
    });

    test('growth, instalment, price, security', () {
      final g = ffGrowth(v({'wD': '10', 'wY': '2'}));
      expect(g.invested, 240);
      expect(g.balance, 240);
      expect(g.shown.map((y) => y.year), [1, 2]);
      expect(ffGrowth(v({'wD': '10', 'wY': '40'})).years, 25);
      final i = ffInstalment(v({'iP': '600', 'iN': '12', 'iT': '660'}));
      expect(i.monthly, 55);
      expect(i.overpayPct, '10.0');
      final p = ffPrice(v({'pM': '20', 'pH': '2', 'pW': '5'}));
      expect(p.price, 30);
      final s = ffSecurity([true, false, null, true]);
      expect((s.score, s.total, s.firstMissing), (2, 4, 1));
    });
  });

  group('content', () {
    test('modules, glossary and security questions are present', () {
      final mods = ffModules();
      expect(mods, hasLength(6));
      expect(mods.fold(0, (s, m) => s + m.lessons.length), 16);
      expect(ffGlossary(), isNotEmpty);
      expect(ffSecurityQuestions(), hasLength(ffSecurityAdvice().length));
      for (final m in mods) {
        for (final l in m.lessons) {
          for (final pg in l.pages) {
            if (pg.tool != null) expect(kFfCalcIds, contains(pg.tool));
            if (pg.quiz != null) expect(pg.quiz!.correct, inInclusiveRange(0, pg.quiz!.answers.length - 1));
          }
        }
      }
    });
  });

  group('store', () {
    test('persists money and progress per user scope', () {
      final store = LocalStore.memory();
      ProviderContainer make(String scope) => ProviderContainer(overrides: [
            localStoreProvider.overrideWithValue(store),
            familyFinanceScopeProvider.overrideWithValue(scope),
            familyFinanceClockProvider.overrideWithValue(() => now),
          ]);
      final a = make('u1');
      addTearDown(a.dispose);
      final n = a.read(familyFinanceStoreProvider.notifier);
      expect(n.updateMoney((d, now) => ffAddExpense(d, amount: 40, cat: 'erzaq', now: now)), isNull);
      n.markToolUsed('budget');
      n.updateProgress((p) => p.copyWith(done: {'0-0'}, answers: {'0-0-3': 1}));

      final again = make('u1');
      addTearDown(again.dispose);
      final st = again.read(familyFinanceStoreProvider);
      expect(st.money.tx.single.amount, 40);
      expect(st.progress.usedTools, {'budget'});
      expect(st.progress.done, {'0-0'});
      expect(st.progress.answers, {'0-0-3': 1});

      final other = make('u2');
      addTearDown(other.dispose);
      expect(other.read(familyFinanceStoreProvider).money.tx, isEmpty);

      n.resetMoney(sample: false);
      expect(a.read(familyFinanceStoreProvider).money.tx, isEmpty);
      expect(a.read(familyFinanceStoreProvider).progress.done, {'0-0'});
    });

    test('flags default off', () {
      final c = ProviderContainer(overrides: [localStoreProvider.overrideWithValue(LocalStore.memory())]);
      addTearDown(c.dispose);
      expect(c.read(familyFinanceSponsorSlotsProvider), isFalse);
      expect(c.read(familyFinanceSponsorNameProvider), isNull);
      expect(c.read(familyFinanceDemoDataProvider), isFalse);
    });
  });

  group('tools hub', () {
    test('the family-finance tile shows for pregnancy and mommy when visible', () {
      final rows = [ToolConfig.fromRow({'tool_id': 'first-aid', 'name': 'İlk yardım', 'life_stages': ['bump', 'mommy']})];
      expect(buildHubTools(rows, const HubContext(lifeStage: 'bump')).where((t) => t.id == 'family-finance'), isEmpty);
      final tile = buildHubTools(rows, const HubContext(lifeStage: 'bump', familyFinanceVisible: true)).singleWhere((t) => t.id == 'family-finance');
      expect(tile.name, 'Ailə maliyyəsi');
      expect(tile.stages, ['bump', 'mommy']);
      expect(isHubToolAvailable(tile, const HubContext(lifeStage: 'bump')), isTrue);
      expect(isHubToolAvailable(tile, const HubContext(lifeStage: 'flow')), isFalse);
      expect(ToolId.tryParse('family-finance'), ToolId.familyFinance);
      expect(hubCategoryOf(tile), HubCategory.mom);
    });
  });
}
