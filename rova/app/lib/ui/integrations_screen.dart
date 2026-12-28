import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../theme.dart';
import 'widgets.dart';

/// Human text for the error codes the integration endpoints return.
String integrationMessage(String code) => switch (code) {
      'offline' => 'İnternet yoxdur. Bir az sonra yenidən cəhd edin.',
      'google_not_configured' => 'Gmail qoşulması serverdə hələ qurulmayıb (Google OAuth açarı lazımdır).',
      'google_not_connected' => 'Gmail qoşulmayıb. Ayarlar → Bağlı hesablar bölməsindən qoşun.',
      'google_needs_reconnect' => 'Gmail icazəsi bitib. Bağlı hesablar bölməsində yenidən qoşun.',
      'whatsapp_not_configured' => 'WhatsApp Business serverdə hələ qurulmayıb (Meta açarı lazımdır).',
      'whatsapp_not_connected' => 'WhatsApp Business qoşulmayıb.',
      'whatsapp_needs_reconnect' => 'WhatsApp bağlantısı kəsilib (telefon uzun müddət açılmayıb və ya bağlantı silinib). Yenidən qoşun.',
      'whatsapp_not_owner' || 'instagram_not_owner' => 'Bu nömrə/hesab sizin Rova hesabınıza aid edilməyib.',
      'email_not_verified' => 'Əvvəlcə e-poçtunuzu təsdiqləyin.',
      'instagram_not_configured' || 'instagram_not_connected' => 'Instagram hələ qoşulmayıb.',
      'window_closed' => 'Bu şəxs son 24 saatda yazmayıb. Meta qaydasına görə mesajı telefonunuzdan göndərmək lazımdır.',
      'email_address_missing' => 'Alıcının e-poçt ünvanı yoxdur. Qaralamaya ünvan əlavə edin.',
      'phone_missing' => 'Alıcının nömrəsi yoxdur. Qaralamaya nömrə əlavə edin.',
      'already_handled' => 'Bu qaralama artıq göndərilib və ya bağlanıb.',
      _ => 'Alınmadı ($code). Bir az sonra yenidən cəhd edin.',
    };

class IntegrationsScreen extends StatefulWidget {
  const IntegrationsScreen({super.key});
  @override
  State<IntegrationsScreen> createState() => _IntegrationsScreenState();
}

class _IntegrationsScreenState extends State<IntegrationsScreen> with WidgetsBindingObserver {
  String? busy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final s = context.read<AppState>();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(s.loadIntegrations()));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Back from the Google consent page in the browser.
    if (s == AppLifecycleState.resumed && mounted) unawaited(context.read<AppState>().loadIntegrations());
  }

  Future<void> _run(String key, Future<void> Function() f, {String? done}) async {
    setState(() => busy = key);
    try {
      await f();
      if (mounted && done != null) toast(context, done);
    } on ApiError catch (e) {
      if (mounted) toast(context, integrationMessage(e.offline ? 'offline' : e.code));
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!s.isCloud) {
      return const RPage(title: 'Bağlı hesablar', back: true, children: [
        RCard(child: EmptyHint('Gmail, WhatsApp və Instagram yalnız Rova hesabı ilə işləyir. Hesabla daxil olun.')),
      ]);
    }
    final i = s.integrations;
    Map<String, dynamic> of(String p) => (i?[p] as Map?)?.cast<String, dynamic>() ?? const {};
    final google = of('google'), wa = of('whatsapp'), ig = of('instagram');

    return RPage(
      title: 'Bağlı hesablar',
      subtitle: 'Rova gələnləri oxuyur, cavabı siz təsdiqləyirsiniz',
      back: true,
      onRefresh: s.loadIntegrations,
      children: [
        RCard(
          color: RC.ink,
          child: const Row(children: [
            RovaMark(color: Colors.white),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Rova yeni məktub və mesajları oxuyur, vacibləri seçib Gələnlər bölməsinə qoyur. '
                'Heç bir cavab sizin “Göndər” təsdiqiniz olmadan getmir.',
                style: TextStyle(color: Colors.white, height: 1.4),
              ),
            ),
          ]),
        ),
        if (i == null && s.integrationsLoading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (i == null && !s.integrationsLoading)
          RCard(child: EmptyHint('Server cavab vermədi.', action: 'Yenidən yoxla', onAction: s.loadIntegrations)),
        if (i != null) ...[
          _provider(
            icon: Icons.mail_outline,
            color: RC.atelyx,
            name: 'Gmail',
            what: 'Gələn məktubları oxuyur, cavabları sizin ünvanınızdan göndərir.',
            configured: google['configured'] == true,
            accounts: s.connected('google'),
            connectLabel: s.connected('google').isEmpty ? 'Gmail-i qoş' : 'Başqa Gmail qoş',
            onConnect: () => _run('google', () async {
              final url = await s.api.googleConnectUrl();
              await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
            }),
            onDisconnect: (a) => _disconnect(s, 'google', a),
            busyKey: 'google',
          ),
          _provider(
            icon: Icons.chat_outlined,
            color: RC.hugg,
            name: 'WhatsApp Business',
            what: 'Biznes nömrənizə gələn mesajlar Gələnlər-ə düşür; nömrə telefondakı WhatsApp Business-də də işləyir. '
                'Son 24 saatda yazana cavab buradan gedir.',
            configured: wa['configured'] == true,
            accounts: s.connected('whatsapp'),
            connectLabel: s.connected('whatsapp').any((a) => a['status'] == 'needs_reconnect') ? 'Yenidən qoş' : 'Nömrəni qoş',
            onConnect: s.connected('whatsapp').any((a) => a['status'] != 'needs_reconnect')
                ? null
                : () => _run('whatsapp', () async {
                      final url = await s.api.connectWhatsApp();
                      if (url != null) {
                        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                      } else {
                        await s.loadIntegrations();
                        if (mounted) toast(this.context, 'WhatsApp Business qoşuldu');
                      }
                    }),
            onDisconnect: (a) => _disconnect(s, 'whatsapp', a),
            busyKey: 'whatsapp',
          ),
          _provider(
            icon: Icons.camera_alt_outlined,
            color: RC.moda,
            name: 'Instagram',
            what: 'Biznes hesablarına gələn DM-lər. Sistem hazırdır; hesab Meta tətbiqinə əlavə olunanda qoşulur.',
            configured: ig['configured'] == true,
            accounts: s.connected('instagram'),
            notReadyText: 'Hələ qoşulmayıb',
            extra: [
              for (final a in ((ig['available'] as List?) ?? const []).cast<Map>())
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton(
                    onPressed: busy != null
                        ? null
                        : () => _run('instagram', () async {
                              await s.api.connectInstagram(a['id'].toString());
                              await s.loadIntegrations();
                            }, done: 'Instagram qoşuldu'),
                    child: Text('@${a['username'] ?? a['id']} qoş'),
                  ),
                ),
            ],
            onDisconnect: (a) => _disconnect(s, 'instagram', a),
            busyKey: 'instagram',
          ),
          if (s.connected('google').isNotEmpty || s.connected('whatsapp').isNotEmpty)
            RCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.sync),
                title: const Text('Yeni məktubları indi yoxla'),
                subtitle: const Text('Rova hər 5 dəqiqədən bir özü də yoxlayır'),
                trailing: busy == 'refresh' ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                onTap: busy != null ? null : () => _run('refresh', s.refreshMessages, done: 'Yoxlandı'),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Text(
              'Məktub və mesajların mətni çeşidləmə üçün Rova-nın süni intellektinə (Claude) göndərilir. '
              'Giriş açarları serverdə şifrəli saxlanır; hesabı ayıranda silinir.',
              style: TextStyle(color: RC.muted, fontSize: 12.5, height: 1.4),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _disconnect(AppState s, String provider, Map<String, dynamic> a) async {
    final name = (a['display'] ?? a['account']).toString();
    if (!await confirm(context, 'Ayrılsın?', '$name Rova-dan ayrılacaq. Artıq gələn məktub və mesajlar buraya düşməyəcək.', ok: 'Ayır', danger: true)) return;
    await _run('$provider-off', () async {
      await s.api.disconnect(provider, a['account'].toString());
      await s.loadIntegrations();
    }, done: 'Ayrıldı');
  }

  Widget _provider({
    required IconData icon,
    required Color color,
    required String name,
    required String what,
    required bool configured,
    required List<Map<String, dynamic>> accounts,
    required void Function(Map<String, dynamic>) onDisconnect,
    required String busyKey,
    String? connectLabel,
    VoidCallback? onConnect,
    String notReadyText = 'Serverdə qurulmayıb',
    List<Widget> extra = const [],
  }) {
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: RC.tint(color, .25), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          if (busy == busyKey) const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        ]),
        const SizedBox(height: 8),
        Text(what, style: const TextStyle(color: RC.muted, height: 1.4)),
        for (final a in accounts) _account(a, onDisconnect),
        const SizedBox(height: 10),
        if (!configured && accounts.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: RC.sheet, borderRadius: BorderRadius.circular(12)),
            child: Text(notReadyText, style: const TextStyle(color: RC.muted, fontSize: 12.5)),
          )
        else if (onConnect != null && connectLabel != null)
          FilledButton(onPressed: busy != null ? null : onConnect, child: Text(connectLabel)),
        ...extra,
      ]),
    );
  }

  Widget _account(Map<String, dynamic> a, void Function(Map<String, dynamic>) onDisconnect) {
    final needsReconnect = a['status'] == 'needs_reconnect';
    final last = DateTime.tryParse((a['lastSyncAt'] ?? '').toString())?.toLocal();
    final status = needsReconnect
        ? 'İcazə bitib, yenidən qoşun'
        : a['lastError'] != null
            ? 'Son yoxlamada xəta oldu'
            : last != null
                ? 'Son yoxlama: ${relativeDay(last, DateTime.now()).toLowerCase()} ${hm(last)}'
                : 'Qoşulub';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        Icon(needsReconnect ? Icons.error_outline : Icons.check_circle, size: 18, color: needsReconnect ? RC.danger : RC.ok),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((a['display'] ?? a['account']).toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(status, style: TextStyle(color: needsReconnect ? RC.danger : RC.muted, fontSize: 12)),
          ]),
        ),
        TextButton(onPressed: busy != null ? null : () => onDisconnect(a), child: const Text('Ayır')),
      ]),
    );
  }
}
