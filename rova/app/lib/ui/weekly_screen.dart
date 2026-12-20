import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/brief.dart';
import '../logic/dates.dart';
import '../theme.dart';
import 'widgets.dart';

class WeekStats {
  WeekStats(this.days, this.eventsPerDay, this.protectedEvenings, this.workoutMin, this.tasksDone, this.spent, this.prevSpent, this.perBiz, this.childLogs);
  final List<DateTime> days;
  final List<int> eventsPerDay;
  final int protectedEvenings;
  final List<double> workoutMin;
  final int tasksDone;
  final double spent;
  final double prevSpent;
  final Map<String, int> perBiz;
  final int childLogs;
}

WeekStats weekStats(AppState s, DateTime now) {
  final p = s.profile;
  final days = [for (var i = 6; i >= 0; i--) dayOnly(now).subtract(Duration(days: i))];
  final keys = days.map(ymd).toSet();
  final from = ymd(days.first), prevFrom = ymd(days.first.subtract(const Duration(days: 7)));
  final eventsPerDay = [for (final d in days) eventsOn(s, d).length];
  var protectedEvenings = 0;
  for (final d in days) {
    final clash = eventsOn(s, d).any((e) {
      final st = parseLocal(str(e['start']));
      return e['kind'] == 'work' && st != null && inRange(st, p.quietFrom, p.quietTo);
    });
    if (!clash) protectedEvenings++;
  }
  final workouts = [
    for (final d in days)
      s.list('workouts').where((w) => w['done'] != false && str(w['date']) == ymd(d)).fold<double>(0, (a, w) => a + numOf(w['minutes'])),
  ];
  final tasksDone = s.list('tasks').where((t) => t['done'] == true && str(t['doneAt']).length >= 10 && keys.contains(str(t['doneAt']).substring(0, 10))).length;
  double spentBetween(String a, String b) => s
      .list('txns')
      .where((t) => t['income'] != true && (str(t['scope']).isEmpty || t['scope'] == 'personal') && str(t['date']).compareTo(a) >= 0 && str(t['date']).compareTo(b) < 0)
      .fold<double>(0, (x, t) => x + numOf(t['amount']));
  final tomorrow = ymd(dayOnly(now).add(const Duration(days: 1)));
  final perBiz = <String, int>{};
  for (final d in days) {
    for (final e in eventsOn(s, d).where((e) => e['biz'] != null)) {
      perBiz[str(e['biz'])] = (perBiz[str(e['biz'])] ?? 0) + 1;
    }
  }
  final childLogs = s.list('childlogs').where((l) => str(l['at']).length >= 10 && keys.contains(str(l['at']).substring(0, 10))).length;
  return WeekStats(days, eventsPerDay, protectedEvenings, workouts, tasksDone, spentBetween(from, tomorrow), spentBetween(prevFrom, from), perBiz, childLogs);
}

class WeeklyScreen extends StatelessWidget {
  const WeeklyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final w = weekStats(s, now);
    final cur = s.profile.currency;
    final workoutTotal = w.workoutMin.fold<double>(0, (a, v) => a + v);
    final events = w.eventsPerDay.fold<int>(0, (a, v) => a + v);
    final spendDelta = w.prevSpent == 0 ? null : (w.spent - w.prevSpent) / w.prevSpent * 100;
    final open = openTasks(s, upTo: now).length;
    final summary = '${s.profile.address}, son 7 gün: $events hadisə, ${w.tasksDone} iş bitdi, '
        '${w.protectedEvenings} axşam ailəyə qaldı, ${workoutTotal.round()} dəqiqə idman. '
        'Şəxsi xərc ${money(w.spent, cur)}${spendDelta == null ? '' : ', keçən həftədən ${spendDelta >= 0 ? '${spendDelta.round()}% çox' : '${(-spendDelta).round()}% az'}'}. '
        '${open > 0 ? 'Açıq qalan $open iş var; gələn həftə ilk üçünü seçək.' : 'Açıq iş qalmayıb.'}';

    return RPage(
      title: 'Həftəlik icmal',
      subtitle: '${dayMonthShort(w.days.first)} – ${dayMonthShort(w.days.last)}',
      back: true,
      children: [
        VoiceCard(id: 'weekly-${ymd(now)}', label: 'Rova · həftənin yekunu', text: summary),
        Row(children: [
          Expanded(child: _tile('${w.tasksDone}', 'iş bitdi', RC.hugg)),
          const SizedBox(width: 10),
          Expanded(child: _tile('${w.protectedEvenings}/7', 'axşam ailəyə', RC.family)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _tile('${workoutTotal.round()} dəq', 'idman', RC.sport)),
          const SizedBox(width: 10),
          Expanded(child: _tile(money(w.spent, cur), 'şəxsi xərc', RC.parla)),
        ]),
        const SizedBox(height: 14),
        RCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Gündəlik yük', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Hər gün neçə hadisə olub', style: TextStyle(color: RC.muted, fontSize: 12.5)),
            const SizedBox(height: 12),
            MiniBars(values: w.eventsPerDay.map((e) => e.toDouble()).toList(), labels: w.days.map((d) => weekdaysAzShort[d.weekday - 1]).toList(), color: RC.anacan),
          ]),
        ),
        if (w.perBiz.isNotEmpty)
          RCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Vaxt hara getdi', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              for (final e in (w.perBiz.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    SizedBox(width: 110, child: Text(str(s.business(e.key)?['name']), overflow: TextOverflow.ellipsis)),
                    Expanded(child: Bar(value: e.value / w.perBiz.values.reduce((a, b) => a > b ? a : b), color: bizColor(s.business(e.key)), height: 10)),
                    const SizedBox(width: 8),
                    Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
            ]),
          ),
        if (s.profile.childName != null)
          RCard(
            color: RC.tint(RC.family, .35),
            child: Text('${s.profile.childName} üçün bu həftə ${w.childLogs} qeyd yazıldı.', style: const TextStyle(height: 1.4)),
          ),
      ],
    );
  }

  Widget _tile(String value, String label, Color c) => RCard(
        margin: EdgeInsets.zero,
        color: RC.tint(c, .3),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(child: Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700))),
          Text(label, style: const TextStyle(color: RC.muted)),
        ]),
      );
}
