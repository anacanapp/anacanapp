import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/brief.dart';
import '../logic/dates.dart';
import '../theme.dart';
import 'editors.dart';
import 'family_screen.dart';
import 'inbox_screen.dart';
import 'people_screen.dart';
import 'shell.dart';
import 'weekly_screen.dart';
import 'widgets.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final p = s.profile;
    final events = eventsOn(s, now);
    final upcoming = events.where((e) => (parseLocal(str(e['end'])) ?? parseLocal(str(e['start']))!).isAfter(now)).toList();
    final next = upcoming.isEmpty ? null : upcoming.first;
    final tasks = openTasks(s, upTo: now);
    final approvals = s.list('approvals').where((a) => a['status'] == 'pending').length;
    final requests = s.list('inbox').where((i) => i['status'] == 'new' || i['status'] == 'waiting').length;
    final work = events.where((e) => e['kind'] == 'work').length;
    final familyMin = minutesOf(p.quietTo) - minutesOf(p.quietFrom);

    return RPage(
      title: 'Bu gün',
      subtitle: '${dayMonth(now)} · $work görüş${familyMin > 0 ? ' · ${dec(familyMin / 60)} saat ailə vaxtı' : ''}',
      onRefresh: s.sync,
      actions: [
        CircleIconButton(
          icon: Icons.notifications_none_rounded,
          badge: approvals + requests,
          tooltip: 'Gələnlər',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InboxScreen())),
        ),
      ],
      children: [
        Text('${greeting(now)}, ${p.address}', style: const TextStyle(color: RC.muted, fontSize: 14)),
        const SizedBox(height: 12),
        const SyncNote(),
        if (next != null) _NextCard(event: next, now: now) else _FreeCard(onAdd: () => editEvent(context)),
        VoiceCard(id: 'brief-${ymd(now)}', label: 'Rova · səhər brifi', trailing: p.briefTime, text: morningBrief(s, now)),
        if (approvals + requests > 0)
          RCard(
            color: RC.ink,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InboxScreen())),
            child: Row(children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: RC.danger, shape: BoxShape.circle),
                child: Text('${approvals + requests}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Sizi gözləyir', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  Text(
                    [if (approvals > 0) '$approvals qaralama təsdiq gözləyir', if (requests > 0) '$requests müraciət'].join(' · '),
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ]),
              ),
              const Icon(Icons.arrow_forward, color: Colors.white),
            ]),
          ),
        const SizedBox(height: 6),
        SectionTitle('Əsas işlər', trailing: Text('${s.list('tasks').where((t) => t['done'] == true && str(t['doneAt']).startsWith(ymd(now))).length} bitdi')),
        RCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(children: [
            if (tasks.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Bu gün üçün açıq iş yoxdur.', style: TextStyle(color: RC.muted))),
            for (final t in tasks.take(6)) TaskTile(task: t),
            TextButton.icon(onPressed: () => editTask(context), icon: const Icon(Icons.add, size: 18), label: const Text('Tapşırıq əlavə et')),
          ]),
        ),
        const SizedBox(height: 6),
        SectionTitle('Gün planı', trailing: GestureDetector(onTap: () => Shell.goTo(context, 1), child: const Text('Təqvim →'))),
        RCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(children: [
            if (events.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Bu gün hadisə yoxdur.', style: TextStyle(color: RC.muted))),
            for (final e in events) EventTile(event: e),
          ]),
        ),
        if (p.childName != null) ...[const SizedBox(height: 6), const ChildSummaryCard()],
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.9,
          children: [
            _Tile('Həftəlik icmal', Icons.insights, RC.ink, () => _push(context, const WeeklyScreen()), dark: true),
            _Tile('Günün yekunu', Icons.nightlight_round, RC.tint(RC.parla, .45), () => showRecap(context)),
            _Tile('İnsanlar', Icons.people_alt_outlined, RC.tint(RC.hugg, .4), () => _push(context, const PeopleScreen())),
            _Tile('Rova-ya yaz', Icons.chat_bubble_outline, RC.tint(RC.event, .45), () => Shell.goTo(context, 2)),
          ],
        ),
      ],
    );
  }

  static void _push(BuildContext c, Widget w) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => w));
}

void showRecap(BuildContext context) {
  final s = context.read<AppState>();
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    backgroundColor: RC.sheet,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => ChangeNotifierProvider.value(
      value: s,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Günün yekunu', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          VoiceCard(id: 'recap', label: 'Rova · səsli yekun', text: eveningRecap(s, DateTime.now())),
        ]),
      ),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.icon, this.color, this.onTap, {this.dark = false});
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool dark;
  @override
  Widget build(BuildContext context) => RCard(
        margin: EdgeInsets.zero,
        color: color,
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Icon(icon, size: 20, color: dark ? Colors.white : RC.ink),
          Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: dark ? Colors.white : RC.ink)),
        ]),
      );
}

class _NextCard extends StatelessWidget {
  const _NextCard({required this.event, required this.now});
  final Item event;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final start = parseLocal(str(event['start']))!;
    final biz = s.business(str(event['biz']));
    final loc = str(event['location']);
    final link = Uri.tryParse(loc);
    final isLink = link != null && (link.scheme == 'https' || link.scheme == 'http');
    return RCard(
      gradient: LinearGradient(colors: [Colors.white, RC.tint(biz == null ? RC.parla : bizColor(biz), .25)]),
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${hm(start)} · ${inTime(start, now)}', style: const TextStyle(color: RC.muted, fontSize: 13)),
        const SizedBox(height: 6),
        Text(str(event['title']), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -.4)),
        const SizedBox(height: 4),
        Text([if (biz != null) str(biz['name']), if (loc.isNotEmpty && !isLink) loc, if (isLink) 'onlayn'].join(' · '), style: const TextStyle(color: RC.muted)),
        const SizedBox(height: 14),
        Row(children: [
          FilledButton(onPressed: () => showEventBrief(context, event), child: const Text('Brifi aç')),
          const SizedBox(width: 8),
          if (isLink) OutlinedButton(onPressed: () => launchUrl(link, mode: LaunchMode.externalApplication), child: const Text('Qoşul')),
        ]),
      ]),
    );
  }
}

class _FreeCard extends StatelessWidget {
  const _FreeCard({required this.onAdd});
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) => RCard(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Bu gün üçün başqa görüş yoxdur', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          const Text('Boş vaxtı özünüzə və ailənizə saxlaya bilərsiniz.', style: TextStyle(color: RC.muted)),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: onAdd, icon: const Icon(Icons.add, size: 18), label: const Text('Hadisə əlavə et')),
        ]),
      );
}

class TaskTile extends StatelessWidget {
  const TaskTile({super.key, required this.task});
  final Item task;
  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final done = task['done'] == true;
    final biz = s.business(str(task['biz']));
    final due = parseLocal(str(task['due']));
    final overdue = !done && due != null && dayOnly(due).isBefore(dayOnly(DateTime.now()));
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Checkbox(
        value: done,
        shape: const CircleBorder(),
        activeColor: RC.ink,
        onChanged: (v) async {
          await s.upsert('tasks', {...task, 'done': v == true, 'doneAt': v == true ? DateTime.now().toIso8601String() : null});
          if (v == true && context.mounted) {
            toast(context, 'Bitdi: ${str(task['title'])}', onUndo: () => s.upsert('tasks', {...task, 'done': false, 'doneAt': null}));
          }
        },
      ),
      title: Text(
        str(task['title']),
        style: TextStyle(decoration: done ? TextDecoration.lineThrough : null, fontWeight: numOf(task['priority'] ?? 2) <= 1 ? FontWeight.w700 : FontWeight.w500),
      ),
      subtitle: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (biz != null) BizTag(biz),
        if (due != null) Text(overdue ? 'gecikir · ${dayMonthShort(due)}' : relativeDay(due, DateTime.now()), style: TextStyle(fontSize: 12, color: overdue ? RC.danger : RC.muted)),
      ]),
      onTap: () => editTask(context, task),
    );
  }
}

class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event, this.showDay = false});
  final Item event;
  final bool showDay;
  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final start = parseLocal(str(event['start']));
    final end = parseLocal(str(event['end']));
    final biz = s.business(str(event['biz']));
    final color = switch (str(event['kind'])) {
      'family' => RC.family,
      'sport' => RC.sport,
      'personal' => RC.event,
      _ => biz == null ? RC.parla : bizColor(biz),
    };
    final p = s.profile;
    final inQuiet = event['kind'] == 'work' && start != null && (inRange(start, p.quietFrom, p.quietTo) || inRange(start, p.sleepFrom, p.sleepTo));
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      leading: SizedBox(
        width: 50,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(start == null ? '' : hm(start), style: const TextStyle(fontWeight: FontWeight.w700)),
            if (end != null) Text(hm(end), style: const TextStyle(fontSize: 11, color: RC.muted)),
          ]),
        ),
      ),
      title: Row(children: [
        Dot(color),
        const SizedBox(width: 8),
        Expanded(child: Text(str(event['title']), style: const TextStyle(fontWeight: FontWeight.w600))),
      ]),
      subtitle: Text(
        [
          if (showDay && start != null) relativeDay(start, DateTime.now()),
          if (biz != null) str(biz['name']),
          if (str(event['location']).isNotEmpty) str(event['location']),
          if (inQuiet) '⚠ qorunan vaxta düşür',
        ].join(' · '),
        style: TextStyle(fontSize: 12.5, color: inQuiet ? RC.danger : RC.muted),
      ),
      onTap: () => showEventBrief(context, event),
    );
  }
}

/// Event details with Rova's brief: notes, the people involved and related tasks.
void showEventBrief(BuildContext context, Item event) {
  final s = context.read<AppState>();
  final start = parseLocal(str(event['start']));
  final title = str(event['title']).toLowerCase();
  final people = s.list('people').where((p) {
    final n = str(p['name']).toLowerCase();
    return n.isNotEmpty && (title.contains(n) || str(event['note']).toLowerCase().contains(n) || (str(p['role']).isNotEmpty && title.contains(str(p['role']).toLowerCase())));
  }).toList();
  final related = s.list('tasks').where((t) => t['done'] != true && t['biz'] != null && t['biz'] == event['biz']).toList();
  final loc = str(event['location']);
  final link = Uri.tryParse(loc);
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: RC.sheet,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (c) => ChangeNotifierProvider.value(
      value: s,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .7,
        maxChildSize: .95,
        builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 18, 20, 32), children: [
          Text(start == null ? '' : '${relativeDay(start, DateTime.now())} · ${hm(start)}', style: const TextStyle(color: RC.muted)),
          const SizedBox(height: 4),
          Text(str(event['title']), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
          if (loc.isNotEmpty) Text(loc, style: const TextStyle(color: RC.muted)),
          const SizedBox(height: 16),
          if (str(event['note']).isNotEmpty)
            RCard(color: RC.tint(RC.parla, .25), child: Text(str(event['note']), style: const TextStyle(height: 1.4))),
          if (people.isNotEmpty) ...[
            const SectionTitle('Kimlə'),
            for (final p in people)
              RCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Avatar(str(p['name'])), const SizedBox(width: 10), Expanded(child: Text(str(p['name']), style: const TextStyle(fontWeight: FontWeight.w700)))]),
                  const SizedBox(height: 8),
                  for (final n in (p['notes'] as List? ?? []).take(3)) Text('• $n', style: const TextStyle(height: 1.5)),
                  if (str(p['nextStep']).isNotEmpty) Text('Növbəti addım: ${str(p['nextStep'])}', style: const TextStyle(color: RC.muted, height: 1.5)),
                ]),
              ),
          ],
          if (related.isNotEmpty) ...[
            const SectionTitle('Bu işlə bağlı açıq tapşırıqlar'),
            RCard(padding: const EdgeInsets.all(6), child: Column(children: [for (final t in related.take(5)) TaskTile(task: t)])),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (link != null && (link.scheme == 'https' || link.scheme == 'http'))
              FilledButton(onPressed: () => launchUrl(link, mode: LaunchMode.externalApplication), child: const Text('Qoşul')),
            OutlinedButton(
              onPressed: () {
                Navigator.pop(c);
                editEvent(context, event);
              },
              child: const Text('Redaktə'),
            ),
            OutlinedButton(
              onPressed: () async {
                Navigator.pop(c);
                await s.upsert('events', {...event, 'status': 'cancelled'});
                if (context.mounted) {
                  toast(context, 'Ləğv edildi', onUndo: () => s.upsert('events', {...event, 'status': 'active'}));
                }
              },
              child: const Text('Ləğv et'),
            ),
          ]),
        ]),
      ),
    ),
  );
}

class ChildSummaryCard extends StatelessWidget {
  const ChildSummaryCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.profile;
    final birth = p.childBirth;
    final logs = s.list('childlogs').toList()..sort((a, b) => str(b['at']).compareTo(str(a['at'])));
    final last = logs.isEmpty ? null : logs.first;
    final lastAt = last == null ? null : parseLocal(str(last['at']));
    return RCard(
      color: RC.tint(RC.family, .45),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FamilyScreen())),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(p.childName!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          if (birth != null) Text(' · ${ageMonths(birth, DateTime.now())} aylıq', style: const TextStyle(color: RC.muted)),
          const Spacer(),
          const Icon(Icons.chevron_right),
        ]),
        const SizedBox(height: 6),
        Text(
          last == null ? 'Hələ qeyd yoxdur.' : 'Son qeyd: ${childKinds[str(last['kind'])] ?? ''} · ${str(last['note'])}${lastAt == null ? '' : ' · ${relativeDay(lastAt, DateTime.now()).toLowerCase()} ${hm(lastAt)}'}',
          style: const TextStyle(color: RC.ink, height: 1.4),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          for (final k in const ['sleep', 'meal', 'note'])
            Pill(childKinds[k]!, dense: true, icon: Icons.add, onTap: () => editChildLog(context, null, k)),
        ]),
      ]),
    );
  }
}
