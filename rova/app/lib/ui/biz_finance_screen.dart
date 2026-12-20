import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/forecast.dart';
import '../theme.dart';
import 'editors.dart';
import 'widgets.dart';

class BizFinanceScreen extends StatefulWidget {
  const BizFinanceScreen({super.key, this.header, this.back = false});
  final Widget? header;
  final bool back;
  @override
  State<BizFinanceScreen> createState() => _BizFinanceScreenState();
}

class _BizFinanceScreenState extends State<BizFinanceScreen> {
  String? only;
  Scenario scenario = Scenario.base;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cur = s.profile.currency;
    final now = DateTime.now();
    final bizs = s.list('businesses');
    final r = bizForecast(now, bizs, s.list('bizflows'), scenario, only: only);
    final f = only == null ? r.total : (r.items.isEmpty ? r.total : r.items.first);
    final values = f.daily.map((p) => p.cash).toList();
    final lowIdx = f.daily.indexWhere((p) => p.date == f.low.date);

    return RPage(
      title: 'Biznes proqnozu',
      subtitle: '${dayMonth(now)} · ay sonuna ${daysInMonth(now.year, now.month) - now.day} gün · pul axını',
      back: widget.back,
      actions: [if (widget.header != null) widget.header!],
      fab: Padding(
        padding: EdgeInsets.only(bottom: widget.back ? 0 : 76),
        child: FloatingActionButton.extended(
          backgroundColor: RC.ink,
          foregroundColor: Colors.white,
          onPressed: bizs.isEmpty ? () => editBusiness(context) : () => editFlow(context, null, only ?? str(bizs.first['id'])),
          icon: const Icon(Icons.add),
          label: Text(bizs.isEmpty ? 'Biznes' : 'Pul axını'),
        ),
      ),
      children: [
        if (bizs.isEmpty)
          RCard(child: EmptyHint('Biznes əlavə edin: kassa və gözlənilən ödənişlərə görə ay sonunu hesablayım.', action: 'Biznes əlavə et', onAction: () => editBusiness(context)))
        else ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              Pill('Hamısı', selected: only == null, onTap: () => setState(() => only = null)),
              for (final b in bizs) ...[
                const SizedBox(width: 8),
                Pill(str(b['name']), selected: only == b['id'], icon: Icons.circle, color: RC.tint(bizColor(b), .3), onTap: () => setState(() => only = str(b['id']))),
              ],
            ]),
          ),
          const SizedBox(height: 14),
          RCard(
            color: RC.ink,
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('${dayMonth(DateTime(now.year, now.month + 1, 0))} kassada', style: const TextStyle(color: Colors.white70)),
                const Spacer(),
                Text('indi ${money(f.cash, cur)}', style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
              ]),
              const SizedBox(height: 6),
              Text(money(f.endCash, cur), style: TextStyle(color: f.endCash < 0 ? const Color(0xFFFF8A8A) : Colors.white, fontSize: 34, fontWeight: FontWeight.w700)),
              Text('${f.endCash - f.cash >= 0 ? '+' : ''}${money(f.endCash - f.cash, cur)} ay sonuna qədər', style: const TextStyle(color: Colors.white60, fontSize: 13)),
              const SizedBox(height: 14),
              Row(children: [
                _stat('Daxil olacaq', '+${money(f.inflow, cur)}'),
                const SizedBox(width: 8),
                _stat('Çıxacaq', '−${money(f.outflow, cur)}'),
                const SizedBox(width: 8),
                _stat('Pul yetər', f.runwayMonths == null ? 'müsbət axın' : '${dec(f.runwayMonths!)} ay'),
              ]),
            ]),
          ),
          RCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Ssenari', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('Təsdiqlənməmiş daxilolmaların nə qədərinin gələcəyi', style: TextStyle(color: RC.muted, fontSize: 12.5)),
              const SizedBox(height: 10),
              ChoiceRow(options: scenarioLabel, value: scenario, onChanged: (v) => setState(() => scenario = v)),
              const SizedBox(height: 16),
              MiniBars(
                values: values,
                labels: [for (final p in f.daily) p.date.substring(8)],
                color: RC.tint(RC.atelyx, .7),
                highlight: lowIdx < 0 ? null : lowIdx,
                height: 80,
              ),
              const SizedBox(height: 8),
              Text(
                f.low.cash < 0
                    ? 'Diqqət: ${dayMonth(DateTime.parse(f.low.date))} kassa mənfiyə düşür (${money(f.low.cash, cur)}).'
                    : 'Ən aşağı nöqtə: ${dayMonth(DateTime.parse(f.low.date))}, ${money(f.low.cash, cur)}.',
                style: TextStyle(color: f.low.cash < 0 ? RC.danger : RC.muted, fontSize: 13),
              ),
            ]),
          ),
          if (f.risks.isNotEmpty) ...[
            const SectionTitle('Risklər'),
            RCard(
              color: RC.tint(RC.event, .35),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final r in f.risks) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text('• $r', style: const TextStyle(height: 1.4))),
              ]),
            ),
          ],
          if (only == null && r.items.length > 1) ...[
            const SectionTitle('Bizneslər üzrə'),
            RCard(
              child: Column(children: [
                for (final x in r.items)
                  InkWell(
                    onTap: () => setState(() => only = str(x.biz?['id'])),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        Dot(bizColor(x.biz), size: 10),
                        const SizedBox(width: 10),
                        Expanded(child: Text(str(x.biz?['name']), style: const TextStyle(fontWeight: FontWeight.w600))),
                        Text(money(x.endCash, cur), style: TextStyle(fontWeight: FontWeight.w700, color: x.endCash < 0 ? RC.danger : RC.ink)),
                        const SizedBox(width: 8),
                        Text(x.runwayMonths == null ? '∞' : '${dec(x.runwayMonths!)} ay', style: const TextStyle(color: RC.muted, fontSize: 12.5)),
                      ]),
                    ),
                  ),
              ]),
            ),
          ],
          SectionTitle('Bu ay qalan axınlar', trailing: only == null ? null : GestureDetector(onTap: () => editBusiness(context, s.business(only)), child: const Text('Kassanı yenilə'))),
          RCard(
            padding: const EdgeInsets.all(6),
            child: Column(children: [
              if (f.flows.isEmpty) const EmptyHint('Bu ay üçün gözlənilən ödəniş yoxdur. Maaşları, müştəri ödənişlərini əlavə edin.'),
              for (final x in f.flows)
                ListTile(
                  dense: true,
                  leading: Icon(x['dir'] == 'in' ? Icons.south_west : Icons.north_east, color: x['dir'] == 'in' ? RC.ok : RC.danger, size: 20),
                  title: Text(str(x['note']).isEmpty ? (x['dir'] == 'in' ? 'Daxilolma' : 'Ödəniş') : str(x['note'])),
                  subtitle: Text([
                    dayMonthShort(DateTime.parse(str(x['date']))),
                    if (only == null) str(s.business(str(x['biz']))?['name']),
                    if (x['dir'] == 'in' && x['sure'] == false) 'təsdiqlənməyib',
                  ].join(' · ')),
                  trailing: Text('${x['dir'] == 'in' ? '+' : '−'}${money(numOf(x['amount']), cur)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => editFlow(context, x),
                ),
            ]),
          ),
        ],
      ],
    );
  }

  Widget _stat(String label, String value) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .08), borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
            const SizedBox(height: 4),
            FittedBox(child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14))),
          ]),
        ),
      );
}
