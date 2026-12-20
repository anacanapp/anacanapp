import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../theme.dart';
import 'editors.dart';
import 'today_screen.dart';
import 'widgets.dart';

class SportScreen extends StatelessWidget {
  const SportScreen({super.key});
  static const weeklyGoal = 150; // minutes, WHO guidance for adults

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final weekStart = dayOnly(now).subtract(Duration(days: now.weekday - 1));
    final done = s.list('workouts').where((w) => w['done'] != false).toList()..sort((a, b) => str(b['date']).compareTo(str(a['date'])));
    double minutesOn(DateTime d) => done.where((w) => str(w['date']) == ymd(d)).fold<double>(0, (a, w) => a + numOf(w['minutes']));
    final week = [for (var i = 0; i < 7; i++) minutesOn(weekStart.add(Duration(days: i)))];
    final total = week.fold<double>(0, (a, v) => a + v);
    var streak = 0;
    for (var d = dayOnly(now); minutesOn(d) > 0; d = d.subtract(const Duration(days: 1))) {
      streak++;
    }
    final planned = s.list('events').where((e) {
      final st = parseLocal(str(e['start']));
      return e['kind'] == 'sport' && e['status'] != 'cancelled' && st != null && st.isAfter(now);
    }).toList()
      ..sort((a, b) => str(a['start']).compareTo(str(b['start'])));

    return RPage(
      title: 'İdman',
      subtitle: 'Bu həftə ${total.round()} / $weeklyGoal dəqiqə',
      back: true,
      actions: [CircleIconButton(icon: Icons.add, dark: true, tooltip: 'Məşq yaz', onTap: () => editWorkout(context))],
      children: [
        RCard(
          gradient: LinearGradient(colors: [RC.tint(RC.sport, .4), RC.tint(RC.hugg, .3)]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('${total.round()} dəq', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
              const Spacer(),
              Text(streak > 0 ? '$streak gün ardıcıl' : 'Bu gün hələ məşq yoxdur', style: const TextStyle(color: RC.muted)),
            ]),
            const SizedBox(height: 8),
            Bar(value: total / weeklyGoal, color: RC.ink),
            const SizedBox(height: 14),
            MiniBars(values: week, labels: weekdaysAzShort, color: RC.sport, highlight: now.weekday - 1, height: 70),
          ]),
        ),
        if (planned.isNotEmpty) ...[
          const SectionTitle('Planlanmış'),
          RCard(padding: const EdgeInsets.all(6), child: Column(children: [for (final e in planned.take(5)) EventTile(event: e, showDay: true)])),
        ],
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => editEvent(context, {
                'title': 'Məşq',
                'kind': 'sport',
                'start': ymdhm(DateTime(now.year, now.month, now.day + 1, 7)),
                'end': ymdhm(DateTime(now.year, now.month, now.day + 1, 7, 30)),
                'status': 'active',
              }),
              icon: const Icon(Icons.event_available_outlined, size: 18),
              label: const Text('Təqvimə məşq qoy'),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        const SectionTitle('Son məşqlər'),
        RCard(
          padding: const EdgeInsets.all(6),
          child: Column(children: [
            if (done.isEmpty) const EmptyHint('Hələ məşq yazılmayıb. Qısa olsa da sayılır: 15 dəqiqə gəzinti də.'),
            for (final w in done.take(15))
              ListTile(
                dense: true,
                leading: const Icon(Icons.check_circle, color: RC.sport),
                title: Text(str(w['kind'])),
                subtitle: Text(relativeDay(parseLocal(str(w['date'])) ?? now, now)),
                trailing: Text('${numOf(w['minutes']).round()} dəq', style: const TextStyle(fontWeight: FontWeight.w600)),
                onTap: () => editWorkout(context, w),
              ),
          ]),
        ),
      ],
    );
  }
}
