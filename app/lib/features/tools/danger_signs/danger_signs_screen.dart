// Ported from: src/components/tools/DangerSignsScreen.tsx
//
// Danger signs that need urgent care (triage): urgent → the country's emergency number + SOS to the partner; soon →
// contact the doctor today. v4 layout: design artboard TehlukeElametleri.dc.html.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../domain/health/emergency.dart';
import '../../../domain/health/red_flags.dart';
import '../../../state/user_store.dart';
import '../kit/kit.dart' show safetyCallLauncherProvider;
import '../v4_common/v4_tool.dart';
import '../pregnancy_common/pregnancy_ports.dart';

class DangerSignsScreen extends ConsumerStatefulWidget {
  const DangerSignsScreen({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  ConsumerState<DangerSignsScreen> createState() => _DangerSignsScreenState();
}

class _DangerSignsScreenState extends ConsumerState<DangerSignsScreen> {
  String? _openId;
  String _filter = 'urgent';
  final Set<String> _notified = {};

  Future<void> _toggle(String id) async {
    await ref.read(pregnancyHapticsProvider).light();
    if (mounted) setState(() => _openId = _openId == id ? null : id);
  }

  Future<void> _notifyPartner(DangerSign sign) async {
    final toast = AToastHost.of(context);
    await ref.read(pregnancyHapticsProvider).heavy();
    final send = ref.read(sosAlertPortProvider).sendSOS;
    if (send == null) return;
    final error = await send('${sign.emoji} ${sign.title} — ${tr('rf_partner_msg_suffix', 'dərhal əlaqə saxla!')}', true, 'emergency');
    if (error == null && mounted) {
      setState(() => _notified.add(sign.id));
      toast.success(tr('rf_partner_notified', 'Partnyorunuz xəbərdar edildi 💙'));
    }
  }

  void _call(String number) => unawaited(ref.read(safetyCallLauncherProvider)(Uri(scheme: 'tel', path: number)));

  @override
  Widget build(BuildContext context) {
    final lifeStage = ref.watch(userStoreProvider.select((s) => s.lifeStage));
    final countryCode = ref.watch(userStoreProvider.select((s) => s.countryCode));
    final profile = ref.watch(authProfileProvider);
    // The emergency number follows the user's COUNTRY (not the language).
    final profileCountry = profile?.countryCode;
    final emergency = getEmergencyNumber(profileCountry != null && profileCountry.isNotEmpty ? profileCountry : countryCode);
    final sos = ref.watch(sosAlertPortProvider);
    final isMultiples = profile?.multiplesType != null && profile!.multiplesType!.isNotEmpty && profile.multiplesType != 'single';
    final signs = getDangerSignsForStage(lifeStage, isMultiplesPregnancy: isMultiples, tr: tr);
    final urgent = signs.where((s) => s.severity == 'urgent').toList();
    final soon = signs.where((s) => s.severity == 'soon').toList();
    final shown = _filter == 'soon' ? soon : urgent;

    return V4ToolPage(children: [
      V4ToolTop(
        title: tr('rf_title', 'Təhlükə Əlamətləri'),
        eyebrow: lifeStage == 'mommy' ? tr('rf_eyebrow_pp', 'Doğuşdan sonra') : tr('rf_eyebrow_bump', 'Hamiləlik dövrü'),
        onBack: widget.onBack,
        eyebrowGap: 3,
      ),
      // Emergency call: `margin 20px 20px 0; radius 28; linear-gradient(140deg, #FFF, #FFE7E1 55%, #FFC9C4)`.
      V4Gap(
        top: 20,
        child: Semantics(
          link: true,
          label: '${fillEmergencyNumber(tr('rf_103_title', 'Təcili Tibbi Yardım'), emergency)}: $emergency',
          excludeSemantics: true,
          child: GestureDetector(
            key: const ValueKey('danger-emergency'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _call(emergency),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                gradient: V4.linear(140, const [V4.surface, V4Auto(0xFFFFE7E1), V4Auto(0xFFFFC9C4)], const [0, 0.55, 1]),
                borderRadius: BorderRadius.circular(28),
                boxShadow: [v4Shadow(10, 28, const V4Auto(0x24D93A40))],
              ),
              child: Row(children: [
                _Pulse(
                  child: Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: V4.primary, borderRadius: BorderRadius.circular(18)),
                    child: const V4Svg(_phone, size: 24, color: V4.onPrimary, strokeWidth: 2),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(fillEmergencyNumber(tr('rf_103_title', 'Təcili Tibbi Yardım'), emergency),
                        style: V4.t(15, weight: FontWeight.w700, color: V4.deep, height: 1.3)),
                    const SizedBox(height: 2),
                    Text(tr('rf_103_sub', 'Zəng etmək üçün toxunun'), style: V4.t(12, color: V4.soft2, height: 1.3)),
                  ]),
                ),
                const SizedBox(width: 14),
                Text(emergency, style: V4.t(30, weight: FontWeight.w800, color: V4.primaryText, ls: -0.02, height: 1.2)),
              ]),
            ),
          ),
        ),
      ),
      V4Gap(
        top: 12,
        child: V4Note(
          text: tr('rf_intro',
              'Bu əlamətlərdən hər hansı biri sizdə varsa, gözləmək olmaz. Şübhə halında həmişə həkimə müraciət edin — "boş yerə narahat etdim" deyə bir şey yoxdur.'),
        ),
      ),
      V4Gap(
        top: 20,
        child: V4Segmented(
          labels: [tr('rf_urgent_section', 'Dərhal müraciət'), trInline('DangerSignsScreen.tsx', 'Bu gün həkimə')],
          counts: [urgent.length, soon.length],
          selected: _filter == 'soon' ? 1 : 0,
          keys: const [ValueKey('danger-tab-urgent'), ValueKey('danger-tab-soon')],
          onSelect: (i) => setState(() {
            _filter = i == 1 ? 'soon' : 'urgent';
            _openId = null;
          }),
        ),
      ),
      V4Gap(
        top: 14,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < shown.length; i++) ...[if (i > 0) const SizedBox(height: 10), _sign(context, shown[i], emergency, sos)],
        ]),
      ),
      V4Gap(
        top: 18,
        h: 36,
        child: Text(
          tr('rf_disclaimer', 'Bu siyahı məlumat xarakterlidir və həkim qiymətləndirməsini əvəz etmir.'),
          textAlign: TextAlign.center,
          style: V4.t(11.5, color: V4.soft, height: 1.45),
        ),
      ),
    ]);
  }

  Widget _sign(BuildContext context, DangerSign sign, String emergency, SosAlertPort sos) {
    final isUrgent = sign.severity == 'urgent';
    final isOpen = _openId == sign.id;
    final notified = _notified.contains(sign.id);
    final tileBg = isUrgent ? V4.pinkTint : const V4Auto(0xFFFFF1DE);
    final tileFg = isUrgent ? V4.primaryText : const V4Auto(0xFF9A5A00);
    final chipFg = isUrgent ? V4.primaryText : const V4Auto(0xFF8A4E00);
    final icon = _signIcons[sign.id];
    return Container(
      key: ValueKey('danger-sign-${sign.id}'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          expanded: isOpen,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(_toggle(sign.id)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 72),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: tileBg, borderRadius: BorderRadius.circular(16)),
                    child: icon != null ? V4Svg(icon, size: 22, color: tileFg) : Text(sign.emoji, style: const TextStyle(fontSize: 22)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(sign.title, style: V4.t(14, weight: FontWeight.w600, height: 1.3)),
                      const SizedBox(height: 5),
                      V4Tag(isUrgent ? tr('rf_urgent_chip', 'TƏCİLİ') : tr('rf_soon_chip', 'BU GÜN HƏKİMƏ'), bg: tileBg, fg: chipFg),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  AnimatedRotation(
                    turns: isOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const V4Svg('<path d="M6 9l6 6 6-6"/>', size: 18, color: V4.faint),
                  ),
                ]),
              ),
            ),
          ),
        ),
        if (isOpen)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(72, 0, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(sign.desc, style: V4.t(13, color: V4.body, height: 1.55)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: tileBg, borderRadius: BorderRadius.circular(14)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(top: 1), child: V4Svg('<path d="M9 18l6-6-6-6"/>', size: 16, color: tileFg)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isUrgent
                          ? tr('rf_urgent_guidance_n', '⚠️ Gözləməyin: dərhal həkiminizə zəng edin və ya təcili yardıma ({n}) müraciət edin.').replaceFirst('{n}', emergency)
                          : tr('rf_soon_guidance', '📞 Bu gün ərzində həkiminizlə əlaqə saxlayın və vəziyyəti izləyin.'),
                      style: V4.t(12.5, weight: FontWeight.w600, color: tileFg, height: 1.45),
                    ),
                  ),
                ]),
              ),
              if (isUrgent || sos.hasPartner) ...[
                const SizedBox(height: 10),
                Row(children: [
                  if (isUrgent)
                    Expanded(
                      child: V4PillButton(
                        label: emergency,
                        height: 44,
                        fontSize: 13.5,
                        onTap: () => _call(emergency),
                        leading: const V4Svg(_phone, size: 16, color: V4.onPrimary, strokeWidth: 2),
                      ),
                    ),
                  if (isUrgent && sos.hasPartner) const SizedBox(width: 8),
                  if (sos.hasPartner)
                    Expanded(
                      child: Opacity(
                        opacity: sos.loading || notified ? 0.6 : 1,
                        child: GestureDetector(
                          key: ValueKey('danger-partner-${sign.id}'),
                          onTap: sos.loading || notified ? null : () => unawaited(_notifyPartner(sign)),
                          child: Container(
                            height: 44,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(color: V4.blueTint, borderRadius: BorderRadius.circular(22)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const AIcon(AIcons.heartHandshake, size: 15, color: V4.blueInk),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  notified ? tr('rf_partner_done', 'Xəbərdar edildi ✓') : tr('rf_notify_partner', 'Partnyora bildir'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: V4.t(13, weight: FontWeight.w600, color: V4.blueInk, height: 1.2),
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]),
              ],
            ]),
          ),
      ]),
    );
  }
}

const String _phone =
    '<path d="M22 16.9v3a2 2 0 0 1-2.2 2 19.8 19.8 0 0 1-8.6-3.1 19.5 19.5 0 0 1-6-6A19.8 19.8 0 0 1 2.1 4.2 2 2 0 0 1 4.1 2h3a2 2 0 0 1 2 1.7c.1.9.4 1.8.7 2.7a2 2 0 0 1-.5 2.1L8 9.8a16 16 0 0 0 6 6l1.3-1.3a2 2 0 0 1 2.1-.4c.9.3 1.8.6 2.7.7a2 2 0 0 1 1.7 2z"/>';
const String _drop = '<path d="M12 22a7 7 0 0 0 7-7c0-2-1-3.9-3-5.5s-3.5-4-4-6.5c-.5 2.5-2 4.9-4 6.5C6 11.1 5 13 5 15a7 7 0 0 0 7 7z"/>';
const String _alert = '<path d="M12 2a10 10 0 1 1 0 20 10 10 0 0 1 0-20zM12 7v5M12 16h.01"/>';

/// Line icons of the artboard per sign id (the catalogue's emoji is the fallback).
const Map<String, String> _signIcons = {
  'fever_38': '<path d="M14 4v10.5a4 4 0 1 1-4 0V4a2 2 0 0 1 4 0zM12 17.5v.01"/>',
  'heavy_bleeding_pp': _drop,
  'vaginal_bleeding': _drop,
  'waters_broke': _drop,
  'chest_pain_breath':
      '<path d="M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7zM3.2 12h5.3l1-2 2 4 1.5-2h7.8"/>',
  'leg_pain_swelling':
      '<path d="M4 16v-2.4C4 11.5 3 10.5 3 8c0-2.7 1.5-6 4.5-6C9.4 2 10 3.8 10 5.5c0 3.1-2 5.7-2 8.7V16a2 2 0 1 1-4 0z"/>',
  'sad_thoughts': '<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM8 15.5c2.4-2 5.6-2 8 0M9 9.5h.01M15 9.5h.01"/>',
  'painful_urination': '<path d="M7 3h10M9 3v5l-4 9a3 3 0 0 0 2.7 4h8.6a3 3 0 0 0 2.7-4l-4-9V3M7.5 14h9"/>',
  'incision_infection': '<path d="M10.5 20.5l10-10a4.95 4.95 0 1 0-7-7l-10 10a4.95 4.95 0 1 0 7 7zM8.5 8.5l7 7"/>',
  'severe_headache_vision': _alert,
  'dizziness_fainting': _alert,
  'severe_abdominal_pain': _alert,
  'persistent_vomiting': _alert,
};

/// framer `animate={{ scale: [1, 1.08, 1] }} transition={{ duration: 1.6, repeat: 2 }}`.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!animationsDisabled(context)) unawaited(_c.repeat(count: 3).orCancel.catchError((Object _) {}));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final v = _c.value;
          final scale = 1 + 0.08 * (v < 0.5 ? v * 2 : (1 - v) * 2);
          return Transform.scale(scale: scale, child: child);
        },
        child: widget.child,
      );
}
