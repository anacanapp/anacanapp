import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../theme.dart';
import 'editors.dart';
import 'shell.dart';
import 'widgets.dart';

/// Days until the next MM-DD birthday, or null.
int? daysToBirthday(String mmdd, DateTime now) {
  if (mmdd.length != 5) return null;
  final m = int.tryParse(mmdd.substring(0, 2)), d = int.tryParse(mmdd.substring(3));
  if (m == null || d == null || m < 1 || m > 12 || d < 1) return null;
  var next = DateTime(now.year, m, d);
  if (next.isBefore(dayOnly(now))) next = DateTime(now.year + 1, m, d);
  return next.difference(dayOnly(now)).inDays;
}

(String, Color) heat(Item p, DateTime now) {
  final last = parseLocal(str(p['lastContact']));
  if (last == null) return ('Naməlum', RC.muted);
  final days = dayOnly(now).difference(dayOnly(last)).inDays;
  if (days <= 14) return ('Aktiv', RC.ok);
  if (days <= 45) return ('Normal', RC.event);
  return ('Soyuyur', RC.danger);
}

class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});
  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  String group = 'all';
  String query = '';
  final open = <String>{};

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    var people = s.list('people').toList()..sort((a, b) => str(a['name']).compareTo(str(b['name'])));
    final soon = people
        .map((p) => (p, daysToBirthday(str(p['birthday']), now)))
        .where((x) => x.$2 != null && x.$2! <= 14)
        .toList()
      ..sort((a, b) => a.$2!.compareTo(b.$2!));
    if (group != 'all') people = people.where((p) => (str(p['group']).isEmpty ? 'other' : str(p['group'])) == group).toList();
    if (query.isNotEmpty) people = people.where((p) => '${p['name']} ${p['role']} ${p['notes']}'.toLowerCase().contains(query.toLowerCase())).toList();
    final cooling = s.list('people').where((p) => heat(p, now).$1 == 'Soyuyur').length;

    return RPage(
      title: 'İnsanlar',
      subtitle: 'Rova kimin kim olduğunu yadda saxlayır${cooling > 0 ? ' · $cooling əlaqə soyuyur' : ''}',
      back: true,
      actions: [CircleIconButton(icon: Icons.person_add_alt_1_outlined, dark: true, tooltip: 'İnsan əlavə et', onTap: () => editPerson(context))],
      children: [
        if (soon.isNotEmpty)
          RCard(
            gradient: LinearGradient(colors: [RC.tint(RC.parla, .35), RC.tint(RC.moda, .3)]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Yaxın ad günləri', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF4B3FB0))),
              const SizedBox(height: 8),
              for (final x in soon)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                  child: Row(children: [
                    SizedBox(
                      width: 52,
                      child: Text(x.$2 == 0 ? 'Bu gün' : (x.$2 == 1 ? 'Sabah' : '${x.$2} gün'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(str(x.$1['name']), style: const TextStyle(fontWeight: FontWeight.w600)),
                        if ((x.$1['notes'] as List?)?.isNotEmpty == true)
                          Text('İdeya: ${(x.$1['notes'] as List).first}', style: const TextStyle(color: RC.muted, fontSize: 12.5)),
                      ]),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(10, 36), padding: const EdgeInsets.symmetric(horizontal: 14)),
                      onPressed: () => _draft(context, s, x.$1, 'Ad günü təbriki'),
                      child: const Text('Təbrik'),
                    ),
                  ]),
                ),
            ]),
          ),
        TextField(
          onChanged: (v) => setState(() => query = v),
          decoration: const InputDecoration(hintText: 'Axtar: ad, rol, qeyd', prefixIcon: Icon(Icons.search)),
        ),
        const SizedBox(height: 10),
        ChoiceRow(options: {'all': 'Hamısı', ...peopleGroups}, value: group, onChanged: (v) => setState(() => group = v)),
        const SizedBox(height: 12),
        if (people.isEmpty) RCard(child: EmptyHint('Burada hələ heç kim yoxdur.', action: 'İnsan əlavə et', onAction: () => editPerson(context))),
        for (final p in people) _card(context, s, p, now),
      ],
    );
  }

  Widget _card(BuildContext context, AppState s, Item p, DateTime now) {
    final id = str(p['id']);
    final h = heat(p, now);
    final last = parseLocal(str(p['lastContact']));
    final notes = (p['notes'] as List? ?? []).map((e) => '$e').toList();
    final expanded = open.contains(id);
    final phone = str(p['phone']).replaceAll(RegExp(r'[^0-9+]'), '');
    final email = str(p['email']);
    return RCard(
      onTap: () => setState(() => expanded ? open.remove(id) : open.add(id)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(str(p['name'])),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(p['name']), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text([str(p['role']), if (last != null) 'son əlaqə: ${relativeDay(last, now).toLowerCase()}'].where((e) => e.isNotEmpty).join(' · '),
                  style: const TextStyle(color: RC.muted, fontSize: 12.5)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: h.$2.withValues(alpha: .14), borderRadius: BorderRadius.circular(10)),
            child: Text(h.$1, style: TextStyle(color: h.$2, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ]),
        if (str(p['nextStep']).isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('Növbəti addım: ${str(p['nextStep'])}', style: const TextStyle(height: 1.4)),
        ],
        if (expanded) ...[
          const SizedBox(height: 10),
          if (notes.isNotEmpty) ...[
            const Text('Rova yadda saxlayıb', style: TextStyle(color: RC.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            for (final n in notes) Text('• $n', style: const TextStyle(height: 1.5)),
            const SizedBox(height: 10),
          ],
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (phone.isNotEmpty) Pill('Zəng', icon: Icons.call_outlined, onTap: () => launchUrl(Uri(scheme: 'tel', path: phone))),
            if (phone.isNotEmpty)
              Pill('WhatsApp', icon: Icons.chat_outlined, onTap: () => launchUrl(Uri.parse('https://wa.me/${phone.replaceAll('+', '')}'), mode: LaunchMode.externalApplication)),
            if (email.isNotEmpty) Pill('E-poçt', icon: Icons.mail_outline, onTap: () => launchUrl(Uri(scheme: 'mailto', path: email))),
            Pill('Rova yazsın', icon: Icons.edit_outlined, onTap: () => _draft(context, s, p, null)),
            Pill('Əlaqə oldu', icon: Icons.check, onTap: () => s.upsert('people', {...p, 'lastContact': ymd(now)})),
            Pill('Redaktə', icon: Icons.tune, onTap: () => editPerson(context, p)),
          ]),
        ],
      ]),
    );
  }

  /// With AI: Rova writes the draft. Offline: an empty draft to fill in.
  Future<void> _draft(BuildContext context, AppState s, Item p, String? reason) async {
    if (s.isCloud) {
      final ask = 'Zəhmət olmasa ${str(p['name'])} üçün ${reason ?? 'qısa mesaj'} qaralaması hazırla'
          '${str(p['nextStep']).isNotEmpty ? ' (növbəti addım: ${str(p['nextStep'])})' : ''}.';
      Shell.goTo(context, 2);
      Navigator.of(context).popUntil((r) => r.isFirst);
      await s.sendChat(ask);
    } else {
      await editApproval(context, {
        'to': str(p['name']),
        'address': str(p['phone']).isNotEmpty ? str(p['phone']) : str(p['email']),
        'channel': str(p['phone']).isNotEmpty ? 'whatsapp' : 'email',
        'text': reason == 'Ad günü təbriki' ? 'Ad gününüz mübarək! Sizə can sağlığı və uğurlar arzulayıram.' : '',
        'status': 'pending',
        'createdAt': DateTime.now().toIso8601String(),
      });
    }
  }
}
