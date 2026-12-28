import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/notifier.dart';
import '../logic/voice.dart';
import '../theme.dart';
import 'editors.dart';
import 'integrations_screen.dart';
import 'widgets.dart';

String _connectedSummary(AppState s) {
  if (!s.isCloud) return 'Hesabla daxil olanda qoşmaq olar';
  final names = [
    if (s.connected('google').isNotEmpty) 'Gmail',
    if (s.connected('whatsapp').isNotEmpty) 'WhatsApp',
    if (s.connected('instagram').isNotEmpty) 'Instagram',
  ];
  return names.isEmpty ? 'Heç biri qoşulmayıb' : 'Qoşulub: ${names.join(', ')}';
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = s.profile;

    Future<void> time(String key, String label) async {
      final cur = str(p.data[key]);
      final t = await showTimePicker(
        context: context,
        helpText: label,
        initialTime: TimeOfDay(hour: minutesOf(cur) ~/ 60, minute: minutesOf(cur) % 60),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
      );
      if (t != null) {
        await s.saveProfile(p.copyWith({key: '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'}));
      }
    }

    Widget row(String label, String value, VoidCallback onTap) => ListTile(
          title: Text(label),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(value, style: const TextStyle(color: RC.muted)),
            const Icon(Icons.chevron_right),
          ]),
          onTap: onTap,
        );

    final sample = p.formal
        ? '${greeting(DateTime.now())}, ${p.address}. Bu gün 3 görüşünüz var, ilki 10:00-da.'
        : '${greeting(DateTime.now())}, ${p.address}. Bu gün 3 görüşün var, ilki 10:00-da.';

    return RPage(
      title: 'Ayarlar',
      back: true,
      children: [
        const SectionTitle('Rova necə danışsın'),
        RCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            row('Ad', p.name, () async {
              final r = await editSheet(context, title: 'Ad və müraciət', fields: const [
                F('name', 'Adınız', FK.text, required: true),
                F('address', 'Rova sizə belə müraciət etsin', FK.text, hint: 'məsələn: Türkan xanım'),
              ], initial: {'name': p.name, 'address': str(p.data['address'])});
              if (r != null) await s.saveProfile(p.copyWith({'name': r['name'], 'address': r['address'] ?? r['name']}));
            }),
            row('Müraciət', p.address, () async {
              final r = await editSheet(context, title: 'Müraciət', fields: const [F('address', 'Rova sizə belə müraciət etsin', FK.text, required: true)], initial: {'address': p.address});
              if (r != null) await s.saveProfile(p.copyWith({'address': r['address']}));
            }),
            SwitchListTile.adaptive(
              title: const Text('Rəsmi ton (“siz”)'),
              value: p.formal,
              onChanged: (v) => s.saveProfile(p.copyWith({'tone': v ? 'siz' : 'sən'})),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(children: [
                Expanded(child: Text('“$sample”', style: const TextStyle(color: RC.muted, fontStyle: FontStyle.italic))),
                IconButton(tooltip: 'Dinlə', icon: const Icon(Icons.volume_up_outlined), onPressed: () => context.read<Voice>().toggleSpeak('sample', sample)),
              ]),
            ),
          ]),
        ),
        const SectionTitle('Gün ritmi'),
        RCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            row('Səhər brifi', p.briefTime, () => time('briefTime', 'Səhər brifi')),
            row('Günün yekunu', p.recapTime, () => time('recapTime', 'Günün yekunu')),
            row('Ailə vaxtı başlayır', p.quietFrom, () => time('quietFrom', 'Ailə vaxtı başlayır')),
            row('Ailə vaxtı bitir', p.quietTo, () => time('quietTo', 'Ailə vaxtı bitir')),
            row('Yuxu başlayır', p.sleepFrom, () => time('sleepFrom', 'Yuxu başlayır')),
            row('Yuxu bitir', p.sleepTo, () => time('sleepTo', 'Yuxu bitir')),
          ]),
        ),
        const SectionTitle('Ailə və maliyyə'),
        RCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            row('Uşaq', p.childName ?? 'əlavə et', () async {
              final r = await editSheet(context, title: 'Uşaq', fields: const [
                F('childName', 'Ad', FK.text),
                F('childBirth', 'Doğum tarixi', FK.date),
              ], initial: {'childName': p.childName, 'childBirth': str(p.data['childBirth'])});
              if (r != null) {
                final next = p.copyWith({'childName': r['childName'], 'childBirth': r['childBirth']});
                next.data.removeWhere((_, v) => v == null);
                await s.saveProfile(next);
              }
            }),
            row('Aylıq büdcə', p.budget > 0 ? money(p.budget, p.currency) : 'yoxdur', () async {
              final r = await editSheet(context, title: 'Aylıq büdcə', fields: const [F('budget', 'Şəxsi büdcə', FK.number, required: true)], initial: {'budget': p.budget});
              if (r != null) await s.saveProfile(p.copyWith({'budget': numOf(r['budget'])}));
            }),
            row('Valyuta', p.currency, () async {
              final r = await editSheet(context, title: 'Valyuta', fields: const [
                F('currency', 'Valyuta', FK.choice, options: {'AZN': '₼ AZN', 'USD': r'$ USD', 'EUR': '€ EUR', 'TRY': '₺ TRY', 'GBP': '£ GBP'}),
              ], initial: {'currency': p.currency});
              if (r != null) await s.saveProfile(p.copyWith({'currency': r['currency']}));
            }),
          ]),
        ),
        const SectionTitle('Bildirişlər'),
        RCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            ListTile(
              title: const Text('İcazə ver'),
              subtitle: const Text('Görüş, ödəniş, ad günü, səhər brifi, axşam yekunu'),
              trailing: const Icon(Icons.notifications_active_outlined),
              onTap: () async {
                final ok = await Notifier.instance.requestPermission();
                await Notifier.instance.reschedule(s);
                if (context.mounted) toast(context, ok ? 'Bildirişlər açıqdır.' : 'İcazə yoxdur. Telefonun Ayarlarından açın.');
              },
            ),
            ListTile(
              title: const Text('Sınaq bildirişi'),
              trailing: const Icon(Icons.send_outlined),
              onTap: () => Notifier.instance.showNow('Rova', '${p.address}, bildirişlər işləyir.'),
            ),
            ListTile(
              title: const Text('Planlanmış xatırlatmalar'),
              trailing: Text('${Notifier.instance.plan(s, DateTime.now()).length}', style: const TextStyle(color: RC.muted)),
              onTap: () => _showPlan(context, s),
            ),
          ]),
        ),
        const SectionTitle('Bağlı hesablar'),
        RCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: ListTile(
            leading: const Icon(Icons.link),
            title: const Text('Gmail, WhatsApp, Instagram'),
            subtitle: Text(_connectedSummary(s)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const IntegrationsScreen())),
          ),
        ),
        const SectionTitle('Hesab'),
        RCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            ListTile(
              title: Text(s.isCloud ? s.email : 'Hesabsız rejim'),
              subtitle: Text(s.isCloud
                  ? (s.lastSync == null ? 'Sinxronlaşır…' : 'Son sinxron: ${hm(s.lastSync!)}')
                  : 'Məlumatlar yalnız bu telefonda saxlanır${Config.cloudConfigured ? '' : ' · server qoşulmayıb'}'),
              trailing: s.isCloud ? IconButton(tooltip: 'Yenilə', icon: const Icon(Icons.sync), onPressed: s.sync) : null,
            ),
            ListTile(
              title: const Text('Nümunə məlumat əlavə et'),
              subtitle: const Text('Sınamaq üçün görüşlər, xərclər, insanlar'),
              onTap: () async {
                if (await confirm(context, 'Nümunə məlumat?', 'Mövcud məlumatlarınıza nümunə qeydlər əlavə olunacaq.', ok: 'Əlavə et')) {
                  await s.loadSamples();
                  if (context.mounted) toast(context, 'Nümunə məlumat əlavə edildi.');
                }
              },
            ),
            ListTile(
              title: Text(s.isCloud ? 'Çıxış' : 'Başlanğıca qayıt'),
              onTap: () async {
                if (await confirm(context, s.isCloud ? 'Çıxış edilsin?' : 'Başlanğıca qayıdılsın?',
                    s.isCloud ? 'Məlumatlarınız hesabınızda qalır.' : 'Bu telefondakı məlumatlar silinəcək.')) {
                  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                  await s.signOut();
                }
              },
            ),
            ListTile(
              title: const Text('Hesabı və bütün məlumatları sil', style: TextStyle(color: RC.danger)),
              onTap: () async {
                if (await confirm(context, 'Hesab silinsin?', 'Hesabınız və bütün məlumatlarınız birdəfəlik silinəcək. Bunu geri qaytarmaq olmur.', ok: 'Birdəfəlik sil', danger: true)) {
                  try {
                    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                    await s.deleteAccount();
                  } catch (_) {
                    if (context.mounted) toast(context, 'Silmək alınmadı. İnterneti yoxlayıb yenidən cəhd edin.');
                  }
                }
              },
            ),
          ]),
        ),
        const SizedBox(height: 8),
        const Text(
          'Rova heç kimə sizin adınızdan özü mesaj göndərmir: hər mesaj sizin təsdiqinizlə öz tətbiqinizdə açılır. '
          'AI söhbətində yazdıqlarınız cavab hazırlamaq üçün Anthropic-in Claude modelinə göndərilir.',
          style: TextStyle(color: RC.muted, fontSize: 12.5, height: 1.45),
        ),
      ],
    );
  }

  void _showPlan(BuildContext context, AppState s) {
    final plan = Notifier.instance.plan(s, DateTime.now());
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: RC.sheet,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .7,
        builder: (_, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 18, 20, 30), children: [
          const Text('Planlanmış xatırlatmalar', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (plan.isEmpty) const Text('Hələ xatırlatma yoxdur.', style: TextStyle(color: RC.muted)),
          for (final x in plan)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(x.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(x.body),
              trailing: Text('${relativeDay(x.when, DateTime.now())}\n${hm(x.when)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: RC.muted)),
            ),
        ]),
      ),
    );
  }
}
