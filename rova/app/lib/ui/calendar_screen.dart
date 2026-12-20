import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/brief.dart';
import '../logic/dates.dart';
import '../theme.dart';
import 'editors.dart';
import 'today_screen.dart';
import 'widgets.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime day = dayOnly(DateTime.now());
  String filter = 'all';

  DateTime get weekStart => day.subtract(Duration(days: day.weekday - 1));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.profile;
    var events = eventsOn(s, day);
    if (filter != 'all') events = events.where((e) => e['kind'] == filter).toList();
    String part(Item e) {
      final h = parseLocal(str(e['start']))?.hour ?? 0;
      return h < 12 ? 'Səhər' : (h < 17 ? 'Günorta' : 'Axşam');
    }

    final groups = <String, List<Item>>{};
    for (final e in events) {
      groups.putIfAbsent(part(e), () => []).add(e);
    }
    final dueTasks = s.list('tasks').where((t) => t['done'] != true && str(t['due']) == ymd(day)).toList();

    return RPage(
      title: weekday(day),
      subtitle: '${dayMonth(day)} ${day.year} · ${eventsOn(s, day).length} hadisə',
      onRefresh: s.sync,
      actions: [CircleIconButton(icon: Icons.add, dark: true, tooltip: 'Hadisə əlavə et', onTap: () => editEvent(context, null, day))],
      children: [
        RCard(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
          child: Column(children: [
            Row(children: [
              IconButton(tooltip: 'Əvvəlki həftə', icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => day = day.subtract(const Duration(days: 7)))),
              Expanded(
                child: Text(
                  '${dayMonthShort(weekStart)} – ${dayMonthShort(weekStart.add(const Duration(days: 6)))}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(tooltip: 'Növbəti həftə', icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => day = day.add(const Duration(days: 7)))),
            ]),
            Row(children: [
              for (var i = 0; i < 7; i++) _dayCell(s, weekStart.add(Duration(days: i))),
            ]),
          ]),
        ),
        ChoiceRow(
          options: const {'all': 'Hamısı', 'work': 'İş', 'family': 'Ailə', 'sport': 'İdman', 'personal': 'Şəxsi'},
          value: filter,
          onChanged: (v) => setState(() => filter = v),
        ),
        const SizedBox(height: 14),
        if (events.isEmpty)
          RCard(child: EmptyHint('Bu gün üçün hadisə yoxdur.', action: 'Hadisə əlavə et', onAction: () => editEvent(context, null, day))),
        for (final g in ['Səhər', 'Günorta', 'Axşam'])
          if (groups[g] != null)
            RCard(
              color: RC.tint(g == 'Səhər' ? RC.hugg : (g == 'Günorta' ? RC.atelyx : RC.parla), .18),
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text('$g · ${groups[g]!.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                for (final e in groups[g]!)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Material(color: Colors.white, borderRadius: BorderRadius.circular(18), clipBehavior: Clip.antiAlias, child: EventTile(event: e)),
                  ),
              ]),
            ),
        RCard(
          color: RC.tint(RC.family, .4),
          child: Row(children: [
            const Icon(Icons.shield_moon_outlined),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Qorunan vaxt: ailə ${p.quietFrom}–${p.quietTo}, yuxu ${p.sleepFrom}–${p.sleepTo}. Bu saatlara iş qoyulanda xəbərdarlıq edirəm.',
                  style: const TextStyle(height: 1.4)),
            ),
          ]),
        ),
        if (dueTasks.isNotEmpty) ...[
          const SectionTitle('Bu günə son tarixli işlər'),
          RCard(padding: const EdgeInsets.all(6), child: Column(children: [for (final t in dueTasks) TaskTile(task: t)])),
        ],
      ],
    );
  }

  Widget _dayCell(AppState s, DateTime d) {
    final selected = d == day;
    final today = d == dayOnly(DateTime.now());
    final n = eventsOn(s, d).length;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => day = d),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: selected ? RC.ink : Colors.transparent, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Text(weekdaysAzShort[d.weekday - 1], style: TextStyle(fontSize: 12, color: selected ? Colors.white70 : RC.muted)),
            const SizedBox(height: 4),
            Text('${d.day}',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: selected ? Colors.white : (today ? RC.parla : RC.ink))),
            const SizedBox(height: 4),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < n.clamp(0, 3); i++)
                Padding(padding: const EdgeInsets.symmetric(horizontal: 1), child: Dot(selected ? Colors.white : RC.parla, size: 4)),
              if (n == 0) const SizedBox(height: 4),
            ]),
          ]),
        ),
      ),
    );
  }
}
