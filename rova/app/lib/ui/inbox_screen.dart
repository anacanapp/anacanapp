import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../theme.dart';
import 'editors.dart';
import 'integrations_screen.dart';
import 'shell.dart';
import 'widgets.dart';

/// Opens the right app with the message filled in. The user presses send there.
Future<bool> openDraft(Item a) async {
  final text = str(a['text']);
  final address = str(a['address']);
  Uri uri;
  switch (str(a['channel'])) {
    case 'email':
      uri = Uri(scheme: 'mailto', path: address, query: _query({'subject': str(a['subject']), 'body': text}));
    case 'sms':
      uri = Uri(scheme: 'sms', path: address.replaceAll(RegExp(r'[^0-9+]'), ''), query: _query({'body': text}));
    default:
      final phone = address.replaceAll(RegExp(r'[^0-9]'), '');
      uri = Uri.parse('https://wa.me/${phone.isEmpty ? '' : phone}?text=${Uri.encodeComponent(text)}');
  }
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

String _query(Map<String, String> m) =>
    m.entries.where((e) => e.value.isNotEmpty).map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  String tab = 'approvals';

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final approvals = s.list('approvals').where((a) => a['status'] == 'pending').toList()
      ..sort((a, b) => str(b['createdAt']).compareTo(str(a['createdAt'])));
    final requests = s.list('inbox').where((i) => i['status'] == 'new' || i['status'] == 'waiting').toList()
      ..sort((a, b) {
        final p = (b['priority'] == 'high' ? 1 : 0) - (a['priority'] == 'high' ? 1 : 0);
        return p != 0 ? p : str(b['receivedAt']).compareTo(str(a['receivedAt']));
      });
    final handled = s.list('inbox').where((i) => const ['accepted', 'declined', 'delegated', 'replied'].contains(i['status'])).length;
    final anyConnected = s.connected('google').isNotEmpty || s.connected('whatsapp').isNotEmpty || s.connected('instagram').isNotEmpty;
    return RPage(
      title: 'Gələnlər',
      subtitle: '${approvals.length} təsdiq · ${requests.length} müraciət',
      back: true,
      onRefresh: s.isCloud ? () async {
        await s.sync();
        if (anyConnected) unawaited(s.refreshMessages());
      } : null,
      actions: [
        CircleIconButton(
          icon: Icons.add,
          dark: true,
          tooltip: 'Əlavə et',
          onTap: () => tab == 'approvals' ? editApproval(context) : editInbox(context),
        ),
      ],
      children: [
        ChoiceRow(
          options: {'approvals': 'Təsdiq gözləyir (${approvals.length})', 'requests': 'Müraciətlər (${requests.length})'},
          value: tab,
          onChanged: (v) => setState(() => tab = v),
        ),
        const SizedBox(height: 14),
        if (tab == 'approvals') ...[
          RCard(
            color: RC.ink,
            child: const Row(children: [
              RovaMark(color: Colors.white),
              SizedBox(width: 10),
              Expanded(
                child: Text('Rova heç kimə özü yazmır. Qaralama yalnız siz “Göndər” basanda gedir: qoşulmuş Gmail/WhatsApp Business-dən birbaşa, qalanları telefonunuzdakı tətbiqdə açılır.',
                    style: TextStyle(color: Colors.white, height: 1.4)),
              ),
            ]),
          ),
          if (approvals.isEmpty) const RCard(child: EmptyHint('Təsdiq gözləyən qaralama yoxdur.')),
          for (final a in approvals) _approval(context, s, a),
        ] else ...[
          if (s.isCloud && !anyConnected)
            RCard(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const IntegrationsScreen())),
              child: const Row(children: [
                Icon(Icons.link),
                SizedBox(width: 10),
                Expanded(child: Text('Gmail və WhatsApp Business-i qoşun: yeni müraciətlər buraya özü düşsün.', style: TextStyle(height: 1.4))),
                Icon(Icons.chevron_right),
              ]),
            ),
          if (requests.isEmpty) RCard(child: EmptyHint('Yeni müraciət yoxdur${handled > 0 ? ' · $handled cavablandırılıb' : ''}.', action: 'Müraciət əlavə et', onAction: () => editInbox(context))),
          for (final r in requests) _request(context, s, r),
        ],
      ],
    );
  }

  Widget _approval(BuildContext context, AppState s, Item a) => RCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('${str(a['to'])} · ${channels[str(a['channel'])] ?? str(a['channel'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            IconButton(tooltip: 'Redaktə', icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => editApproval(context, a)),
          ]),
          if (str(a['context']).isNotEmpty) Text(str(a['context']), style: const TextStyle(color: RC.muted, fontSize: 12.5)),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: RC.sheet, borderRadius: BorderRadius.circular(16)),
            child: SelectableText(str(a['text']), style: const TextStyle(height: 1.45)),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(
              onPressed: () => _send(context, s, a),
              child: Text(_direct(s, a) ? 'Göndər' : 'Tətbiqdə aç'),
            ),
            OutlinedButton(
              onPressed: () async {
                await s.upsert('approvals', {...a, 'status': 'dismissed'});
                if (context.mounted) toast(context, 'Qaralama bağlandı', onUndo: () => s.upsert('approvals', a));
              },
              child: const Text('Lazım deyil'),
            ),
          ]),
        ]),
      );

  /// True when the draft can go out from a connected account instead of the phone's own app.
  bool _direct(AppState s, Item a) {
    final ch = str(a['channel']);
    if (!s.isCloud || !s.canSendVia(ch)) return false;
    if (ch == 'instagram') return str(a['replyTo']).isNotEmpty;
    return str(a['replyTo']).isNotEmpty || str(a['address']).isNotEmpty;
  }

  Future<void> _openInApp(BuildContext context, AppState s, Item a) async {
    final ok = await openDraft(a);
    if (!context.mounted) return;
    if (ok) {
      await s.upsert('approvals', {...a, 'status': 'sent', 'sentAt': DateTime.now().toIso8601String()});
      if (context.mounted) toast(context, 'Mesaj tətbiqdə açıldı. Göndərməyi orada təsdiqləyin.');
    } else {
      toast(context, 'Tətbiq açılmadı. Mətni kopyalayıb özünüz göndərin.');
    }
  }

  Future<void> _send(BuildContext context, AppState s, Item a) async {
    if (!_direct(s, a)) return _openInApp(context, s, a);
    final via = switch (str(a['channel'])) { 'email' => 'Gmail', 'instagram' => 'Instagram', _ => 'WhatsApp Business' };
    final to = str(a['to']).isEmpty ? str(a['address']) : str(a['to']);
    if (!await confirm(context, 'Göndərilsin?', 'Mesaj $via hesabınızdan $to üçün indi göndəriləcək.', ok: 'Göndər')) return;
    if (!context.mounted) return;
    final err = await s.sendApproval(a);
    if (!context.mounted) return;
    if (err == null) {
      toast(context, '$via ilə göndərildi');
    } else if (err == 'window_closed' && str(a['channel']) == 'whatsapp') {
      if (await confirm(context, '24 saat keçib', '${integrationMessage(err)} WhatsApp-da açılsın?', ok: 'WhatsApp-da aç')) {
        if (context.mounted) await _openInApp(context, s, a);
      }
    } else {
      toast(context, integrationMessage(err));
    }
  }

  void _showOriginal(BuildContext context, Item r) => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .75),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), shrinkWrap: true, children: [
              Text(str(r['originalSubject']).isEmpty ? str(r['subject']) : str(r['originalSubject']),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('${str(r['from'])} · ${str(r['fromAddress'])}', style: const TextStyle(color: RC.muted)),
              const SizedBox(height: 12),
              if (str(r['body']).isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: RC.sheet, borderRadius: BorderRadius.circular(14)),
                  child: Text('Rova: ${str(r['body'])}', style: const TextStyle(height: 1.4)),
                ),
              const SizedBox(height: 12),
              SelectableText(str(r['original']), style: const TextStyle(height: 1.5)),
            ]),
          ),
        ),
      );

  Widget _request(BuildContext context, AppState s, Item r) {
    final biz = s.business(str(r['biz']));
    final at = parseLocal(str(r['receivedAt']));
    final due = parseLocal(str(r['dueReply']));
    Future<void> set(String status, String msg) async {
      await s.upsert('inbox', {...r, 'status': status});
      if (context.mounted) toast(context, msg, onUndo: () => s.upsert('inbox', r));
    }

    final external = str(r['source']).isNotEmpty;
    return RCard(
      onTap: () => external ? _showOriginal(context, r) : editInbox(context, r),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (r['priority'] == 'high') ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: RC.ink, borderRadius: BorderRadius.circular(10)),
              child: const Text('Vacib', style: TextStyle(fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 6),
          ],
          if (biz != null) Flexible(child: BizTag(biz)),
          if (r['status'] == 'waiting') ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: RC.tint(RC.danger, .15), borderRadius: BorderRadius.circular(10)),
              child: const Text('Cavab gözləyir', style: TextStyle(fontSize: 11.5, color: RC.danger, fontWeight: FontWeight.w600)),
            ),
          ],
          const Spacer(),
          Text('${channels[str(r['channel'])] ?? ''}${at == null ? '' : ' · ${relativeDay(at, DateTime.now()).toLowerCase()}'}',
              style: const TextStyle(color: RC.muted, fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        Text(str(r['subject']), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        Text('${str(r['from'])}${str(r['body']).isEmpty ? '' : ': ${str(r['body'])}'}', style: const TextStyle(color: RC.muted, height: 1.4)),
        if (due != null) Text('Cavab son tarixi: ${relativeDay(due, DateTime.now())}', style: const TextStyle(color: RC.danger, fontSize: 12.5)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Pill('Qəbul', selected: true, onTap: () => set('accepted', 'Qəbul edildi')),
          Pill('Ötür', onTap: () => set('delegated', 'Ötürüldü')),
          Pill('Rədd', onTap: () => set('declined', 'Rədd edildi')),
          Pill('Cavab yazdır', icon: Icons.edit_outlined, onTap: () async {
            if (s.isCloud) {
              Shell.goTo(context, 2);
              Navigator.of(context).popUntil((route) => route.isFirst);
              await s.sendChat('${str(r['from'])} müraciətinə (${str(r['subject'])}, id ${r['id']}) nəzakətli cavab qaralaması hazırla.');
            } else {
              await editApproval(context, {
                'to': str(r['from']),
                'channel': str(r['channel']) == 'email' ? 'email' : 'whatsapp',
                'subject': 'Re: ${str(r['subject'])}',
                'text': '',
                'status': 'pending',
                if (str(r['fromAddress']).isNotEmpty) 'address': str(r['fromAddress']),
                if (external) 'replyTo': r['id'],
              });
            }
          }),
        ]),
      ]),
    );
  }
}
