import 'package:anacan/features/family_finance/data/family_finance_store.dart';
import 'package:anacan/features/family_finance/ui/family_finance_tool.dart';
import 'package:anacan/state/local_store.dart';
import 'package:anacan/state/persisted_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tools/v4_common/v4_golden_harness.dart';

void main() {
  final now = DateTime(2026, 3, 10);

  Future<ProviderContainer> pump(WidgetTester tester, {LocalStore? store, bool sponsor = false}) async {
    var backs = 0;
    await pumpV4Tool(
      tester,
      FamilyFinanceTool(onBack: () => backs++),
      overrides: [
        localStoreProvider.overrideWithValue(store ?? LocalStore.memory()),
        familyFinanceScopeProvider.overrideWithValue('u1'),
        familyFinanceClockProvider.overrideWithValue(() => now),
        familyFinanceSponsorSlotsProvider.overrideWithValue(sponsor),
      ],
    );
    await tester.pump();
    return ProviderScope.containerOf(tester.element(find.byType(FamilyFinanceTool)));
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> drainToasts(WidgetTester tester) => tester.pump(const Duration(seconds: 5));

  testWidgets('hub shows the empty month, modules and no sponsor labels by default', (tester) async {
    await pump(tester);
    expect(find.text('Ailə maliyyəsi'), findsWidgets);
    expect(find.byKey(const ValueKey('ff-card-left')), findsOneWidget);
    expect(find.text('0 ₼'), findsWidgets);
    expect(find.byKey(const ValueKey('ff-mod-0')), findsOneWidget);
    expect(find.textContaining('SPONSORLUQ'), findsNothing);
    expect(find.textContaining('Tərəfdaş'), findsNothing);
    await drainToasts(tester);
  });

  testWidgets('add an expense, then set income from the empty-state link', (tester) async {
    final store = LocalStore.memory();
    final c = await pump(tester, store: store);
    await tap(tester, find.byKey(const ValueKey('ff-qa-add')));
    expect(find.text('Yeni xərc'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('ff-add-amount')), '25');
    await tap(tester, find.byKey(const ValueKey('ff-cat-korpe')));
    await tap(tester, find.byKey(const ValueKey('ff-add-save')));
    final tx = c.read(familyFinanceStoreProvider).money.tx.single;
    expect((tx.amount, tx.cat, tx.date), (25.0, 'korpe', '2026-03-10'));
    expect(find.byKey(ValueKey('ff-tx-${tx.id}')), findsOneWidget);
    expect(store.readJson(ffMoneyKey('u1')), isNotNull);

    await tap(tester, find.byKey(const ValueKey('ff-setup-plan')));
    await tester.enterText(find.byKey(const ValueKey('ff-income')), '1000');
    await tester.pump();
    expect(c.read(familyFinanceStoreProvider).money.income, 1000);
    expect(find.text('1.000 ₼'), findsWidgets);
    await drainToasts(tester);
  });

  testWidgets('a lesson can be read to the end, with a quiz answer', (tester) async {
    final c = await pump(tester);
    await tap(tester, find.byKey(const ValueKey('ff-mod-0')));
    await tap(tester, find.byKey(const ValueKey('ff-les-0')));
    for (var i = 0; i < 20 && find.byKey(const ValueKey('ff-next-page')).evaluate().isNotEmpty; i++) {
      final quiz = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('ff-ans-'));
      if (quiz.evaluate().isNotEmpty) {
        await tap(tester, quiz.first);
        expect(find.byKey(const ValueKey('ff-quiz-feedback')), findsOneWidget);
      }
      await tap(tester, find.byKey(const ValueKey('ff-next-page')));
    }
    expect(find.text('Dərs tamamlandı'), findsOneWidget);
    expect(c.read(familyFinanceStoreProvider).progress.done, contains('0-0'));
    await drainToasts(tester);
  });

  testWidgets('calculators: budget result and saving the emergency fund as a goal', (tester) async {
    final c = await pump(tester);
    await tap(tester, find.byKey(const ValueKey('ff-tile-budget')));
    await tester.enterText(find.byKey(const ValueKey('ff-v-inc')), '1000');
    await tester.enterText(find.byKey(const ValueKey('ff-v-fix')), '400');
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const ValueKey('ff-budget-rest'))).data, '600 ₼');
    expect(c.read(familyFinanceStoreProvider).progress.usedTools, contains('budget'));

    // Back to the section hub, then to the emergency fund calculator.
    await tap(tester, find.bySemanticsLabel(RegExp('Geri|Back')).first);
    await tap(tester, find.byKey(const ValueKey('ff-tile-emerg')));
    await tester.enterText(find.byKey(const ValueKey('ff-v-eE')), '500');
    await tester.enterText(find.byKey(const ValueKey('ff-v-eC')), '100');
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const ValueKey('ff-emerg-target'))).data, '1.500 ₼');
    await tap(tester, find.byKey(const ValueKey('ff-save-goal')));
    final g = c.read(familyFinanceStoreProvider).money.goals.single;
    expect((g.target, g.due), (1500.0, '2027-06'));
    await drainToasts(tester);
  });

  testWidgets('sponsor slots show only behind the flag', (tester) async {
    await pump(tester, sponsor: true);
    expect(find.textContaining('SPONSORLUQ'), findsWidgets);
    await drainToasts(tester);
  });
}
