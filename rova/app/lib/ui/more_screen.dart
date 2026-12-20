import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/brief.dart';
import '../logic/dates.dart';
import '../theme.dart';
import 'biz_finance_screen.dart';
import 'editors.dart';
import 'family_screen.dart';
import 'inbox_screen.dart';
import 'people_screen.dart';
import 'settings_screen.dart';
import 'sport_screen.dart';
import 'today_screen.dart';
import 'weekly_screen.dart';
import 'widgets.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    void go(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    final pending = s.list('approvals').where((a) => a['status'] == 'pending').length;
    final requests = s.list('inbox').where((i) => i['status'] == 'new' || i['status'] == 'waiting').length;
    final entries = [
      (Icons.work_outline, 'Bizneslər', '${s.list('businesses').length} istiqamət', RC.anacan, () => go(const BusinessesScreen())),
      (Icons.inbox_outlined, 'Gələnlər', '$requests müraciət · $pending təsdiq', RC.event, () => go(const InboxScreen())),
      (Icons.people_alt_outlined, 'İnsanlar', '${s.list('people').length} nəfər', RC.hugg, () => go(const PeopleScreen())),
      (Icons.child_care_outlined, 'Ailə', s.profile.childName ?? 'Uşaq və ailə', RC.family, () => go(const FamilyScreen())),
      (Icons.fitness_center, 'İdman', 'Məşqlər və məqsəd', RC.sport, () => go(const SportScreen())),
      (Icons.trending_up, 'Biznes proqnozu', 'Kassa və pul axını', RC.atelyx, () => go(const BizFinanceScreen(back: true))),
      (Icons.insights, 'Həftəlik icmal', 'Son 7 gün', RC.parla, () => go(const WeeklyScreen())),
      (Icons.nightlight_round, 'Günün yekunu', 'Səsli yekun', RC.moda, () => showRecap(context)),
    ];
    return RPage(
      title: 'Daha çox',
      actions: [CircleIconButton(icon: Icons.settings_outlined, tooltip: 'Ayarlar', onTap: () => go(const SettingsScreen()))],
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.25,
          children: [
            for (final e in entries)
              RCard(
                margin: EdgeInsets.zero,
                color: RC.tint(e.$4, .3),
                onTap: e.$5,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Icon(e.$1),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(e.$3, style: const TextStyle(color: RC.muted, fontSize: 12.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ]),
              ),
          ],
        ),
        const SizedBox(height: 14),
        RCard(
          onTap: () => go(const SettingsScreen()),
          child: Row(children: [
            const Icon(Icons.record_voice_over_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Rova necə danışsın', style: TextStyle(fontWeight: FontWeight.w700)),
                Text('Müraciət, ton, brif saatı, qorunan vaxt', style: const TextStyle(color: RC.muted, fontSize: 13)),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      ],
    );
  }
}

class BusinessesScreen extends StatelessWidget {
  const BusinessesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = DateTime.now();
    final cur = s.profile.currency;
    return RPage(
      title: 'Bizneslər',
      subtitle: '${s.list('businesses').length} istiqamət',
      back: true,
      actions: [CircleIconButton(icon: Icons.add, dark: true, tooltip: 'Biznes əlavə et', onTap: () => editBusiness(context))],
      children: [
        if (s.list('businesses').isEmpty) RCard(child: EmptyHint('Hələ biznes yoxdur.', action: 'Biznes əlavə et', onAction: () => editBusiness(context))),
        for (final b in s.list('businesses'))
          Builder(builder: (context) {
            final id = str(b['id']);
            final open = s.list('tasks').where((t) => t['biz'] == id && t['done'] != true).toList();
            final evs = eventsOn(s, today).where((e) => e['biz'] == id).length;
            final done = s.list('tasks').where((t) => t['biz'] == id && t['done'] == true).length;
            final total = done + open.length;
            return RCard(
              color: RC.tint(bizColor(b), .3),
              onTap: () => editBusiness(context, b),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(str(b['name']), color: bizColor(b), size: 36),
                  const SizedBox(width: 10),
                  Expanded(child: Text(str(b['name']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                  Text(money(numOf(b['cash']), cur), style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
                if (str(b['focus']).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Fokus: ${str(b['focus'])}', style: const TextStyle(color: RC.muted)),
                ],
                const SizedBox(height: 8),
                Text('${open.length} açıq iş · bu gün $evs görüş', style: const TextStyle(color: RC.muted, fontSize: 13)),
                const SizedBox(height: 10),
                Bar(value: total == 0 ? 0 : done / total, color: RC.ink),
                if (open.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (final t in open.take(3)) Text('• ${str(t['title'])}', style: const TextStyle(height: 1.5)),
                ],
              ]),
            );
          }),
      ],
    );
  }
}
