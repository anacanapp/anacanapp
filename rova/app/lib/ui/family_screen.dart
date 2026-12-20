import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../theme.dart';
import 'editors.dart';
import 'settings_screen.dart';
import 'today_screen.dart';
import 'widgets.dart';

class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.profile;
    final now = DateTime.now();
    final logs = s.list('childlogs').toList()..sort((a, b) => str(b['at']).compareTo(str(a['at'])));
    final byDay = <String, List<Item>>{};
    for (final l in logs.take(60)) {
      byDay.putIfAbsent(str(l['at']).length >= 10 ? str(l['at']).substring(0, 10) : '', () => []).add(l);
    }
    final todayLogs = byDay[ymd(now)] ?? [];
    final sleepMin = todayLogs.where((l) => l['kind'] == 'sleep').fold<double>(0, (a, l) => a + numOf(l['durationMin']));
    final meals = todayLogs.where((l) => l['kind'] == 'meal').length;
    final familyEvents = s.list('events').where((e) {
      final st = parseLocal(str(e['start']));
      return e['kind'] == 'family' && e['status'] != 'cancelled' && st != null && st.isAfter(now.subtract(const Duration(hours: 1)));
    }).toList()
      ..sort((a, b) => str(a['start']).compareTo(str(b['start'])));
    final birth = p.childBirth;

    return RPage(
      title: p.childName ?? 'Ailə',
      subtitle: birth == null ? 'Uşaq və ailə' : '${ageMonths(birth, now)} aylıq · ${dayMonth(birth)} ${birth.year}',
      back: true,
      actions: [CircleIconButton(icon: Icons.add, dark: true, tooltip: 'Qeyd əlavə et', onTap: () => editChildLog(context))],
      children: [
        if (p.childName == null)
          RCard(
            child: EmptyHint('Uşağın adını və doğum tarixini Ayarlarda əlavə etsəniz, yaşını və gününü izləyim.',
                action: 'Ayarlara keç', onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()))),
          ),
        Row(children: [
          Expanded(child: _stat('Bu gün yuxu', sleepMin == 0 ? '—' : '${dec(sleepMin / 60)} s', RC.parla)),
          const SizedBox(width: 10),
          Expanded(child: _stat('Yemək', '$meals dəfə', RC.hugg)),
          const SizedBox(width: 10),
          Expanded(child: _stat('Qeyd', '${todayLogs.length}', RC.family)),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in childKinds.entries) Pill(e.value, icon: Icons.add, onTap: () => editChildLog(context, null, e.key)),
        ]),
        const SizedBox(height: 16),
        if (familyEvents.isNotEmpty) ...[
          const SectionTitle('Qarşıdakı ailə planları'),
          RCard(padding: const EdgeInsets.all(6), child: Column(children: [for (final e in familyEvents.take(5)) EventTile(event: e, showDay: true)])),
        ],
        const SectionTitle('Gündəlik'),
        if (logs.isEmpty) const RCard(child: EmptyHint('Yuxu, yemək, həkim, ilk sözlər: hamısını burada saxlayın. Rova-ya da deyə bilərsiniz: “oğlum 1 saat yatdı”.')),
        for (final day in byDay.keys)
          RCard(
            padding: const EdgeInsets.all(6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                child: Text(day.isEmpty ? '' : relativeDay(DateTime.parse(day), now), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              for (final l in byDay[day]!)
                ListTile(
                  dense: true,
                  leading: Text(parseLocal(str(l['at'])) == null ? '' : hm(parseLocal(str(l['at']))!), style: const TextStyle(fontWeight: FontWeight.w600)),
                  title: Text(str(l['note'])),
                  subtitle: Text([childKinds[str(l['kind'])] ?? '', if (numOf(l['durationMin']) > 0) '${numOf(l['durationMin']).round()} dəq'].join(' · ')),
                  onTap: () => editChildLog(context, l),
                ),
            ]),
          ),
      ],
    );
  }

  Widget _stat(String label, String value, Color c) => RCard(
        margin: EdgeInsets.zero,
        color: RC.tint(c, .3),
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          Text(label, style: const TextStyle(color: RC.muted, fontSize: 12)),
        ]),
      );
}
