import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/forecast.dart';
import '../theme.dart';
import 'biz_finance_screen.dart';
import 'editors.dart';
import 'widgets.dart';

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});
  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  String view = 'personal';
  int period = 2; // 0 week, 1 ten days, 2 month end

  @override
  Widget build(BuildContext context) {
    if (view == 'biz') {
      return BizFinanceScreen(header: _switcher());
    }
    final s = context.watch<AppState>();
    final p = s.profile;
    final cur = p.currency;
    final now = DateTime.now();
    final f = personalForecast(now, p.budget, s.list('txns'), s.list('subs'), s.list('bills'));
    final days = [7, 10, f.daysLeft][period].clamp(0, f.daysLeft);
    final periodNeed = f.dailySpend.take(days).fold<double>(0, (a, v) => a + v);
    final over = f.overBudget > 0;
    final recent = s.list('txns').where((t) => t['income'] != true).toList()..sort((a, b) => str(b['date']).compareTo(str(a['date'])));

    return RPage(
      title: 'Maliyyə',
      subtitle: '${monthsAz[now.month - 1]} · şəxsi',
      actions: [_switcher()],
      fab: Padding(
        padding: const EdgeInsets.only(bottom: 76),
        child: FloatingActionButton.extended(
          backgroundColor: RC.ink,
          foregroundColor: Colors.white,
          onPressed: () => editExpense(context),
          icon: const Icon(Icons.add),
          label: const Text('Xərc'),
        ),
      ),
      children: [
        RCard(
          gradient: LinearGradient(colors: [RC.tint(RC.parla, .35), RC.tint(RC.atelyx, .2)]),
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Bu ay xərclənib', style: TextStyle(color: RC.muted)),
            const SizedBox(height: 4),
            Text(money(f.spent, cur), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -.8)),
            const SizedBox(height: 10),
            if (p.budget > 0) ...[
              Bar(value: f.spent / p.budget, color: f.spent > p.budget ? RC.danger : RC.ink),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => _editBudget(context, s),
                child: Text('Büdcə ${money(p.budget, cur)} · ${money((p.budget - f.spent).clamp(0, double.infinity), cur)} qalıb · ${f.daysLeft} gün',
                    style: const TextStyle(color: RC.muted, fontSize: 13)),
              ),
            ] else
              TextButton(onPressed: () => _editBudget(context, s), child: const Text('Aylıq büdcə təyin et')),
          ]),
        ),
        RCard(
          color: RC.ink,
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Ay sonuna qədər lazım olacaq', style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 4),
            Text(money(f.need, cur), style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w700)),
            Text('ehtimal aralığı ${money(f.needLow, cur)} – ${money(f.needHigh, cur)}', style: const TextStyle(color: Colors.white60, fontSize: 13)),
            const SizedBox(height: 14),
            _split(f, cur),
          ]),
        ),
        if (p.budget > 0)
          RCard(
            color: over ? RC.tint(RC.danger, .15) : RC.tint(RC.hugg, .3),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(over ? 'Büdcəni təxminən ${money(f.overBudget, cur)} keçə bilərsiniz' : 'Büdcəyə sığırsınız',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 6),
              Text(
                'Xərclənib ${money(f.spent, cur)} + gözlənilir ${money(f.need, cur)} = ${money(f.projected, cur)} · büdcə ${money(p.budget, cur)}',
                style: const TextStyle(color: RC.muted, fontSize: 13),
              ),
              if (over && f.unusedSubs.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Təklif: istifadə etmədiyiniz ${f.unusedSubs.map((x) => x.name).join(', ')} abunəliklərini ləğv etsəniz, ayda ${money(f.unusedSubs.fold<double>(0, (a, x) => a + x.amount), cur)} qənaət.',
                  style: const TextStyle(height: 1.4),
                ),
              ],
            ]),
          ),
        RCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ChoiceRow(options: const {0: 'Bu həftə', 1: '10 gün', 2: 'Ay sonuna'}, value: period, onChanged: (v) => setState(() => period = v)),
            const SizedBox(height: 14),
            Row(children: [
              Text(money(periodNeed, cur), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text('$days gün', style: const TextStyle(color: RC.muted)),
            ]),
            const SizedBox(height: 10),
            MiniBars(
              values: f.dailySpend.take(days).toList(),
              labels: [for (var i = 0; i < days; i++) '${now.day + 1 + i}'],
              color: RC.tint(RC.parla, .8),
            ),
            const SizedBox(height: 6),
            Text('Gündəlik orta ${money(f.avgDaily, cur)}; hündür sütunlar abunəlik və ödəniş günləridir.', style: const TextStyle(color: RC.muted, fontSize: 12.5)),
          ]),
        ),
        SectionTitle('Abunəliklər', trailing: Text('ayda ${money(f.monthlySubs, cur)}')),
        RCard(
          padding: const EdgeInsets.all(6),
          child: Column(children: [
            for (final x in s.list('subs').toList()..sort((a, b) => numOf(a['day']).compareTo(numOf(b['day']))))
              _RecurringTile(col: 'subs', item: x, currency: cur),
            TextButton.icon(onPressed: () => editRecurring(context, 'subs'), icon: const Icon(Icons.add, size: 18), label: const Text('Abunəlik əlavə et')),
          ]),
        ),
        const SectionTitle('Aylıq ödənişlər'),
        RCard(
          padding: const EdgeInsets.all(6),
          child: Column(children: [
            for (final x in s.list('bills').toList()..sort((a, b) => numOf(a['day']).compareTo(numOf(b['day']))))
              _RecurringTile(col: 'bills', item: x, currency: cur),
            TextButton.icon(onPressed: () => editRecurring(context, 'bills'), icon: const Icon(Icons.add, size: 18), label: const Text('Ödəniş əlavə et')),
          ]),
        ),
        if (f.byCategory.isNotEmpty) ...[
          const SectionTitle('Bu ay kateqoriyalar'),
          RCard(
            child: Column(children: [
              for (final e in (f.byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(children: [
                    Row(children: [
                      Expanded(child: Text(expenseCategories[e.key] ?? e.key)),
                      Text(money(e.value, cur), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                    const SizedBox(height: 6),
                    Bar(value: f.spent == 0 ? 0 : e.value / f.spent, color: RC.parla),
                  ]),
                ),
            ]),
          ),
        ],
        RCard(
          color: RC.tint(RC.event, .35),
          child: Row(children: [
            const Icon(Icons.calendar_month_outlined),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Növbəti ay təxminən ${money(f.nextMonth, cur)} lazım olacaq (abunəliklər, ödənişlər və gündəlik orta xərc).',
                  style: const TextStyle(height: 1.4)),
            ),
          ]),
        ),
        const SectionTitle('Son xərclər'),
        RCard(
          padding: const EdgeInsets.all(6),
          child: Column(children: [
            if (recent.isEmpty) const EmptyHint('Hələ xərc yoxdur. Xərcləri əlavə etdikcə proqnoz dəqiqləşir.'),
            for (final t in recent.take(12))
              ListTile(
                dense: true,
                title: Text(str(t['note']).isEmpty ? (expenseCategories[str(t['category'])] ?? 'Xərc') : str(t['note'])),
                subtitle: Text('${expenseCategories[str(t['category'])] ?? ''} · ${dayMonthShort(parseLocal(str(t['date'])) ?? now)}'),
                trailing: Text(money(numOf(t['amount']), cur), style: const TextStyle(fontWeight: FontWeight.w600)),
                onTap: () => editExpense(context, t),
              ),
          ]),
        ),
      ],
    );
  }

  Widget _switcher() => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Pill('Şəxsi', selected: view == 'personal', color: Colors.white, onTap: () => setState(() => view = 'personal')),
          Pill('Biznes', selected: view == 'biz', color: Colors.white, onTap: () => setState(() => view = 'biz')),
        ]),
      );

  Widget _split(PersonalForecast f, String cur) {
    final total = f.need == 0 ? 1 : f.need;
    Widget seg(double v, Color c) => Expanded(flex: (v / total * 1000).round().clamp(1, 1000), child: Container(height: 8, color: c));
    Widget legend(Color c, String t) => Padding(
          padding: const EdgeInsets.only(right: 12, top: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [Dot(c), const SizedBox(width: 5), Text(t, style: const TextStyle(color: Colors.white70, fontSize: 12.5))]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Row(children: [seg(f.billsRest, RC.family), seg(f.subsRest, RC.atelyx), seg(f.variableRest, RC.event)]),
      ),
      Wrap(children: [
        legend(RC.family, 'Ödənişlər ${money(f.billsRest, cur)}'),
        legend(RC.atelyx, 'Abunəliklər ${money(f.subsRest, cur)}'),
        legend(RC.event, 'Gündəlik ${money(f.variableRest, cur)}'),
      ]),
    ]);
  }

  Future<void> _editBudget(BuildContext context, AppState s) async {
    final r = await editSheet(context, title: 'Aylıq büdcə', fields: const [F('budget', 'Şəxsi xərclər üçün aylıq büdcə', FK.number, required: true)], initial: {'budget': s.profile.budget});
    if (r != null) await s.saveProfile(s.profile.copyWith({'budget': numOf(r['budget'])}));
  }
}

class _RecurringTile extends StatelessWidget {
  const _RecurringTile({required this.col, required this.item, required this.currency});
  final String col;
  final Item item;
  final String currency;
  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final active = item['active'] != false;
    final unused = col == 'subs' && item['used'] == false;
    return ListTile(
      dense: true,
      title: Text(str(item['name']), style: TextStyle(decoration: active ? null : TextDecoration.lineThrough, fontWeight: FontWeight.w600)),
      subtitle: Text(
        [
          'hər ayın ${numOf(item['day']).round()}-i',
          if (!active) 'ləğv edilib',
          if (unused && active) 'istifadə olunmur',
        ].join(' · '),
        style: TextStyle(color: unused && active ? RC.danger : RC.muted),
      ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(money(numOf(item['amount']), currency), style: const TextStyle(fontWeight: FontWeight.w600)),
        if (unused && active)
          TextButton(
            onPressed: () async {
              await s.upsert(col, {...item, 'active': false});
              if (context.mounted) toast(context, '${str(item['name'])} proqnozdan çıxarıldı. Tətbiqin özündə də ləğv etməyi unutmayın.', onUndo: () => s.upsert(col, item));
            },
            child: const Text('Ləğv'),
          ),
      ]),
      onTap: () => editRecurring(context, col, item),
    );
  }
}
