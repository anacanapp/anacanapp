// Ported from: src/components/ProfileScreen.tsx (rows, actions, dialogs); layout: v4 "Yeni Dizayn" artboard `Profil`
//              (2026-12)
//
// Mother profile tab, one page as on the artboard: header + settings, user row (avatar, name, Premium pill,
// Redaktə), QayğıCash card, Uşaqlarım (mommy), partner code card (women), the menu list (Abunəlik … Bildirişlər
// switch), the remaining settings / admin rows and Hüquqi in the same white list style, then Çıxış. The tabs /
// classic `profile_layout` variants of the old design are both replaced by this page.
// Admin → web admin (shell.openAdminWeb); moderator console → web; moderation history stays in-app.
import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/auth.dart';
import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import '../../domain/dates/local_date.dart';
import '../../shell/nav/admin_web.dart';
import '../../shell/nav/shell_controller.dart';
import '../../shell/shell_inputs.dart';
import '../../state/state.dart';
import '../baby/hooks/use_baby_records.dart' show babyGrowthQuery;
import '../settings/copy/feature_copy.dart';
import '../settings/ui/settings_ui.dart';
import '../settings/data/preferences.dart' show NotificationSettings, notificationSettingsQuery, settingsActionsProvider;
import '../support/feedback_sheet.dart';
import 'data/children.dart';
import 'profile_interfaces.dart';
import 'widgets/language_selector.dart';

/// Remote avatar image (overridable so tests do not hit the network).
final profileAvatarBuilderProvider = Provider<Widget Function(String url)>(
  (ref) => (url) => CachedNetworkImage(imageUrl: url, fit: BoxFit.cover, errorWidget: (_, _, _) => const SizedBox.shrink()),
);

/// Opens the web moderator console (`/moderator` on the admitted public host).
final moderatorWebOpenerProvider = Provider<VoidCallback>((ref) => () {
      String? backend;
      try {
        backend = ref.read(shellUserProvider).backendUrl;
      } catch (_) {}
      final uri = adminWebUri(backendUrl: backend).replace(path: '/moderator', query: '');
      unawaited(launchUrl(Uri.parse(uri.toString().replaceFirst(RegExp(r'\?$'), '')), mode: LaunchMode.externalApplication));
    });

// Doğum həftəsi ↔ EDD (PrematurityBackfillCard ilə eyni düstur), in UTC.
const int kTermWeeks = 40;
const int _dayMs = 86400000;

int? gestWeeksFromDueDate(String birthDate, String? dueDate) {
  if (birthDate.isEmpty || dueDate == null || dueDate.isEmpty) return null;
  final b = DateTime.tryParse('${birthDate}T00:00:00Z');
  final d = DateTime.tryParse('${dueDate}T00:00:00Z');
  if (b == null || d == null) return null;
  final gestDays = 280 - ((d.millisecondsSinceEpoch - b.millisecondsSinceEpoch) / _dayMs).round();
  return gestDays >= 37 * 7 ? kTermWeeks : (gestDays / 7).floor().clamp(22, 1 << 30);
}

String dueDateFromGestWeeks(String birthDate, int weeks) {
  if (weeks == kTermWeeks) return birthDate;
  final b = DateTime.parse('${birthDate}T00:00:00Z');
  return DateTime.fromMillisecondsSinceEpoch(b.millisecondsSinceEpoch + (280 - weeks * 7) * _dayMs, isUtc: true).toIso8601String().split('T').first;
}

class _ChildForm {
  _ChildForm({this.name = '', this.birthDate = '', this.gender = 'boy', this.gestWeeks});
  String name;
  String birthDate;
  String gender;
  int? gestWeeks;
}

({String name, String emoji}) _stageInfo(String? lifeStage, String language) => switch (lifeStage) {
      'flow' => (name: lifeStageName('flow', language), emoji: '🌸'),
      'bump' => (name: lifeStageName('bump', language), emoji: '🤰'),
      'mommy' => (name: lifeStageName('mommy', language), emoji: '👶'),
      _ => (name: tr('profilescreen_secilmeyib_11e27e', 'Seçilməyib'), emoji: '✨'),
    };

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, this.onNavigate});

  /// Index `navigateScreen`; defaults to the shell controller.
  final ValueChanged<String>? onNavigate;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  String? _partnerCode;

  /// The "Digər" section (rows that are not on the artboard page) is expanded.
  bool _more = false;

  void _navigate(String id) {
    if (widget.onNavigate != null) {
      widget.onNavigate!(id);
      return;
    }
    final shell = ref.read(shellProvider.notifier);
    if (id == 'admin') {
      shell.openAdminWeb();
    } else if (id == 'moderator') {
      ref.read(moderatorWebOpenerProvider)();
    } else {
      shell.navigateScreen(id);
    }
  }

  void _pickRow(String id) {
    if (id == 'feedback') {
      unawaited(showFeedbackSheet(context));
    } else if (id == 'gift-code') {
      final open = ref.read(profileSlotsProvider).promoDialog;
      if (open != null) unawaited(open(context));
    } else if (id == 'company-programme') {
      final open = ref.read(profileSlotsProvider).corporateDialog;
      if (open != null) unawaited(open(context));
    } else {
      _navigate(id);
    }
  }

  void _premium() => unawaited(ref.read(premiumPromptProvider).show(context));

  Future<String?> _codeForSharing() async {
    var code = _partnerCode ?? ref.read(authProfileProvider)?.partnerCode ?? 'ANACAN-XXXX';
    if (ref.read(partnerPairingEnabledProvider)) {
      try {
        final actions = ref.read(accountActionsProvider);
        code = await actions.partnerCodeForSharing(code);
        if (mounted) setState(() => _partnerCode = code);
        await actions.refreshProfile();
      } catch (error) {
        if (mounted) toasts(context).show(title: partnerLinkErrorText(error), destructive: true);
        return null;
      }
    }
    return code;
  }

  Future<void> _copyPartnerCode() async {
    final code = await _codeForSharing();
    if (code == null) return;
    await ref.read(shareServiceProvider).share(
          title: tr('profile_partnyor_kodu', 'Partnyor Kodu'),
          text: '${tr('profile_partnyor_kodum', 'Partnyor kodum')}: $code',
        );
  }

  Future<void> _sharePartnerCode() async {
    final code = await _codeForSharing();
    if (code == null) return;
    final shareUrl = ref.read(partnerPairingEnabledProvider) ? ref.read(appOriginProvider) : 'https://anacanapp.lovable.app';
    final text =
        '${tr('profile_share_partner_text', 'Anacan tətbiqinə qoşul və hamiləlik səyahətimizdə mənə dəstək ol! Partnyor kodum:')} $code\n\n${tr('profile_download_app', 'Tətbiqi yüklə:')} $shareUrl';
    final ok = await ref.read(shareServiceProvider).share(title: tr('profile_partnyor_kodu', 'Partnyor Kodu'), text: text);
    if (ok && mounted) {
      toasts(context).show(
        title: tr('profilescreen_paylasildi_c7d9ef', 'Paylaşıldı!'),
        description: tr('profilescreen_partnyor_kodu_ugurla_paylasildi_d66277', 'Partnyor kodu uğurla paylaşıldı.'),
      );
    }
  }

  Future<void> _confirmLogout() async {
    final ok = await showShadDialog<bool>(context, builder: (ctx) => const _LogoutDialog());
    if (ok != true || !mounted) return;
    final toast = toasts(context);
    await ref.read(accountActionsProvider).signOut();
    toast.show(title: tr('profilescreen_cixis_edildi_fb4a43', 'Çıxış edildi'), description: tr('profilescreen_ugurla_cixis_etdiniz_9e8d3c', 'Uğurla çıxış etdiniz.'));
  }

  void _openPartnerInfo() => unawaited(showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'partner-info',
        barrierColor: const Color(0x80000000),
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (ctx, _, _) => const _PartnerInfoSheet(),
        transitionBuilder: (ctx, anim, _, child) => SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: ACurves.framerDefault)),
          child: child,
        ),
      ));

  Future<void> _openChildDialog({Child? editing}) async {
    await showShadDialog<void>(context, builder: (ctx) => _ChildDialog(editing: editing));
  }

  static const String _f = 'profile_screen.dart';

  void _openLanguage() => unawaited(showGeneralDialog<void>(
        context: context,
        barrierDismissible: false,
        barrierLabel: 'language',
        barrierColor: const Color(0x80000000),
        transitionDuration: Duration.zero,
        pageBuilder: (ctx, _, _) => const LanguagePickerModal(),
      ));

  Future<void> _setNotifications(bool value) async {
    final toast = toasts(context);
    final result = await ref.read(settingsActionsProvider).updateNotificationSetting('notifications_enabled', value, tr: tr);
    if (result == null) return;
    if (result.kind == 'success') {
      toast.success(result.text);
    } else {
      toast.info(result.text);
    }
  }

  String _languageName(String code) {
    final remote = ref.watch(activeLanguagesProvider).value;
    if (remote != null) {
      for (final l in remote) {
        if (l.code == code) return l.nativeName;
      }
    }
    for (final l in kAppLanguages) {
      if (l.code == code) return l.nativeName;
    }
    return code.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(userStoreProvider);
    final language = store.language;
    final lifeStage = store.lifeStage;
    final profile = ref.watch(authProfileProvider);
    final isAdmin = ref.watch(isAdminProvider);
    final isModerator = ref.watch(isModeratorProvider);
    final isPremium = ref.watch(subscriptionIsPremiumProvider);
    final recap = ref.watch(recapProfileRowProvider);
    final qc = ref.watch(qaygiCashRowProvider);
    final slots = ref.watch(profileSlotsProvider);
    // Company programme (React row `company-programme`): with the menu while Premium comes through the employer,
    // else under "Digər" next to the gift code.
    final corp = slots.corporateDialog == null ? null : ref.watch(corporateProfileRowProvider);
    final corpRow = corp == null ? null : _V4Row(corp.id, AIcons.building2, corp.label, value: corp.sub);
    final stage = _stageInfo(lifeStage, language);
    final promo = promoText(language);
    final feedback = feedbackText(language);
    final widgets = widgetText(language);
    final showWidgets = lifeStage == 'bump' || lifeStage == 'mommy';
    final displayName = (profile?.name.isNotEmpty ?? false) ? profile!.name : (store.name?.isNotEmpty ?? false) ? store.name! : tr('profilescreen_i_stifadeci_b6bdd6', 'İstifadəçi');
    final avatarBuilder = ref.watch(profileAvatarBuilderProvider);
    final ordersAvailable = ref.watch(profileOrdersAvailableProvider);
    final notificationsOn = (ref.watch(notificationSettingsQuery).data ?? const NotificationSettings()).notificationsEnabled;

    final adminRows = <_V4Row>[
      _V4Row('moderation-history', AIcons.shield, moderatorText('user_history', language)),
      if (isModerator || isAdmin) _V4Row('moderator', AIcons.shieldCheck, moderatorText('open_panel', language)),
      if (isAdmin) ...<_V4Row>[
        _V4Row('shop', AIcons.shoppingCart, tr('profilescreen_magaza_test_72b060', 'Mağaza (Test)'), badge: 'Beta'),
        _V4Row('admin', AIcons.shieldCheck, tr('profilescreen_admin_panel', 'Admin Panel'), badge: 'Admin'),
      ],
    ];
    // The artboard menu exactly: Sifarişlərim (when the Aptek store, and so its order history, is available),
    // Abunəlik, Dil, Məxfilik və təhlükəsizlik, Kömək və əlaqə, Bildirişlər. ("Saxlanılanlar" has no screen in the
    // app yet, so it is not shown.)
    final mainRows = <_V4Row>[
      if (ordersAvailable) _V4Row('aptek/orders', AIcons.shoppingBag, trInline(_f, 'Sifarişlərim'), svg: _bagPath),
      _V4Row('billing', AIcons.crown, trInline(_f, 'Abunəlik'), value: isPremium ? 'Premium' : null, svg: _crownPath),
      if (corpRow != null && corp!.sub != null) corpRow,
      _V4Row('language', AIcons.globe, trInline(_f, 'Dil'), value: _languageName(language), svg: _globePath),
      _V4Row('privacy', AIcons.shield, trInline(_f, 'Məxfilik və təhlükəsizlik'), svg: _shieldPath),
      _V4Row('help', AIcons.circleHelp, trInline(_f, 'Kömək və əlaqə'), svg: _helpPath),
    ];
    // The app's other account / settings / admin rows and the legal links are not on the artboard page; they stay
    // reachable behind the compact "Digər" toggle under the menu.
    final moreRows = <_V4Row>[
      if (recap != null) _V4Row(recap.id, AIcons.clapperboard, recap.label, badge: '✨'),
      _V4Row('referral', AIcons.gift, tr('profilescreen_referral', 'Dostunu dəvət et'), badge: tr('profilescreen_referral_badge', '+7 gün')),
      _V4Row('gift-code', AIcons.ticket, promo('profile_title')),
      if (corpRow != null && corp!.sub == null) corpRow,
      _V4Row('partners', AIcons.sparkles, tr('profilescreen_partnyor_endirimleri_e44036', 'Partnyor Endirimləri'), badge: tr('profilescreen_badge_yeni', 'Yeni')),
      _V4Row('doctor-report', AIcons.fileText, tr('profilescreen_hekim_hesabati', 'Həkim Hesabatı (PDF)')),
      _V4Row('appearance', AIcons.palette, tr('profilescreen_gorunus_165fe3', 'Görünüş')),
      _V4Row('calendar', AIcons.calendar, tr('profilescreen_teqvim_ayarlari_012790', 'Təqvim Ayarları')),
      _V4Row('health-sync', AIcons.heartPulse, tr('settingsscreen_health_sync', 'Sağlamlıq inteqrasiyası')),
      if (showWidgets) _V4Row('widgets', AIcons.layoutGrid, widgets('settings_title')),
      _V4Row('feedback', AIcons.messageCircle, feedback('menu')),
      ...adminRows,
    ];
    final legalRows = <_V4Row>[
      _V4Row('legal/privacy_policy', AIcons.fileText, tr('profilescreen_gizlilik_siyaseti_dc3f28', 'Gizlilik Siyasəti')),
      _V4Row('legal/terms_of_service', AIcons.scale, tr('profilescreen_i_stifade_sertleri_fbbe3d', 'İstifadə Şərtləri')),
      _V4Row('legal/disclaimer', AIcons.circleAlert, tr('profilescreen_mesuliyyetden_i_mtina_beyanati_857abd', 'Məsuliyyətdən İmtina Bəyanatı')),
      _V4Row('legal/refund_policy', AIcons.rotateCcw, tr('profilescreen_geri_qaytarma_siyaseti_767324', 'Geri Qaytarma Siyasəti')),
      const _V4Row('legal/gdpr_ccpa', AIcons.shield, 'GDPR / CCPA'),
      _V4Row('legal/data_usage', AIcons.database, tr('profilescreen_melumat_i_stifadesi_af1211', 'Məlumat İstifadəsi')),
    ];
    void pick(String id) => id == 'language' ? _openLanguage() : _pickRow(id);

    final qcBlock = qc != null
        ? _V4QaygiCash(label: formatTrInline(_f, '{inline_0} balansı', [qc.label]), amount: qc.badge ?? qc.sub ?? '', onOpen: () => _navigate('qaygicash'))
        : slots.qaygiCashCard?.call(context, () => _navigate('qaygicash'));
    final pregnancyBlock = slots.pregnancyCard?.call(context, _navigate);

    return AScope(
      child: Padding(
        padding: const EdgeInsets.only(top: 11, bottom: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
          // Header: "Profil" (26px) + the settings circle.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(children: <Widget>[
              Expanded(child: Semantics(header: true, child: Text(tr('untranslated_profil_v8b0sk', 'Profil'), style: V4.t(26, weight: FontWeight.w600, ls: -0.02, height: 1.2)))),
              V4RoundButton(
                key: const ValueKey<String>('profile-settings'),
                semanticLabel: trInline(_f, 'Tənzimləmələr'),
                onTap: () => _navigate('settings'),
                child: const V4Svg(_gearSvg, size: 20, strokeWidth: 1.8),
              ),
            ]),
          ),
          _V4User(
            name: displayName,
            avatarUrl: profile?.avatarUrl,
            avatarBuilder: avatarBuilder,
            badge: isPremium ? trInline(_f, 'Premium · aktiv') : trInline('ProfileScreen.tsx', 'Anacan Premium'),
            stage: '${stage.emoji} ${stage.name}',
            onBadge: () => isPremium ? _navigate('billing') : _premium(),
            onEdit: () => _navigate('edit-profile'),
          ),
          if (slots.bannerSlot != null) Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 0), child: slots.bannerSlot!(context, 'profile_top', _navigate)),
          if (qcBlock != null) Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 0), child: qcBlock),
          if (pregnancyBlock != null) Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: pregnancyBlock),
          if (lifeStage == 'mommy') _V4Children(onAdd: () => _openChildDialog(), onEdit: (c) => _openChildDialog(editing: c)),
          if (store.role == 'woman')
            _V4PartnerCard(
              code: _partnerCode ?? profile?.partnerCode ?? 'ANACAN-XXXX',
              isPremium: isPremium,
              linked: profile?.linkedPartnerId != null,
              onCopy: _copyPartnerCode,
              onShare: _sharePartnerCode,
              onPremium: _premium,
              onInfo: _openPartnerInfo,
              onSharing: () => _navigate('partner-sharing'),
              topGap: lifeStage == 'mommy' ? 10 : 24,
            ),
          _V4Menu(
            rows: mainRows,
            onPick: pick,
            footer: _V4SwitchRow(label: trInline(_f, 'Bildirişlər'), value: notificationsOn, onChanged: (v) => unawaited(_setNotifications(v))),
          ),
          _MoreToggle(open: _more, onTap: () => setState(() => _more = !_more)),
          if (_more) ...<Widget>[
            _V4Menu(rows: moreRows, onPick: pick, top: 8, compact: true),
            _V4Menu(rows: legalRows, onPick: _navigate, top: 12, title: tr('profilescreen_huquqi_ceb5d3', 'Hüquqi'), compact: true),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Semantics(
              button: true,
              child: PressScale(
                key: const ValueKey<String>('profile-logout'),
                scale: 0.98,
                onTap: _confirmLogout,
                child: Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const V4Auto(0xB3FFFFFF), borderRadius: BorderRadius.circular(26)),
                  child: Text(tr('profilescreen_cixis_c2de5c', 'Çıxış'), style: V4.t(14, weight: FontWeight.w600, color: V4.primaryText, height: 1)),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ── v4 "Profil" artboard pieces ──

const String _bagPath = '<path d="M6 2L3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4zM3 6h18M16 10a4 4 0 0 1-8 0"/>';
const String _crownPath = '<path d="M2 18h20M4 18l-1-11 5 4 4-7 4 7 5-4-1 11"/>';
const String _globePath = '<path d="M12 2a10 10 0 1 1 0 20 10 10 0 0 1 0-20zM2 12h20M12 2a15 15 0 0 1 0 20M12 2a15 15 0 0 0 0 20"/>';
const String _shieldPath = '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>';
const String _helpPath = '<path d="M12 2a10 10 0 1 1 0 20 10 10 0 0 1 0-20zM9.1 9a3 3 0 0 1 5.8 1c0 2-3 3-3 3M12 17h.01"/>';
const String _bellPath = '<path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.94 1.94 0 0 0 3.4 0"/>';
const String _giftPath =
    '<path d="M20 12v8a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1v-8M2 7h20v5H2zM12 21V7M12 7H7.5a2.5 2.5 0 0 1 0-5C11 2 12 7 12 7zM12 7h4.5a2.5 2.5 0 0 0 0-5C13 2 12 7 12 7z"/>';
const String _gearSvg = '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 '
    '1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06A1.65 1.65 0 0 0 4.68 15a1.65 '
    '1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06A1.65 1.65 0 0 0 9 4.68a1.65 1.65 0 0 0 '
    '1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06A1.65 1.65 0 0 0 19.4 9a1.65 1.65 0 0 0 1.51 '
    '1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/>';

/// `0 6px 18px rgba(196,38,46,.06)`: the white list / child / partner cards.
final List<BoxShadow> _softShadow = [v4Shadow(6, 18, const V4Auto(0x0FC4262E))];

/// `9.1` / `74`: one decimal at most, no trailing `.0`.
String _num1(num v) {
  final r = (v * 10).round() / 10;
  return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(1);
}

/// Compact "Digər" toggle under the menu: opens the app's other rows and the legal links in place.
class _MoreToggle extends StatelessWidget {
  const _MoreToggle({required this.open, required this.onTap});
  final bool open;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final label = copyText('redesign', 'cat_more');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Semantics(
        button: true,
        expanded: open,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey<String>('profile-more'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            height: 36,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
              Text(label, style: V4.t(13, weight: FontWeight.w600, color: V4.soft3, height: 1)),
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: const Duration(milliseconds: 180),
                child: const AIcon(AIcons.chevronDown, size: 16, color: V4.soft3, strokeWidth: 1.8),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

String _initial(String name) {
  final t = name.trim();
  return t.isEmpty ? '?' : t.characters.first.toUpperCase();
}

/// A white pill button (Redaktə / Tarixçə / partner actions): height 40, radius 20, 13px w600.
class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.label, required this.onTap, this.bg = V4.white, this.fg = V4.ink, this.weight = FontWeight.w600, this.expand = false, this.leading, this.semanticLabel});
  final String label;
  final String? semanticLabel;
  final VoidCallback onTap;
  final Color bg;
  final Color fg;
  final FontWeight weight;
  final bool expand;
  final Widget? leading;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: PressScale(
        scale: 0.97,
        onTap: onTap,
        child: Container(
          height: 40,
          padding: EdgeInsets.symmetric(horizontal: expand ? 6 : 14),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
          child: Center(
            widthFactor: expand ? null : 1,
            child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
              if (leading != null) ...<Widget>[leading!, const SizedBox(width: 5)],
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(13, weight: weight, color: fg, height: 1))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Avatar (72px white circle, initial or photo), name, Premium pill and "Redaktə".
class _V4User extends StatelessWidget {
  const _V4User({
    required this.name,
    required this.avatarUrl,
    required this.avatarBuilder,
    required this.badge,
    required this.stage,
    required this.onBadge,
    required this.onEdit,
  });
  final String name;
  final String? avatarUrl;
  final Widget Function(String url) avatarBuilder;
  final String badge;
  final String stage;
  final VoidCallback onBadge;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = avatarUrl != null && avatarUrl!.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Row(children: <Widget>[
        Container(
          width: 72,
          height: 72,
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: V4.white,
            shape: BoxShape.circle,
            boxShadow: <BoxShadow>[BoxShadow(color: V4Auto(0x99FFFFFF), spreadRadius: 4)],
          ),
          child: hasPhoto
              ? SizedBox.expand(child: avatarBuilder(avatarUrl!))
              : Text(_initial(name), style: V4.t(28, weight: FontWeight.w600, color: V4.primaryText, height: 1)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(20, weight: FontWeight.w600, height: 1.25)),
            const SizedBox(height: 4),
            Semantics(
              button: true,
              label: '$badge · $stage',
              excludeSemantics: true,
              child: GestureDetector(
                key: const ValueKey<String>('profile-premium'),
                behavior: HitTestBehavior.opaque,
                onTap: onBadge,
                child: Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(13)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                    const V4Svg(_crownPath, size: 13, color: V4.deep, strokeWidth: 1.8),
                    const SizedBox(width: 5),
                    Flexible(child: Text(badge, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(12, weight: FontWeight.w600, color: V4.deep, height: 1))),
                  ]),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 14),
        _Pill(key: const ValueKey<String>('profile-edit'), label: trInline('profile_screen.dart', 'Redaktə'), onTap: onEdit),
      ]),
    );
  }
}

/// QayğıCash balance card (moved from home on the artboard): gift tile, balance, "Tarixçə".
class _V4QaygiCash extends StatelessWidget {
  const _V4QaygiCash({required this.label, required this.amount, required this.onOpen});
  final String label;
  final String amount;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: V4.linear(140, const <Color>[V4.surface, V4Auto(0xFFFFE3E4), V4Auto(0xFFF9C4C7)], const <double>[0, 0.55, 1]),
        boxShadow: <BoxShadow>[v4Shadow(10, 28, const V4Auto(0x1AD93A40))],
      ),
      child: Row(children: <Widget>[
        Container(
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(18)),
          child: const V4Svg(_giftPath, size: 24, color: V4.primary, strokeWidth: 1.8),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(13, color: V4.soft3, height: 1.3)),
            const SizedBox(height: 2),
            Text(amount, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(24, weight: FontWeight.w600, ls: -0.02, height: 1.25)),
          ]),
        ),
        const SizedBox(width: 14),
        _Pill(
          key: const ValueKey<String>('profile-row-qaygicash'),
          label: trInline('profile_screen.dart', 'Tarixçə'),
          onTap: onOpen,
          bg: V4.primary,
          fg: V4.onPrimary,
        ),
      ]),
    );
  }
}

/// "Uşaqlarım" + "+ Əlavə et" and one white card per child (initial, name, age, "Aktiv" on the selected child).
class _V4Children extends ConsumerWidget {
  const _V4Children({required this.onAdd, required this.onEdit});
  final VoidCallback onAdd;
  final ValueChanged<Child> onEdit;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final children = ref.watch(childrenQuery).data ?? const <Child>[];
    final selectedId = ref.watch(childStoreProvider.select((s) => s.selectedChildId));
    final activeId = children.where((c) => c.id == selectedId).firstOrNull?.id ?? children.firstOrNull?.id;
    // Latest growth entry of the selected child (the home "Çəki / Boy" source): "9.1 kq · 74 sm" after the age.
    final growth = ref.watch(babyGrowthQuery).data ?? const <Map<String, dynamic>>[];
    final latest = growth.isNotEmpty ? growth.first : null;
    String? measure(Object? v, String unit) => v is num && v > 0 ? '${_num1(v)} $unit' : null;
    final growthText = [
      measure(latest?['weight_kg'], tr('growthtrackerwidget_unit_kg', 'kq')),
      measure(latest?['height_cm'], tr('growthtrackerwidget_unit_cm', 'sm')),
    ].whereType<String>().join(' · ');
    String sub(Child c) => c.id == activeId && growthText.isNotEmpty ? '${childAgeText(c)} · $growthText' : childAgeText(c);
    Widget card({required Widget child, Key? key, VoidCallback? onTap, double top = 10}) => Padding(
          padding: EdgeInsets.fromLTRB(20, top, 20, 0),
          child: Semantics(
            button: onTap != null,
            child: GestureDetector(
              key: key,
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: _softShadow),
                child: child,
              ),
            ),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: <Widget>[
          Expanded(child: Semantics(header: true, child: Text(tr('profilescreen_usaqlarim_d988f7', 'Uşaqlarım'), style: V4.t(18, weight: FontWeight.w600, height: 1.25)))),
          Semantics(
            button: true,
            child: GestureDetector(
              key: const ValueKey<String>('children-add'),
              behavior: HitTestBehavior.opaque,
              onTap: onAdd,
              child: Text('+ ${tr('profilescreen_elave_et_6e1b9b', 'Əlavə et')}', style: V4.t(14, weight: FontWeight.w600, color: V4.primaryText, height: 1.25)),
            ),
          ),
        ]),
      ),
      for (var i = 0; i < children.length; i++)
        card(
          key: ValueKey<String>('child-edit-${children[i].id}'),
          top: i == 0 ? 12 : 10,
          onTap: () => onEdit(children[i]),
          child: Row(children: <Widget>[
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: V4.coralTint, shape: BoxShape.circle),
              child: Text(_initial(children[i].name), style: V4.t(18, weight: FontWeight.w600, color: V4.primaryText, height: 1)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(children[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(15, weight: FontWeight.w600, height: 1.3)),
                const SizedBox(height: 2),
                Text(sub(children[i]), maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(12, color: V4.soft, height: 1.3)),
              ]),
            ),
            if (children[i].id == activeId) ...<Widget>[
              const SizedBox(width: 12),
              Container(
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: V4.greenTint, borderRadius: BorderRadius.circular(13)),
                child: Text(trInline('profile_screen.dart', 'Aktiv'), style: V4.t(11, weight: FontWeight.w600, color: const V4Auto(0xFF1F5C32), height: 1)),
              ),
            ],
          ]),
        ),
      if (children.isEmpty)
        card(
          key: const ValueKey<String>('children-empty-add'),
          top: 12,
          onTap: onAdd,
          child: Row(children: <Widget>[
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: V4.coralTint, shape: BoxShape.circle),
              child: const AIcon(AIcons.baby, size: 22, color: V4.primaryText),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(tr('profilescreen_ilk_usagi_elave_et_251a77', 'İlk uşağı əlavə et'), style: V4.t(15, weight: FontWeight.w600, height: 1.3))),
          ]),
        ),
    ]);
  }
}

/// Partner card (artboard "Partnyor" card): blue avatar, title + subtitle, the partner code and three tinted actions.
class _V4PartnerCard extends StatelessWidget {
  const _V4PartnerCard({
    required this.code,
    required this.isPremium,
    required this.linked,
    required this.onCopy,
    required this.onShare,
    required this.onPremium,
    required this.onInfo,
    required this.onSharing,
    required this.topGap,
  });
  final String code;
  final bool isPremium;
  final bool linked;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onPremium;
  final VoidCallback onInfo;
  final VoidCallback onSharing;
  final double topGap;

  @override
  Widget build(BuildContext context) {
    Widget codeText = Text(
      code,
      textAlign: TextAlign.center,
      style: V4.t(17, weight: FontWeight.w700, ls: 0.08, height: 1.3),
    );
    if (!isPremium) codeText = ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 2, sigmaY: 2), child: codeText);
    // Short label for the 1/3-width button; the full question is its semantics label.
    final sees = trInline('profile_screen.dart', 'Nələri görür?');
    final seesLong = linked ? tr('partnerv2_partnyor_nleri_gorur', 'Partnyor nələri görür?') : feature37Text('ph_what_sees');
    return Padding(
      padding: EdgeInsets.fromLTRB(20, topGap, 20, 0),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: _softShadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
          Row(children: <Widget>[
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: V4Auto(0xFFDFF0FB), shape: BoxShape.circle),
              child: const AIcon(AIcons.heart, size: 20, color: V4.blueInk, strokeWidth: 1.8),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(tr('profile_partnyor_kodu', 'Partnyor Kodu'), style: V4.t(15, weight: FontWeight.w600, height: 1.3)),
                const SizedBox(height: 2),
                Text(
                  isPremium ? tr('profilescreen_heyat_yoldasinizla_paylasin_49ec6d', 'Həyat yoldaşınızla paylaşın') : tr('profilescreen_premium_ile_partnyorunuzu_deve_d6917f', 'Premium ilə partnyorunuzu dəvət edin'),
                  style: V4.t(12, color: V4.soft, height: 1.3),
                ),
              ]),
            ),
            V4RoundButton(
              key: const ValueKey<String>('partner-info'),
              size: 36,
              color: const V4Auto(0xFFF6EFEE),
              semanticLabel: tr('profilescreen_partnyor_neler_gore_ve_ede_biler_3fa7fa', 'Partnyor nələr görə və edə bilər?'),
              onTap: onInfo,
              child: const AIcon(AIcons.info, size: 17, color: V4.soft3, strokeWidth: 1.8),
            ),
          ]),
          const SizedBox(height: 12),
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const V4Auto(0xFFF6EFEE), borderRadius: BorderRadius.circular(16)),
            child: codeText,
          ),
          const SizedBox(height: 12),
          if (isPremium)
            Row(children: <Widget>[
              Expanded(child: _Pill(key: const ValueKey<String>('partner-code-copy'), label: trInline('profile_screen.dart', 'Kopyala'), onTap: onCopy, bg: const V4Auto(0xFFDFF0FB), fg: const V4Auto(0xFF1F4E86), expand: true)),
              const SizedBox(width: 8),
              Expanded(child: _Pill(key: const ValueKey<String>('partner-code-share'), label: trInline('profile_screen.dart', 'Paylaş'), onTap: onShare, bg: V4.lavTint, fg: V4.lavDeep, expand: true)),
              const SizedBox(width: 8),
              Expanded(child: _Pill(key: const ValueKey<String>('partner-sharing'), label: sees, semanticLabel: seesLong, onTap: onSharing, bg: V4.coralTint, fg: V4.primaryText, weight: FontWeight.w700, expand: true)),
            ])
          else
            Row(children: <Widget>[
              Expanded(
                flex: 2,
                child: _Pill(
                  key: const ValueKey<String>('partner-code-unlock'),
                  label: tr('profilescreen_premium_ile_ac_7aa6ba', 'Premium ilə aç'),
                  onTap: onPremium,
                  bg: V4.lavTint,
                  fg: V4.lavDeep,
                  expand: true,
                  leading: const V4Svg(_crownPath, size: 14, color: V4.lavDeep, strokeWidth: 1.8),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _Pill(key: const ValueKey<String>('partner-sharing'), label: sees, semanticLabel: seesLong, onTap: onSharing, bg: V4.coralTint, fg: V4.primaryText, weight: FontWeight.w700, expand: true)),
            ]),
        ]),
      ),
    );
  }
}

/// One menu row of the v4 profile list.
class _V4Row {
  const _V4Row(this.id, this.icon, this.label, {this.value, this.badge, this.svg});
  final String id;
  final AIconData icon;
  final String label;
  final String? value;
  final String? badge;

  /// The artboard's own icon path (rows it shows), else [icon].
  final String? svg;
}

/// White list card (radius 24): 58px rows with a 36px #F6EFEE icon tile, label, value and chevron, separated by
/// #F4ECEC lines; optional footer row (the notifications switch) and small uppercase title above.
class _V4Menu extends StatelessWidget {
  const _V4Menu({required this.rows, required this.onPick, this.footer, this.top = 24, this.title, this.compact = false});
  final List<_V4Row> rows;
  final ValueChanged<String> onPick;
  final Widget? footer;
  final double top;
  final String? title;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const line = BorderSide(color: V4Auto(0xFFF4ECEC));
    final children = <Widget>[
      for (var i = 0; i < rows.length; i++)
        Semantics(
          button: true,
          child: GestureDetector(
            key: ValueKey<String>('profile-row-${rows[i].id}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onPick(rows[i].id),
            child: Container(
              constraints: BoxConstraints(minHeight: compact ? 50 : 58),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(border: i < rows.length - 1 || footer != null ? const Border(bottom: line) : null),
              child: Row(children: <Widget>[
                Container(
                  width: compact ? 30 : 36,
                  height: compact ? 30 : 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const V4Auto(0xFFF6EFEE), borderRadius: BorderRadius.circular(compact ? 10 : 12)),
                  child: rows[i].svg != null
                      ? V4Svg(rows[i].svg!, size: compact ? 15 : 18, color: V4.soft3, strokeWidth: 1.8)
                      : AIcon(rows[i].icon, size: compact ? 15 : 18, color: V4.soft3, strokeWidth: 1.8),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(rows[i].label, style: V4.t(compact ? 13 : 14, weight: FontWeight.w500, height: 1.3))),
                if (rows[i].value != null) ...<Widget>[const SizedBox(width: 8), Text(rows[i].value!, style: V4.t(13, color: V4.soft, height: 1.3))],
                if (rows[i].badge != null) ...<Widget>[
                  const SizedBox(width: 8),
                  Container(
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: V4.coralTint, borderRadius: BorderRadius.circular(11)),
                    child: Text(rows[i].badge!, style: V4.t(11, weight: FontWeight.w600, color: V4.primaryText, height: 1)),
                  ),
                ],
                const SizedBox(width: 12),
                AIcon(AIcons.chevronRight, size: 16, color: const V4Auto(0xFFA99A9E), strokeWidth: 1.8, mirrorInRtl: true),
              ]),
            ),
          ),
        ),
      ?footer,
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(20, top, 20, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Text(title!, style: V4.t(13, weight: FontWeight.w600, color: V4.soft, height: 1.3)),
          ),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: _softShadow),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ]),
    );
  }
}

/// "Bildirişlər" row with the 52×32 switch (#D93A40 on, #D9C9CC off).
class _V4SwitchRow extends StatelessWidget {
  const _V4SwitchRow({required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: <Widget>[
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const V4Auto(0xFFF6EFEE), borderRadius: BorderRadius.circular(12)),
          child: const V4Svg(_bellPath, size: 18, color: V4.soft3, strokeWidth: 1.8),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(label, style: V4.t(14, weight: FontWeight.w500, height: 1.3))),
        Semantics(
          toggled: value,
          label: label,
          child: GestureDetector(
            key: const ValueKey<String>('profile-notifications'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(!value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 52,
              height: 32,
              padding: const EdgeInsets.all(3),
              alignment: value ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              decoration: BoxDecoration(color: value ? V4.primary : const V4Auto(0xFFD9C9CC), borderRadius: BorderRadius.circular(16)),
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(color: V4.white, shape: BoxShape.circle, boxShadow: <BoxShadow>[v4Shadow(1, 3, const Color(0x33000000))]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// `border-top: 1px dashed` (Chromium dash ≈ 3px on / 3px off for 1px width).
class DashedTopBorder extends CustomPainter {
  DashedTopBorder(this.color, {this.width = 1, this.all = false, this.radius = 0});
  final Color color;
  final double width;
  final bool all;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    final path = all
        ? (Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(width / 2), Radius.circular(radius))))
        : (Path()
          ..moveTo(0, width / 2)
          ..lineTo(size.width, width / 2));
    final dash = 3 * width;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += dash * 2) {
        canvas.drawPath(m.extractPath(d, (d + dash).clamp(0, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedTopBorder old) => old.color != color;
}

class _PartnerInfoSheet extends StatelessWidget {
  const _PartnerInfoSheet();
  @override
  Widget build(BuildContext context) {
    final s = _V4S(context);
    final maxH = MediaQuery.sizeOf(context).height * 0.85;
    Widget item(AIconData icon, String text, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: s.muted, borderRadius: BorderRadius.circular(20)),
          child: Row(children: <Widget>[
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: s.card, borderRadius: BorderRadius.circular(13)),
              child: AIcon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: AV4.text(13.5).copyWith(color: s.foreground))),
          ]),
        );
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(text, style: AV4.text(15).copyWith(fontWeight: FontWeight.w600, color: s.foreground)),
        );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).pop(),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: GestureDetector(
          onTap: () {},
          child: Material(
            type: MaterialType.transparency,
            child: AScope(
              child: Container(
                constraints: BoxConstraints(maxWidth: 512, maxHeight: maxH),
                decoration: BoxDecoration(color: s.card, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
                clipBehavior: Clip.antiAlias,
                child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
                    decoration: BoxDecoration(color: s.card),
                    child: Row(children: <Widget>[
                      Expanded(child: Text(tr('profilescreen_partnyor_rejimi_haqqinda_7eeca8', 'Partnyor Rejimi Haqqında'), style: AV4.text(20, weight: FontWeight.w600, ls: -0.01, color: s.foreground))),
                      PressScale(
                        scale: 0.9,
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: s.muted, shape: BoxShape.circle),
                          child: AIcon(AIcons.x, size: 16, color: s.foreground),
                        ),
                      ),
                    ]),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
                      child: VGap(gap: 24, children: <Widget>[
                        Column(children: <Widget>[
                          Container(
                            width: 64,
                            height: 64,
                            margin: const EdgeInsets.only(bottom: 12),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: context.a.lav1, borderRadius: BorderRadius.circular(20)),
                            child: AIcon(AIcons.heart, size: 32, color: s.partner),
                          ),
                          Text(
                            tr('profilescreen_partnyor_kodu_ile_heyat_yoldas_2bcf5d', 'Partnyor kodu ilə həyat yoldaşınız tətbiqə qoşularaq hamiləlik səyahətinizə dəstək ola bilər.'),
                            textAlign: TextAlign.center,
                            style: AV4.text(15).copyWith(color: s.mutedForeground),
                          ),
                        ]),
                        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
                          heading(tr('profilescreen_partnyor_neleri_gore_biler_c11f93', '👁️ Partnyor nələri görə bilər?')),
                          VGap(gap: 8, children: <Widget>[
                            item(AIcons.baby, tr('profilescreen_korpenin_heftelik_inkisafi_ve_olculeri_0474b5', 'Körpənin həftəlik inkişafı və ölçüləri'), s.primary),
                            item(AIcons.trendingUp, tr('profilescreen_sizin_gundelik_ehvaliniz_ve_simptomlarin_8fde56', 'Sizin gündəlik əhvalınız və simptomlarınız'), s.primary),
                            item(AIcons.calendar, tr('profilescreen_hekim_gorusleri_ve_vacib_tarixler_a345c4', 'Həkim görüşləri və vacib tarixlər'), s.primary),
                            item(AIcons.heart, tr('profilescreen_tepik_saygaci_ve_buzusme_izleyicisi_melu_7f7ba1', 'Təpik sayğacı və büzüşmə izləyicisi məlumatları'), s.primary),
                          ]),
                        ]),
                        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
                          heading(tr('profilescreen_partnyor_neler_ede_biler_44c3d7', '✨ Partnyor nələr edə bilər?')),
                          VGap(gap: 8, children: <Widget>[
                            item(AIcons.messageCircle, tr('profilescreen_size_sevgi_mesajlari_ve_destek_gondere_b_7c91fb', 'Sizə sevgi mesajları və dəstək göndərə bilər'), s.partner),
                            item(AIcons.shoppingCart, tr('profilescreen_ortaq_alis_veris_siyahisina_elave_ede_bi_8dd341', 'Ortaq alış-veriş siyahısına əlavə edə bilər'), s.partner),
                            item(AIcons.gift, tr('profilescreen_surprizler_planlasdirib_xallar_toplaya_b_9fe114', 'Sürprizlər planlaşdırıb xallar toplaya bilər'), s.partner),
                            item(AIcons.trendingUp, tr('profilescreen_missiyalari_yerine_yetirib_seviyye_qazan_719718', 'Missiyaları yerinə yetirib səviyyə qazana bilər'), s.partner),
                          ]),
                        ]),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(color: context.a.coralSoft, borderRadius: BorderRadius.circular(24)),
                          child: Text.rich(
                            TextSpan(children: <InlineSpan>[
                              const TextSpan(text: '🔒 '),
                              TextSpan(text: '${tr('profilescreen_gizlilik', 'Gizlilik')}:', style: TextStyle(fontWeight: FontWeight.w600, color: s.foreground)),
                              TextSpan(text: ' ${tr('profilescreen_partnyor_sizin_sexsi_qeydlerin_3abbaa', 'Partnyor sizin şəxsi qeydlərinizi, gündəlik mesajlarınızı və ya AI söhbətlərinizi görə bilməz.')}'),
                            ]),
                            style: AV4.text(13.5).copyWith(color: s.mutedForeground),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChildDialog extends ConsumerStatefulWidget {
  const _ChildDialog({this.editing});
  final Child? editing;
  @override
  ConsumerState<_ChildDialog> createState() => _ChildDialogState();
}

class _ChildDialogState extends ConsumerState<_ChildDialog> {
  late final _ChildForm _form = widget.editing == null
      ? _ChildForm()
      : _ChildForm(
          name: widget.editing!.name,
          birthDate: widget.editing!.birthDate,
          gender: widget.editing!.gender == 'unknown' ? 'boy' : widget.editing!.gender,
          gestWeeks: gestWeeksFromDueDate(widget.editing!.birthDate, widget.editing!.dueDate),
        );
  late final TextEditingController _name = TextEditingController(text: _form.name);

  Map<String, dynamic> get _due => _form.gestWeeks == null ? const <String, dynamic>{} : {'due_date': dueDateFromGestWeeks(_form.birthDate, _form.gestWeeks!)};

  static const _genders = <(String, String)>[('boy', '👦'), ('girl', '👧')];
  String _genderLabel(String g) => g == 'boy' ? tr('profilescreen_oglan_e9715e', 'Oğlan') : tr('profilescreen_qiz_79bf6b', 'Qız');
  String _emoji(String g) => _genders.firstWhere((e) => e.$1 == g, orElse: () => ('', '👶')).$2;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final toast = toasts(context);
    final nav = Navigator.of(context);
    final c = ref.read(childrenControllerProvider);
    if (widget.editing == null) {
      if (_form.name.isEmpty || _form.birthDate.isEmpty) {
        toast.show(title: tr('profilescreen_ad_ve_dogum_tarixi_teleb_olunur_bdab04', 'Ad və doğum tarixi tələb olunur'), destructive: true);
        return;
      }
      final child = await c.addChild(name: _form.name, birthDate: _form.birthDate, gender: _form.gender, avatarEmoji: _emoji(_form.gender), dueDate: _due['due_date'] as String?);
      if (child != null) {
        toast.show(title: '${_form.name} ${tr('profile_child_added', 'əlavə edildi')}');
        nav.pop();
      }
    } else {
      if (_form.name.isEmpty || _form.birthDate.isEmpty) return;
      final ok = await c.updateChild(widget.editing!.id, {
        'name': _form.name,
        'birth_date': _form.birthDate,
        'gender': _form.gender,
        'avatar_emoji': _emoji(_form.gender),
        ..._due,
      });
      if (ok) {
        toast.show(title: tr('profilescreen_yenilendi_d10a01', 'Yeniləndi'));
        nav.pop();
      }
    }
  }

  Future<void> _delete() async {
    final child = widget.editing!;
    final nav = Navigator.of(context);
    final toast = toasts(context);
    final yes = await showShadDialog<bool>(context, builder: (ctx) => _ConfirmBox(text: '${child.name} ${tr('profilescreen_silinsin_question', 'silinsin?')}'));
    if (yes == true) {
      await ref.read(childrenControllerProvider).deleteChild(child.id);
      toast.show(title: tr('common_silindi', 'Silindi'));
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = _V4S(context);
    final editing = widget.editing != null;
    final label = AV4.text(13.5).copyWith(fontWeight: FontWeight.w500, color: s.foreground);
    Widget choice({required bool active, required VoidCallback onTap, required Widget child, Key? key}) => Expanded(
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.all(12),
              // v4 choice tile: soft fill + line; selected = coral tint + coral border.
              decoration: BoxDecoration(
                color: active ? context.a.coralSoft : s.muted,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: active ? s.primary : s.border, width: 1.5),
              ),
              child: child,
            ),
          ),
        );
    final preterm = _form.gestWeeks != null && _form.gestWeeks != kTermWeeks;
    return ShadDialogFrame(
      maxWidth: 384,
      scope: false,
      children: <Widget>[
        Row(children: <Widget>[
          Expanded(
            child: Text(
              editing ? tr('profilescreen_usaq_redakte_et_53eb46', 'Uşaq Redaktə Et') : tr('profilescreen_usaq_elave_et_d57c06', 'Uşaq Əlavə Et'),
              style: shadTitle(context).copyWith(height: 1, letterSpacing: -0.025 * 18),
            ),
          ),
          GestureDetector(onTap: () => Navigator.of(context).pop(), child: Opacity(opacity: 0.7, child: AIcon(AIcons.x, size: 16, color: s.foreground))),
        ]),
        VGap(gap: 16, children: <Widget>[
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(tr('untranslated_ad_i34vkg', 'Ad'), style: label),
            ShadInput(
              fieldKey: const ValueKey<String>('child-name'),
              controller: _name,
              placeholder: tr('profilescreen_korpenin_adi_8a4e9e', 'Körpənin adı'),
              onChanged: (v) => setState(() => _form.name = v),
            ),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(tr('profilescreen_dogum_tarixi_d96907', 'Doğum tarixi'), style: label),
            DateFieldBox(
              fieldKey: const ValueKey<String>('child-birth'),
              value: _form.birthDate,
              height: 52,
              radius: 22,
              max: DateTime.tryParse(todayKey()),
              onChanged: (v) => setState(() => _form.birthDate = v),
            ),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(tr('untranslated_cins_f3ymi9', 'Cins'), style: label),
            const SizedBox(height: 8),
            Row(children: <Widget>[
              for (var i = 0; i < _genders.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                choice(
                  key: ValueKey<String>('child-gender-${_genders[i].$1}'),
                  active: _form.gender == _genders[i].$1,
                  onTap: () => setState(() => _form.gender = _genders[i].$1),
                  child: Column(children: <Widget>[
                    Text(_genders[i].$2, style: const TextStyle(fontSize: 24, height: 32 / 24)),
                    const SizedBox(height: 4),
                    Text(_genderLabel(_genders[i].$1), style: AV4.text(12).copyWith(color: s.foreground)),
                  ]),
                ),
              ],
            ]),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(
              tr('preemie_backfill_q', '{name} vaxtında doğulub?').replaceAll('{name}', _form.name.isNotEmpty ? _form.name : tr('profilescreen_korpenin_adi_8a4e9e', 'Körpənin adı')),
              style: label,
            ),
            const SizedBox(height: 8),
            Row(children: <Widget>[
              for (final term in <bool>[true, false]) ...<Widget>[
                if (!term) const SizedBox(width: 8),
                choice(
                  key: ValueKey<String>('child-term-$term'),
                  active: _form.gestWeeks != null && (_form.gestWeeks == kTermWeeks) == term,
                  onTap: () => setState(() => _form.gestWeeks = term ? kTermWeeks : (_form.gestWeeks != null && _form.gestWeeks != kTermWeeks ? _form.gestWeeks : 34)),
                  child: Text(
                    term ? tr('preemie_backfill_term', 'Bəli, vaxtında (37+ həftə)') : tr('preemie_backfill_preterm', 'Vaxtından əvvəl'),
                    textAlign: TextAlign.center,
                    style: AV4.text(12).copyWith(fontWeight: FontWeight.w500, color: s.foreground),
                  ),
                ),
              ],
            ]),
            if (preterm)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: <Widget>[
                  ShadButton(icon: true, variant: ShadButtonVariant.outline, onPressed: () => setState(() => _form.gestWeeks = (_form.gestWeeks! - 1).clamp(22, 36)), child: const Text('-')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: s.muted, border: Border.all(color: s.border), borderRadius: BorderRadius.circular(22)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                        Text('${_form.gestWeeks}', style: AV4.text(15).copyWith(fontWeight: FontWeight.w600, color: s.foreground)),
                        const SizedBox(width: 6),
                        Text(tr('preemie_backfill_weeks', 'həftəlik doğulub'), style: AV4.text(12).copyWith(color: s.mutedForeground)),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ShadButton(icon: true, variant: ShadButtonVariant.outline, onPressed: () => setState(() => _form.gestWeeks = (_form.gestWeeks! + 1).clamp(22, 36)), child: const Text('+')),
                ]),
              ),
          ]),
          Row(children: <Widget>[
            Expanded(
              child: ShadButton(
                key: const ValueKey<String>('child-submit'),
                expand: true,
                onPressed: _submit,
                child: Text(editing ? tr('childselector_save', 'Yadda saxla') : tr('profilescreen_elave_et_6e1b9b', 'Əlavə et')),
              ),
            ),
            if (editing) ...<Widget>[
              const SizedBox(width: 8),
              ShadButton(icon: true, variant: ShadButtonVariant.destructive, onPressed: _delete, child: const AIcon(AIcons.trash2, size: 16)),
            ],
          ]),
        ]),
      ],
    );
  }
}

/// `window.confirm(text)` (the WebView shows the system dialog; here a minimal Radix-style one).
class _ConfirmBox extends StatelessWidget {
  const _ConfirmBox({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => ShadDialogFrame(maxWidth: 320, inset: 24, radius: 28, children: <Widget>[
        Text(text, style: AV4.text(13.5).copyWith(color: _V4S(context).foreground)),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: <Widget>[
          ShadButton(variant: ShadButtonVariant.ghost, onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          const SizedBox(width: 8),
          ShadButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('OK')),
        ]),
      ]);
}

class _LogoutDialog extends StatelessWidget {
  const _LogoutDialog();
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final s = _V4S(context);
    return ShadDialogFrame(maxWidth: 384, inset: 16, radius: 28, children: <Widget>[
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: <Widget>[
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: a.pink1, borderRadius: BorderRadius.circular(16)),
              child: AIcon(AIcons.logOut, size: 24, color: a.pinkInk),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(tr('profilescreen_logout_confirm_title', 'Çıxış edilsin?'), style: shadTitle(context).copyWith(color: a.ink))),
          ]),
        ),
        const SizedBox(height: 8),
        Text(tr('profilescreen_logout_confirm_body', 'Hesabınızdan çıxış etmək istədiyinizə əminsiniz?'), style: shadDescription(context)),
      ]),
      // flex-col-reverse below 640px: the action sits above the cancel button.
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        ShadButton(
          key: const ValueKey<String>('logout-confirm'),
          pill: true,
          onPressed: () => Navigator.of(context).pop(true),
          child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
            AIcon(AIcons.logOut, size: 16, color: s.primaryForeground),
            const SizedBox(width: 8),
            Text(tr('profilescreen_cixis_c2de5c', 'Çıxış')),
          ]),
        ),
        const SizedBox(height: 8 + 8),
        ShadButton(
          pill: true,
          variant: ShadButtonVariant.outline,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(tr('profilescreen_logout_cancel', 'Ləğv et')),
        ),
      ]),
    ]);
  }
}


/// v4 colours under the old shadcn token names (light: the v4 hexes; dark: the dark theme tokens).
class _V4S {
  _V4S(this.c);
  final BuildContext c;
  Color get primary => c.a.coral;
  Color get primaryForeground => c.a.onCoral;
  Color get foreground => c.a.ink;
  Color get cardForeground => c.a.ink;
  Color get mutedForeground => AV4.soft2(c);
  Color get muted => AV4.fieldFill(c, inCard: true);
  Color get background => c.a.surface;
  Color get card => c.a.surface;
  Color get border => c.a.line;
  Color get input => c.a.line;
  Color get destructive => c.a.coralText;
  Color get destructiveForeground => c.a.onCoral;
  Color get accent => c.a.coralSoft;
  Color get secondary => c.a.coralSoft;
  Color get secondaryForeground => c.a.coralText;
  Color get partner => c.a.lavInk;
  Color get ring => c.a.coral;
  Color get popover => c.a.surface;
  Color get popoverForeground => c.a.ink;
  Color get accentForeground => c.a.coralText;
}
