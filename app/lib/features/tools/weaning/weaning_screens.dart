// Ported from: src/components/tools/weaning/WeaningScreens.tsx, src/styles/anacan-design.css (.a-wean*)
//
// The screens of the weaning tool: intro, readiness, plan builder, plan hub (+ timeline), step detail, daily
// check-in and its result, and the guides (nutrition, mother, myths, night, finish).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/tr.dart' show trInline;
import '../../../design/design.dart';
import '../../../domain/health/emergency.dart' show fillEmergencyNumber;
import '../../../domain/js_compat.dart';
import '../../../domain/weaning/weaning.dart';
import '../../premium/premium_gates.dart' show PremiumBlurGate;
import '../kit/kit.dart' show safetyCallLauncherProvider;
import '../parenting/programme_ui.dart';
import 'weaning_copy.dart';
import 'weaning_sync.dart';

/// 'intro' | 'ready' | 'builder' | 'hub' | 'step' | 'checkin' | 'result' | 'nutrition' | 'mother' | 'myths' | 'night'
/// | 'finish'
typedef WeaningScreen = String;

class WeaningCtx {
  const WeaningCtx({
    required this.today,
    required this.isPremium,
    required this.childName,
    required this.childGender,
    required this.childId,
    required this.ageMonths,
    required this.emergency,
    required this.local,
    required this.plan,
    required this.stepId,
    required this.go,
    required this.update,
    required this.setPlan,
    required this.openTool,
    required this.share,
    required this.fmt,
    required this.toast,
    required this.confirm,
    required this.call,
  });
  final String today;
  final bool isPremium;
  final String childName;
  final String? childGender;
  final String? childId;
  final int? ageMonths;
  final String emergency;
  final WeaningLocal local;
  final WeaningPlan? plan;
  final String? stepId;
  final void Function(WeaningScreen screen, {String? stepId, bool reset}) go;
  final void Function(WeaningLocal Function(WeaningLocal s) fn) update;
  final void Function(WeaningPlan? plan) setPlan;
  final void Function(String toolId) openTool;
  final void Function(String title, String text) share;
  final String Function(String day) fmt;

  /// sonner `toast` / `toast.success`.
  final void Function(String message, {bool success}) toast;
  final Future<bool> Function(String message) confirm;

  /// `<a href="tel:…">`.
  final void Function(String number) call;
}

const String _premium = 'Premium';
String _ftKey(FeedType t, [String suffix = '']) => 'weaning_ft_$t$suffix';
String _stepTitle(WeaningStep s) => '${feedIcons[s.type]} ${stepLabel(s)}';
String _partnerHint(FeedType t) => wt(t == 'night' || t == 'bedtime' || t == 'nap' ? 'weaning_partner_sleep' : 'weaning_partner_day');

// ── Pieces (.a-wean-*) ───────────────────────────────────────────────────────────────────────

// v4 tints (artboard SuddenAyirma.dc.html): mint #E6F5EA/#1F5C32, amber #FFF1DE/#7A4700, red #FFE4E6/#C4262E,
// sky #E3F2FC/#1F5E8C, premium #EFE9FD/#5B3FA8, coral #FFE7E1/#C4262E.
({Color? bg, Gradient? gradient, Color fg}) _tone(ATokens a, Tone tone) => switch (tone) {
      'mint' => (bg: const V4Auto(0xFFE6F5EA), gradient: null, fg: const V4Auto(0xFF1F5C32)),
      'amber' => (bg: const V4Auto(0xFFFFF1DE), gradient: null, fg: const V4Auto(0xFF7A4700)),
      'red' => (bg: V4.pinkTint, gradient: null, fg: V4.primaryText),
      'sky' => (bg: V4.blueTint, gradient: null, fg: V4.blueInk),
      'prem' => (bg: const V4Auto(0xFFEFE9FD), gradient: null, fg: V4.lavInk),
      _ => (bg: V4.coralTint, gradient: null, fg: V4.primaryText),
    };

/// `.a-wean` column (gap 12).
class _Wean extends StatelessWidget {
  const _Wean({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Gap(gap: 12, children: children);
}

/// `.a-wean-card`.
class WCard extends StatelessWidget {
  const WCard({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
      child: Gap(gap: 8, children: children),
    );
  }
}

Widget _h3(BuildContext context, String text) => Text(text, style: V4.t(16, weight: FontWeight.w600, ls: -0.01, height: 1.3));
Widget _p(BuildContext context, String text) => Text(text, style: V4.t(13, color: V4.body, height: 1.5));
Widget _lab(BuildContext context, String text) => Text(text, style: V4.t(13, weight: FontWeight.w600, height: 1.4));
Widget _small(BuildContext context, String text) => Text(text, style: V4.t(11.5, height: 1.5, color: V4.soft));

/// `.a-wean-btn` (`ghost`, `small`).
class WBtn extends StatelessWidget {
  const WBtn({super.key, required this.label, required this.onTap, this.ghost = false, this.small = false, this.disabled = false, this.trailing, this.leading});
  final String label;
  final VoidCallback onTap;
  final bool ghost;
  final bool small;
  final bool disabled;
  final Widget? trailing;
  final Widget? leading;
  @override
  Widget build(BuildContext context) {
    // v4: primary `height 56; radius 28; #D93A40; 16px w700; 0 12px 28px rgba(217,58,64,.3)`; ghost = white card.
    final fg = ghost ? V4.ink : V4.onPrimary;
    final body = Container(
      constraints: BoxConstraints(minHeight: small ? 44 : 56),
      padding: EdgeInsets.symmetric(horizontal: small ? 16 : 20, vertical: small ? 10 : 14),
      decoration: BoxDecoration(
        color: ghost ? V4.white : V4.primary,
        borderRadius: BorderRadius.circular(small ? 22 : 28),
        boxShadow: ghost ? V4.cardShadow : [v4Shadow(12, 28, const V4Auto(0x4DD93A40))],
      ),
      child: Row(mainAxisSize: small ? MainAxisSize.min : MainAxisSize.max, mainAxisAlignment: MainAxisAlignment.center, children: [
        if (leading != null) ...[leading!, const SizedBox(width: 8)],
        Flexible(
            child: Text(label,
                textAlign: TextAlign.center, style: V4.t(small ? 13 : 16, weight: small ? FontWeight.w600 : FontWeight.w700, color: fg, height: 1.3))),
        if (trailing != null) ...[const SizedBox(width: 6), trailing!],
      ]),
    );
    final btn = Tap(label: label, enabled: !disabled, onTap: onTap, excludeSemantics: true, child: Opacity(opacity: disabled ? 0.45 : 1, child: body));
    return small ? Align(alignment: AlignmentDirectional.centerStart, child: btn) : btn;
  }
}

/// `.a-wean-chip` (`aria-pressed`).
class WChip extends StatelessWidget {
  const WChip({super.key, required this.label, required this.pressed, required this.onTap, this.sub});
  final String label;
  final bool pressed;
  final VoidCallback onTap;
  final String? sub;
  @override
  Widget build(BuildContext context) {
    return Tap(
      label: label,
      pressed: pressed,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        constraints: const BoxConstraints(minHeight: 44),
        decoration: BoxDecoration(
          color: pressed ? V4.primary : V4.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: pressed ? null : V4.cardShadow,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(label, style: V4.t(13, weight: FontWeight.w600, height: 1.35, color: pressed ? V4.onPrimary : V4.ink)),
          if (sub != null) Text(sub!, style: V4.t(11, weight: FontWeight.w500, height: 1.35, color: pressed ? const V4Auto(0xE6FFFFFF) : V4.soft)),
        ]),
      ),
    );
  }
}

/// `.a-wean-pill.is-<tone>`.
class WPill extends StatelessWidget {
  const WPill(this.text, {super.key, this.tone = 'coral', this.icon});
  final String text;
  final String tone;
  final Widget? icon;
  @override
  Widget build(BuildContext context) {
    final c = _tone(context.a, tone);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: c.bg, gradient: c.gradient, borderRadius: BorderRadius.circular(13)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[icon!, const SizedBox(width: 4)],
          Flexible(child: Text(text, style: V4.t(12, weight: FontWeight.w600, color: c.fg, height: 1.3))),
        ]),
      ),
    );
  }
}

Widget _freePill() => WPill(wt('weaning_free'), tone: 'mint');
Widget _premiumPill(BuildContext context) =>
    WPill(_premium, tone: 'prem', icon: AIcon(AIcons.crown, size: 11, strokeWidth: 2.5, color: context.a.lavInk));

/// `.a-wean-alert.is-<tone>` (role=alert for red).
class WAlert extends StatelessWidget {
  const WAlert({super.key, required this.tone, required this.title, this.children = const []});
  final Tone tone;
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final c = _tone(context.a, tone);
    return Semantics(
      liveRegion: tone == 'red',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: c.bg, gradient: c.gradient, borderRadius: BorderRadius.circular(24)),
        child: DefaultTextStyle.merge(
          style: V4.t(12.5, color: c.fg, height: 1.45),
          child: Gap(gap: 6, children: [
            Text(title, style: V4.t(14, weight: FontWeight.w700, color: c.fg, height: 1.3)),
            ...children,
          ]),
        ),
      ),
    );
  }
}

/// `.a-wean-list` row: an icon square (28, radius 10) and the text.
Widget _li(BuildContext context, String ic, Widget body, {bool square = true}) {
  final a = context.a;
  return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    square
        ? Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: a.surfaceSoft, borderRadius: BorderRadius.circular(10)),
            child: Text(ic, style: css(14, weight: FontWeight.w800, height: 1.2, color: a.ink)),
          )
        : Text(ic, style: css(13, height: 1.45)),
    const SizedBox(width: 10),
    Expanded(child: DefaultTextStyle.merge(style: css(13, height: 1.45), child: body)),
  ]);
}

Widget _list(List<Widget> rows) => Gap(gap: 8, children: rows);

/// `.a-wean-toggle`.
class _Toggle extends StatelessWidget {
  const _Toggle({required this.pressed, required this.onToggle, required this.label, super.key});
  final bool pressed;
  final VoidCallback onToggle;
  final String label;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Tap(
      label: label,
      pressed: pressed,
      onTap: onToggle,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        height: 26,
        padding: const EdgeInsets.all(3),
        alignment: pressed ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        decoration: BoxDecoration(color: pressed ? a.coral : a.lineStrong, borderRadius: BorderRadius.circular(99)),
        child: Container(width: 20, height: 20, decoration: const BoxDecoration(color: Color(0xFFFFFFFF), shape: BoxShape.circle)),
      ),
    );
  }
}

/// `.a-wean-kv` (dt / dd pairs).
Widget _kv(BuildContext context, List<(String, String)> rows) {
  final a = context.a;
  return Table(
    columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
    children: [
      for (final r in rows)
        TableRow(children: [
          Padding(padding: const EdgeInsets.only(right: 10, bottom: 4), child: Text(r.$1, style: css(12.5, color: a.inkSoft))),
          Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(r.$2, style: css(12.5, weight: FontWeight.w700, color: a.ink))),
        ]),
    ],
  );
}

/// `.a-wean-call`.
class _Call extends StatelessWidget {
  const _Call({required this.ctx});
  final WeaningCtx ctx;
  @override
  Widget build(BuildContext context) {
    final label = wf('weaning_call_emergency', {'emergency': ctx.emergency});
    return Semantics(
      link: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey('weaning-call'),
        behavior: HitTestBehavior.opaque,
        onTap: () => ctx.call(ctx.emergency),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          decoration: BoxDecoration(color: V4.primary, borderRadius: BorderRadius.circular(22)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const AIcon(AIcons.phone, size: 15, color: Color(0xFFFFFFFF)),
            const SizedBox(width: 6),
            Text(label, style: V4.t(13.5, weight: FontWeight.w700, color: V4.onPrimary)),
          ]),
        ),
      ),
    );
  }
}

/// `.a-wean-sec`.
Widget _sec(BuildContext context, String text, Widget? pill) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(child: Text(text, style: V4.t(18, weight: FontWeight.w600, height: 1.3))),
        ?pill,
      ]),
    );

// ── Intro (v4 artboard SuddenAyirma.dc.html) ──────────────────────────────────────────────────
const String _heroArt = '<svg xmlns="http://www.w3.org/2000/svg" width="104" height="112" viewBox="0 0 104 112">'
    '<circle cx="52" cy="58" r="48" fill="#FFFFFF" opacity="0.6"/>'
    '<path d="M18 104c2-22 16-36 34-36s32 14 34 36z" fill="#FF8D89"/>'
    '<circle cx="52" cy="44" r="18" fill="#F7CDAE"/>'
    '<path d="M33 44c0-14 9-22 20-22 12 0 20 9 19 22-4-8-11-11-19-11-8 0-15 4-20 11z" fill="#7A4B3A"/>'
    '<path d="M46 46q2 2 4 0M56 46q2 2 4 0" fill="none" stroke="#3A1E24" stroke-width="1.8" stroke-linecap="round"/>'
    '<path d="M49 53q3.5 2.5 7 0" fill="none" stroke="#C4262E" stroke-width="1.8" stroke-linecap="round"/>'
    '<circle cx="62" cy="82" r="13" fill="#FCDCC2"/>'
    '<path d="M52 78c2-7 9-10 16-7" fill="none" stroke="#7A4B3A" stroke-width="3" stroke-linecap="round"/>'
    '<path d="M58 83q1.5 1.5 3 0M65 83q1.5 1.5 3 0" fill="none" stroke="#3A1E24" stroke-width="1.5" stroke-linecap="round"/>'
    '<path d="M38 92c8 8 26 10 38 2" fill="none" stroke="#F7CDAE" stroke-width="7" stroke-linecap="round"/>'
    '<path d="M84 18c-1.6-2.8-5.6-2-5.6 1 0 2.4 3.2 4.4 5.6 6.4 2.4-2 5.6-4 5.6-6.4 0-3-4-3.8-5.6-1z" fill="#FF5A5F"/>'
    '<path d="M16 30l1.4 3.6 3.6 1.4-3.6 1.4L16 40l-1.4-3.6L11 35l3.6-1.4z" fill="#FFC94D"/>'
    '</svg>';

const String _icHeart =
    '<path d="M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7z"/>';

class IntroScreen extends StatelessWidget {
  const IntroScreen({super.key, required this.ctx});
  final WeaningCtx ctx;

  void _setContinue(bool v) {
    ctx.update((s) => s.copyWith(continueBF: v));
    if (v) ctx.toast(wt('weaning_continue_saved'), success: true);
  }

  @override
  Widget build(BuildContext context) {
    final local = ctx.local;
    // Principles: `grid 3 cols gap 8`, white r22 cards with a 40px r14 tinted icon tile.
    const principles = [
      ('weaning_principle_gradual', '<path d="M3 20h5v-5h5v-5h5V5h3"/>', V4.greenTint, V4.greenInk),
      ('weaning_principle_safe', '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10zM9 12l2 2 4-4"/>', V4.blueTint, V4.blueInk),
      (
        'weaning_principle_choice',
        '<path d="M11 14h2a2 2 0 1 0 0-4h-3c-.6 0-1.1.2-1.4.6L3 16M7 20l1.6-1.4c.3-.4.8-.6 1.4-.6h4c1.1 0 2.1-.4 2.8-1.2l4.6-4.4a2 2 0 0 0-2.75-2.91l-4.2 3.9M2 15l6 6"/>',
        V4Auto(0xFFEFE9FD),
        V4.lavInk
      ),
    ];
    final guides = [
      ('weaning_link_nutrition', 'nutrition', trInline('WeaningScreens.tsx', 'Qidalanma və maye'),
          '<path d="M8 3h8l-1 3H9zM7 6h10v13a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2zM17 9h1.5a1.5 1.5 0 0 1 0 5H17"/>', V4.blueTint, V4.blueInk),
      ('weaning_link_myths', 'myths', trInline('WeaningScreens.tsx', 'Acı, bint, qəfil kəsmə'),
          '<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM5.6 5.6l12.8 12.8"/>', V4.pinkTint, V4.primaryText),
      ('weaning_link_mother', 'mother', trInline('WeaningScreens.tsx', 'Döşdə gərginlik, əhval'), _icHeart, const V4Auto(0xFFEFE9FD), V4.lavInk),
      ('weaning_link_night', 'night', trInline('WeaningScreens.tsx', 'Gecələri necə azaltmaq olar'),
          '<path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9z"/>', const V4Auto(0xFFFFF1DE), const V4Auto(0xFF9A5A00)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Hero: `radius 30; linear-gradient(150deg, #FFF, #FFE6E6 50%, #F8C3C6); padding 18; gap 8`.
      Container(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: V4.linear(150, const [V4.surface, V4Auto(0xFFFFE6E6), V4Auto(0xFFF8C3C6)], const [0, 0.5, 1]),
          borderRadius: BorderRadius.circular(30),
          boxShadow: V4.heroShadow,
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (ctx.ageMonths != null) ...[
                Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(13)),
                  child: Align(
                    widthFactor: 1,
                    child: Text('${ctx.childName} · ${wf('weaning_age_months', {'n': ctx.ageMonths})}',
                        style: V4.t(12, weight: FontWeight.w600, color: V4.primaryText, height: 1.2)),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Text(wt('weaning_intro_title'), style: V4.t(20, weight: FontWeight.w700, height: 1.2, ls: -0.01)),
              const SizedBox(height: 6),
              Text(wt('weaning_intro_text'), style: V4.t(13, height: 1.5, color: V4.soft3)),
            ]),
          ),
          const SizedBox(width: 8),
          Semantics(
            image: true,
            label: trInline('WeaningScreens.tsx', 'Ana və körpə qucaqlaşır'),
            child: SvgPicture.string(_heroArt, width: 104, height: 112),
          ),
        ]),
      ),
      if (local.continueBF) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 14, 14),
          decoration: BoxDecoration(color: const V4Auto(0xFFE6F5EA), borderRadius: BorderRadius.circular(24)),
          child: Row(children: [
            const V4IconTile(svg: _icHeart, size: 40, radius: 14, tint: V4.white, ink: V4.greenInk, iconSize: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(wt('weaning_continue_active_title'), style: V4.t(14, weight: FontWeight.w700, color: const V4Auto(0xFF1F5C32), height: 1.3)),
                const SizedBox(height: 2),
                Text(wt('weaning_continue_active_text'), style: V4.t(12, color: const V4Auto(0xFF2F6B40), height: 1.4)),
              ]),
            ),
            const SizedBox(width: 12),
            V4Button(
              label: wt('weaning_continue_undo'),
              height: 44,
              expand: false,
              fontSize: 13,
              bg: V4.white,
              fg: const V4Auto(0xFF1F5C32),
              onTap: () => _setContinue(false),
            ),
          ]),
        ),
      ],
      const SizedBox(height: 12),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < principles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: V4Card(
              radius: 22,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
              child: Column(children: [
                V4IconTile(svg: principles[i].$2, size: 40, radius: 14, tint: principles[i].$3, ink: principles[i].$4, iconSize: 20),
                const SizedBox(height: 8),
                Text(wt(principles[i].$1), textAlign: TextAlign.center, style: V4.t(12, weight: FontWeight.w600, height: 1.3)),
              ]),
            ),
          ),
        ],
      ]),
      const SizedBox(height: 16),
      ctx.plan != null
          ? WBtn(label: wt('weaning_cta_open_plan'), onTap: () => ctx.go('hub', reset: true))
          : WBtn(
              label: wt('weaning_cta_build'),
              onTap: () => ctx.go('ready'),
              leading: const V4Svg('<path d="M5 4h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM16 2v4M8 2v4M3 10h18"/>',
                  size: 18, color: V4.onPrimary, strokeWidth: 2),
            ),
      const SizedBox(height: 26),
      Semantics(header: true, child: Text(wt('weaning_read_first'), style: V4.t(18, weight: FontWeight.w600, height: 1.3))),
      const SizedBox(height: 12),
      V4Card(
        radius: 24,
        padding: EdgeInsets.zero,
        clip: true,
        child: Column(children: [
          for (var i = 0; i < guides.length; i++)
            Tap(
              label: wt(guides[i].$1),
              onTap: () => ctx.go(guides[i].$2),
              excludeSemantics: true,
              child: Container(
                constraints: const BoxConstraints(minHeight: 64),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  border: i == guides.length - 1 ? null : const Border(bottom: BorderSide(color: V4Auto(0xFFF4ECEC))),
                ),
                child: Row(children: [
                  V4IconTile(svg: guides[i].$4, size: 42, radius: 14, tint: guides[i].$5, ink: guides[i].$6, iconSize: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(wt(guides[i].$1), style: V4.t(14, weight: FontWeight.w600, height: 1.3)),
                      const SizedBox(height: 2),
                      Text(guides[i].$3, style: V4.t(12, color: V4.soft2, height: 1.3)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  const V4Svg('<path d="M9 6l6 6-6 6"/>', size: 18, color: V4.faint),
                ]),
              ),
            ),
        ]),
      ),
      if (!local.continueBF) ...[
        const SizedBox(height: 12),
        WCard(children: [
          _h3(context, wt('weaning_continue_title')),
          _p(context, wt('weaning_continue_text')),
          WBtn(label: wt('weaning_continue_btn'), ghost: true, small: true, onTap: () => _setContinue(true)),
        ]),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
        child: Text(wt('weaning_sources'), style: V4.t(11, height: 1.5, color: V4.soft)),
      ),
    ]);
  }
}

// ── Readiness ────────────────────────────────────────────────────────────────────────────────
class ReadyScreen extends StatelessWidget {
  const ReadyScreen({super.key, required this.ctx});
  final WeaningCtx ctx;

  Readiness _with(Readiness r, {Object? sick = _same, Object? change = _same, Object? allergy = _same, List<String>? reasons}) => Readiness(
        sick: identical(sick, _same) ? r.sick : sick as bool?,
        change: identical(change, _same) ? r.change : change as bool?,
        allergy: identical(allergy, _same) ? r.allergy : allergy as bool?,
        reasons: reasons ?? r.reasons,
      );

  @override
  Widget build(BuildContext context) {
    final r = ctx.local.readiness;
    final v = readinessVerdict(ctx.ageMonths, r);
    final canAsk = ctx.ageMonths != null && v.canPlan;
    final answered = readinessAnswered(r);
    void set(String k, bool val) => ctx.update((s) => s.copyWith(
        readiness: k == 'sick'
            ? _with(s.readiness, sick: val)
            : k == 'change'
                ? _with(s.readiness, change: val)
                : _with(s.readiness, allergy: val)));
    void toggleReason(String id) => ctx.update((s) {
          final has = s.readiness.reasons.contains(id);
          return s.copyWith(readiness: _with(s.readiness, reasons: has ? s.readiness.reasons.where((x) => x != id).toList() : [...s.readiness.reasons, id]));
        });
    bool? value(String k) => k == 'sick' ? r.sick : k == 'change' ? r.change : r.allergy;
    Widget yn(String k, String q, [String? help]) => Semantics(
          container: true,
          label: wt(q),
          child: WCard(key: ValueKey('weaning-q-$k'), children: [
            _lab(context, wt(q)),
            if (help != null) _p(context, wt(help)),
            WrapRow(gap: 8, children: [
              WChip(key: ValueKey('weaning-q-$k-yes'), label: wt('weaning_yes'), pressed: value(k) == true, onTap: () => set(k, true)),
              WChip(key: ValueKey('weaning-q-$k-no'), label: wt('weaning_no'), pressed: value(k) == false, onTap: () => set(k, false)),
            ]),
          ]),
        );
    return _Wean(children: [
      WCard(children: [
        _kv(context, [
          (
            wt('weaning_child'),
            ctx.ageMonths == null ? ctx.childName : wf('weaning_from_profile', {'name': ctx.childName, 'age': wf('weaning_age_months', {'n': ctx.ageMonths})}),
          ),
        ]),
      ]),
      if (canAsk) ...[
        yn('sick', 'weaning_q_sick'),
        yn('change', 'weaning_q_change', 'weaning_q_change_help'),
        yn('allergy', 'weaning_q_allergy'),
        WCard(children: [
          _lab(context, wt('weaning_reason_title')),
          _p(context, wt('weaning_reason_help')),
          WrapRow(gap: 8, children: [
            for (final id in reasons) WChip(label: wt('weaning_reason_$id'), pressed: r.reasons.contains(id), onTap: () => toggleReason(id)),
          ]),
        ]),
      ],
      if (canAsk && r.reasons.contains('pregnant')) WAlert(tone: 'sky', title: wt('weaning_pregnant_title'), children: [Text(wt('weaning_pregnant_text'))]),
      if (canAsk && r.allergy == true) WAlert(tone: 'amber', title: wt('weaning_allergy_title'), children: [Text(wt('weaning_allergy_text'))]),
      if (answered || !canAsk) WAlert(tone: v.tone, title: wt(v.title), children: [Text(wt(v.text))]),
      v.canPlan
          ? WBtn(label: wt(v.delay != 0 ? 'weaning_ready_continue_delay' : 'weaning_ready_continue'), disabled: !answered, onTap: () => ctx.go('builder'))
          : WBtn(label: wt('weaning_read_nutrition'), ghost: true, onTap: () => ctx.go('nutrition')),
    ]);
  }
}

const Object _same = Object();

// ── Plan builder ─────────────────────────────────────────────────────────────────────────────
class BuilderScreen extends StatefulWidget {
  const BuilderScreen({super.key, required this.ctx});
  final WeaningCtx ctx;
  @override
  State<BuilderScreen> createState() => _BuilderScreenState();
}

class _BuilderScreenState extends State<BuilderScreen> {
  String _startChoice = 'recommended';

  @override
  Widget build(BuildContext context) {
    final ctx = widget.ctx;
    final a = context.a;
    final feeds = ctx.local.feeds, pace = ctx.local.pace, nightMode = ctx.local.nightMode;
    final v = readinessVerdict(ctx.ageMonths, ctx.local.readiness);
    if (!v.canPlan) return ReadyScreen(ctx: ctx);
    final delay = _startChoice == 'recommended' ? v.delay : 0;
    final start = addDaysToDay(ctx.today, delay);
    final steps = planStepCount(feeds, nightMode);
    Feeds patch(Feeds f, String k, Object value) => Feeds(
          morning: k == 'morning' ? value as bool : f.morning,
          day: k == 'day' ? value as num : f.day,
          nap: k == 'nap' ? value as bool : f.nap,
          bedtime: k == 'bedtime' ? value as bool : f.bedtime,
          night: k == 'night' ? value as num : f.night,
        );
    void setFeed(String k, Object value) => ctx.update((s) => s.copyWith(feeds: patch(s.feeds, k, value)));
    Widget row(String k, FeedType icon) {
      final label = wt('weaning_feed_$k');
      final isCount = k == 'day' || k == 'night';
      final count = k == 'day' ? feeds.day : feeds.night;
      final on = k == 'morning' ? feeds.morning : k == 'nap' ? feeds.nap : feeds.bedtime;
      Widget stepBtn(String text, String lbl, bool disabled, VoidCallback onTap, String key) => Tap(
            key: ValueKey(key),
            label: lbl,
            enabled: !disabled,
            onTap: onTap,
            excludeSemantics: true,
            child: Opacity(
              opacity: disabled ? 0.4 : 1,
              child: Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: a.surfaceSoft, borderRadius: BorderRadius.circular(10)),
                child: Text(text, style: css(18, color: a.ink, height: 1.2)),
              ),
            ),
          );
      return Container(
        key: ValueKey('weaning-feed-$k'),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(border: k == 'night' ? null : Border(bottom: BorderSide(color: a.line))),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${feedIcons[icon]} $label', style: css(13, weight: FontWeight.w700, color: a.ink)),
              Text(wt('weaning_feed_${k}_sub'), style: css(11.5, color: a.inkSoft)),
            ]),
          ),
          const SizedBox(width: 10),
          if (isCount)
            Row(mainAxisSize: MainAxisSize.min, children: [
              stepBtn('−', wt('weaning_decrease'), count <= 0, () => setFeed(k, math.max(0, count - 1)), 'weaning-$k-minus'),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 22),
                child: Text(jsNumberToString(count), textAlign: TextAlign.center, style: css(13, weight: FontWeight.w800, color: a.ink)),
              ),
              const SizedBox(width: 10),
              stepBtn('+', wt('weaning_increase'), count >= feedMax[k]!, () => setFeed(k, math.min(feedMax[k]!, count + 1)), 'weaning-$k-plus'),
            ])
          else
            _Toggle(key: ValueKey('weaning-$k-toggle'), pressed: on, label: label, onToggle: () => setFeed(k, !on)),
        ]),
      );
    }

    void make() {
      final plan = createPlan(feeds: feeds, pace: pace, nightMode: nightMode, start: start, childId: ctx.childId);
      ctx.setPlan(plan);
      ctx.toast(wt(ctx.isPremium ? 'weaning_plan_created_premium' : 'weaning_plan_created_free'), success: true);
      ctx.go('hub', reset: true);
    }

    return _Wean(children: [
      WCard(children: [
        _h3(context, wt('weaning_builder_q')),
        _p(context, wt('weaning_builder_help')),
        Column(children: [row('morning', 'morning'), row('day', 'day'), row('nap', 'nap'), row('bedtime', 'bedtime'), row('night', 'night')]),
      ]),
      WCard(children: [
        _lab(context, wt('weaning_pace')),
        WrapRow(gap: 8, children: [
          for (final p in paces)
            WChip(key: ValueKey('weaning-pace-$p'), label: wt('weaning_pace_$p'), sub: wt('weaning_pace_${p}_sub'), pressed: pace == p, onTap: () => ctx.update((s) => s.copyWith(pace: p))),
        ]),
        _small(context, wf('weaning_no_cold_turkey', {'n': minDays})),
      ]),
      if (feeds.night > 0)
        WCard(children: [
          _lab(context, wt('weaning_night_title')),
          WrapRow(gap: 8, children: [
            for (final m in const ['last', 'separate'])
              WChip(label: wt(m == 'last' ? 'weaning_night_last' : 'weaning_night_separate'), pressed: nightMode == m, onTap: () => ctx.update((s) => s.copyWith(nightMode: m))),
          ]),
          _small(context, wt('weaning_night_help')),
        ]),
      if (v.delay > 0)
        WCard(children: [
          _lab(context, wt('weaning_start')),
          WrapRow(gap: 8, children: [
            WChip(
              label: wf('weaning_start_recommended', {'date': ctx.fmt(addDaysToDay(ctx.today, v.delay))}),
              pressed: _startChoice == 'recommended',
              onTap: () => setState(() => _startChoice = 'recommended'),
            ),
            WChip(label: wt('weaning_start_today'), pressed: _startChoice == 'today', onTap: () => setState(() => _startChoice = 'today')),
          ]),
        ]),
      WCard(children: [
        _kv(context, [
          (wt('weaning_steps_count'), jsNumberToString(steps)),
          (wt('weaning_duration'), wf('weaning_weeks', {'n': planWeeks(feeds, nightMode, pace)})),
          (wt('weaning_start'), delay != 0 ? '${ctx.fmt(start)} ${wt('weaning_start_delay_note')}' : ctx.fmt(start)),
        ]),
      ]),
      WBtn(key: const ValueKey('weaning-make-plan'), label: wt('weaning_make_plan'), disabled: steps == 0, onTap: make),
    ]);
  }
}

// ── Plan hub ─────────────────────────────────────────────────────────────────────────────────
class _Ring extends StatelessWidget {
  const _Ring({required this.done, required this.total});
  final int done;
  final int total;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    // SVG viewBox 84, r = 34, stroke 10: the stroke centre circle is 78 wide.
    return Semantics(
      label: '$done/$total',
      child: SizedBox(
        width: 84,
        height: 84,
        child: Center(
          child: ARing(
            progress: total != 0 ? done / total : 0,
            size: 78,
            strokeWidth: 10,
            trackColor: a.surfaceSoft,
            fillColor: a.coral,
            drawIn: false,
            mirrorInRtl: false,
            child: Text('$done/$total', style: css(16, weight: FontWeight.w800, height: 1, color: a.ink)),
          ),
        ),
      ),
    );
  }
}

class Timeline extends StatelessWidget {
  const Timeline({super.key, required this.ctx, required this.plan});
  final WeaningCtx ctx;
  final WeaningPlan plan;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    Widget st(String state, Widget dot, String title, String sub, VoidCallback onTap, bool last, {Key? key}) {
      final cur = state == 'cur';
      return Tap(
        key: key,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.only(bottom: last ? 0 : 12),
          child: Stack(children: [
            if (!last)
              PositionedDirectional(start: 16, top: 30, bottom: -12, child: Container(width: 2, color: a.lineStrong)),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: state == 'done' ? a.green1 : cur ? a.coral : a.surface,
                  border: Border.all(color: state == 'done' ? a.greenInk : cur ? a.coral : a.lineStrong, width: 2),
                ),
                child: DefaultTextStyle.merge(
                  style: css(13, weight: FontWeight.w800, height: 1.2, color: state == 'done' ? a.greenInk : cur ? const Color(0xFFFFFFFF) : a.ink),
                  child: dot,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: a.surface,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: a.cardShadow,
                    border: cur ? Border.all(color: a.coral, width: 2) : null,
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: css(13.5, weight: FontWeight.w700, color: a.ink)),
                    Text(sub, style: css(11.5, color: a.inkSoft)),
                  ]),
                ),
              ),
            ]),
          ]),
        ),
      );
    }

    final rows = <Widget>[];
    for (var i = 0; i < plan.steps.length; i++) {
      final s = plan.steps[i];
      final state = stepState(s, ctx.today);
      final last = i == plan.steps.length - 1 && plan.nightMode != 'separate';
      rows.add(st(
        state,
        Text(state == 'done' ? '✓' : '${i + 1}'),
        _stepTitle(s),
        '${ctx.fmt(s.start)} – ${ctx.fmt(addDaysToDay(s.start, s.len - 1))} · ${wf('weaning_days', {'n': s.len})}'
            '${state == 'cur' && plan.status == 'active' ? ' · ${wt('weaning_now')}' : ''}',
        () => ctx.go('step', stepId: s.id),
        last,
        key: ValueKey('weaning-tl-${s.id}'),
      ));
    }
    if (plan.nightMode == 'separate') {
      rows.add(st('future', const Text('🌙'), wt('weaning_link_night'), wt('weaning_night_later_sub'), () => ctx.go('night'), true));
    }
    return Column(key: const ValueKey('weaning-timeline'), crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class HubScreen extends StatelessWidget {
  const HubScreen({super.key, required this.ctx});
  final WeaningCtx ctx;

  @override
  Widget build(BuildContext context) {
    final plan = ctx.plan;
    if (plan == null) return IntroScreen(ctx: ctx);
    final a = context.a;
    final today = ctx.today, isPremium = ctx.isPremium;
    final total = plan.steps.length;
    final dn = doneCount(plan);
    final s = currentStep(plan);
    void save(WeaningPlan next) => ctx.setPlan(next);

    void complete() {
      final next = completeCurrent(plan, today);
      save(next);
      final n = currentStep(next);
      ctx.toast(n != null ? wf('weaning_toast_next', {'label': stepLabel(n), 'date': ctx.fmt(n.start)}) : wt('weaning_toast_all_done'), success: true);
    }

    void begin() {
      save(startNow(plan, today));
      if (s != null) ctx.toast(wf('weaning_toast_started', {'label': stepLabel(s)}), success: true);
    }

    void resume() {
      final r = resumePlan(plan, today);
      save(r.plan);
      ctx.toast(wt(r.shifted ? 'weaning_toast_resumed_dates' : 'weaning_toast_resumed'), success: true);
    }

    void togglePause() {
      if (plan.status == 'paused') return resume();
      save(pausePlan(plan, 'manual'));
      ctx.toast(wt('weaning_toast_paused'));
    }

    void sharePartner() {
      final step = s ?? plan.steps.last;
      ctx.share(wt('weaning_partner_share_title'), '${stepLabel(step)}: ${wt(_ftKey(step.type, '_swap'))}\n${_partnerHint(step.type)}');
    }

    Future<void> cancel() async {
      if (!await ctx.confirm(wt('weaning_cancel_confirm'))) return;
      save(cancelPlan(plan));
      ctx.toast(wt('weaning_toast_cancelled'));
      ctx.go('intro', reset: true);
    }

    Widget todayCard;
    if (plan.status == 'paused') {
      final doctor = plan.pauseReason == 'doctor';
      todayCard = WAlert(tone: doctor ? 'red' : 'amber', title: wt(doctor ? 'weaning_paused_doctor_title' : 'weaning_paused_manual_title'), children: [
        Text(wt(doctor ? 'weaning_paused_doctor_text' : 'weaning_paused_manual_text')),
        WBtn(label: wt(doctor ? 'weaning_resume_doctor' : 'weaning_resume'), ghost: true, small: true, onTap: resume),
      ]);
    } else if (s == null) {
      todayCard = WAlert(tone: 'mint', title: wt('weaning_all_done'), children: [
        WBtn(label: wt('weaning_finish_card_btn'), small: true, onTap: () => ctx.go('finish')),
      ]);
    } else if (stepState(s, today) == 'future') {
      final idx = currentStepIndex(plan);
      final prev = idx > 0 ? plan.steps[idx - 1] : null;
      todayCard = prev != null
          ? WCard(children: [
              WPill('✓ ${stepLabel(prev)}', tone: 'mint'),
              _h3(context, wf('weaning_next', {'label': _stepTitle(s)})),
              _p(context, isPremium ? wf('weaning_next_text', {'date': ctx.fmt(s.start)}) : wt('weaning_next_text_free')),
              canStartNow(plan, today)
                  ? WBtn(label: wt('weaning_start_now'), ghost: true, small: true, onTap: begin)
                  : _small(context, wf('weaning_earliest', {'date': ctx.fmt(addDaysToDay(prev.start, minDays)), 'n': minDays})),
            ])
          : WCard(children: [
              if (isPremium) WPill(wf('weaning_starts_on', {'date': ctx.fmt(s.start)}), tone: 'sky'),
              _h3(context, wf('weaning_starts_in', {'n': daysBetween(today, s.start)})),
              _p(context, wt('weaning_prepare')),
            ]);
    } else {
      final day = stepDay(s, today);
      final ready = canComplete(s, today);
      todayCard = KeyedSubtree(
        key: const ValueKey('weaning-today'),
        child: WCard(children: [
          WPill(wf('weaning_step_day', {'day': day, 'len': s.len})),
          _h3(context, wf('weaning_replacing', {'label': _stepTitle(s)})),
          Text.rich(TextSpan(style: css(13, color: a.bodyText), children: [
            TextSpan(text: wt('weaning_swap_label'), style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: ' ${wt(_ftKey(s.type, '_swap'))}'),
          ])),
          WrapRow(gap: 8, children: [
            WBtn(key: const ValueKey('weaning-how'), label: wt('weaning_how'), small: true, onTap: () => ctx.go('step', stepId: s.id)),
            WBtn(key: const ValueKey('weaning-complete'), label: wt('weaning_complete'), ghost: true, small: true, disabled: !ready, onTap: complete),
          ]),
          if (!ready) _small(context, wf('weaning_complete_wait', {'date': ctx.fmt(nextUnlockDay(s))})),
        ]),
      );
    }

    Widget tile(String ic, String label, VoidCallback onTap, {Key? key}) => Tap(
          key: key,
          label: label,
          onTap: onTap,
          excludeSemantics: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(22), boxShadow: V4.cardShadow),
            child: Column(children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: V4.coralTint, borderRadius: BorderRadius.circular(14)),
                child: Text(ic, style: css(19, height: 1.2)),
              ),
              const SizedBox(height: 8),
              Text(label, textAlign: TextAlign.center, style: V4.t(12, weight: FontWeight.w600, height: 1.3)),
            ]),
          ),
        );

    return _Wean(children: [
      WCard(children: [
        Row(children: [
          _Ring(done: dn, total: total),
          const SizedBox(width: 14),
          Expanded(
            child: Gap(gap: 4, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(wt(plan.pace == 'gentle' ? 'weaning_plan_gentle' : 'weaning_plan_medium'), style: css(15, weight: FontWeight.w700, color: a.ink)),
              if (isPremium) _p(context, '${ctx.fmt(plan.steps.first.start)} – ${ctx.fmt(planLastDay(plan))}'),
              isPremium ? WPill('🔔 ${wt('weaning_reminders_on')}', tone: 'sky') : WPill('🔔 ${wt('weaning_reminders_premium')}', tone: 'prem'),
            ]),
          ),
        ]),
      ]),
      todayCard,
      WBtn(key: const ValueKey('weaning-checkin'), label: '📝 ${wt('weaning_checkin_btn')}', ghost: true, onTap: () => ctx.go('checkin'), trailing: _freePill()),
      _sec(context, wt('weaning_plan_section'), isPremium ? null : _premiumPill(context)),
      isPremium
          ? Timeline(ctx: ctx, plan: plan)
          : PremiumBlurGate(
              feature: 'weaning_plan',
              title: wt('weaning_lock_title'),
              subtitle: wt('weaning_lock_text'),
              cta: wt('weaning_lock_cta'),
              forceLock: true,
              child: Timeline(ctx: ctx, plan: plan),
            ),
      _sec(context, wt('weaning_guide_section'), _freePill()),
      Grid(columns: 3, gap: 8, children: [
        tile('🥛', wt('weaning_tile_nutrition'), () => ctx.go('nutrition')),
        tile('💗', wt('weaning_tile_mother'), () => ctx.go('mother')),
        tile('🚫', wt('weaning_tile_myths'), () => ctx.go('myths')),
        tile('🌙', wt('weaning_tile_night'), () => ctx.go('night')),
        tile('👨', wt('weaning_tile_partner'), sharePartner),
        if (plan.status != 'finished')
          tile(plan.status == 'paused' ? '▶️' : '⏸️', wt(plan.status == 'paused' ? 'weaning_resume' : 'weaning_tile_pause'), togglePause, key: const ValueKey('weaning-pause')),
      ]),
      if (plan.status != 'finished') WBtn(key: const ValueKey('weaning-cancel'), label: wt('weaning_cancel_plan'), ghost: true, small: true, onTap: () => unawaited(cancel())),
      _small(context, wt('weaning_disclaimer')),
    ]);
  }
}

// ── Step detail ──────────────────────────────────────────────────────────────────────────────
class StepScreen extends StatelessWidget {
  const StepScreen({super.key, required this.ctx});
  final WeaningCtx ctx;
  @override
  Widget build(BuildContext context) {
    final plan = ctx.plan;
    WeaningStep? s;
    if (plan != null) {
      for (final x in plan.steps) {
        if (x.id == ctx.stepId) s = x;
      }
      s ??= currentStep(plan);
    }
    if (plan == null || s == null) return HubScreen(ctx: ctx);
    final step = s;
    void extend() {
      ctx.setPlan(extendStep(plan, step.id, extendStepDays));
      ctx.toast(wt('weaning_toast_extended'), success: true);
    }

    return _Wean(children: [
      WCard(children: [_h3(context, '${feedIcons[step.type]} ${wt('weaning_swap_title')}'), _p(context, wt(_ftKey(step.type, '_swap')))]),
      WCard(children: [
        _h3(context, wt('weaning_how_title')),
        _list([
          for (final i in const [1, 2, 3]) _li(context, '•', Text(wt(_ftKey(step.type, '_tip$i')))),
          _li(context, '🤲', Text(wt('weaning_first_days'))),
        ]),
      ]),
      WCard(children: [
        _h3(context, wt('weaning_cries_title')),
        _list([for (final i in const [1, 2, 3]) _li(context, '$i', Text(wt('weaning_cries_$i')))]),
      ]),
      WCard(children: [
        _h3(context, '👨 ${wt('weaning_partner_title')}'),
        _p(context, _partnerHint(step.type)),
        WBtn(
          key: const ValueKey('weaning-partner-send'),
          label: wt('weaning_partner_send'),
          ghost: true,
          small: true,
          onTap: () => ctx.share(wt('weaning_partner_share_title'), '${stepLabel(step)}: ${wt(_ftKey(step.type, '_swap'))}\n${_partnerHint(step.type)}'),
        ),
      ]),
      if (step.status != 'done' && plan.status != 'finished') WBtn(key: const ValueKey('weaning-extend'), label: wt('weaning_extend'), ghost: true, small: true, onTap: extend),
    ]);
  }
}

// ── Daily check-in ───────────────────────────────────────────────────────────────────────────
class CheckinScreen extends StatefulWidget {
  const CheckinScreen({super.key, required this.ctx});
  final WeaningCtx ctx;
  @override
  State<CheckinScreen> createState() => _CheckinScreenState();
}

class _CheckinScreenState extends State<CheckinScreen> {
  CheckinAnswers _c = emptyCheckin;

  void _set(CheckinAnswers next) => setState(() => _c = next);

  void _submit() {
    final ctx = widget.ctx;
    final res = evaluateCheckin(_c);
    final p = ctx.plan;
    final plan = p != null && (p.status == 'active' || p.status == 'paused') ? p : null;
    final stored = makeCheckin(_c, res, p?.id);
    final nextPlan = plan != null ? applyCheckin(plan, res) : null;
    ctx.update((s) {
      final base = s.copyWith(checkins: [stored, ...s.checkins], lastResult: res);
      return nextPlan != null && !identical(nextPlan, plan) ? base.copyWith(plan: nextPlan, planDirty: true) : base;
    });
    ctx.go('result');
  }

  @override
  Widget build(BuildContext context) {
    final ctx = widget.ctx;
    final a = context.a;
    Widget opt(List<(String, String)> items, String? value, void Function(String v) set) => WrapRow(gap: 8, children: [
          for (final it in items) WChip(label: wt(it.$2), pressed: value == it.$1, onTap: () => set(it.$1)),
        ]);
    Widget tg(bool value, String l, void Function(bool v) set) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(child: Text(wt(l), style: css(13, color: a.ink))),
            const SizedBox(width: 10),
            _Toggle(key: ValueKey('weaning-ci-$l'), pressed: value, label: wt(l), onToggle: () => set(!value)),
          ]),
        );
    return _Wean(children: [
      WCard(children: [
        _lab(context, '👧 ${wf('weaning_ci_child', {'name': ctx.childName})}'),
        Row(children: [
          for (final m in const [('happy', '😊', 'weaning_ci_mood_happy'), ('ok', '🙂', 'weaning_ci_mood_ok'), ('sad', '😢', 'weaning_ci_mood_sad')]) ...[
            if (m.$1 != 'happy') const SizedBox(width: 6),
            Expanded(
              child: Tap(
                label: wt(m.$3),
                pressed: _c.childMood == m.$1,
                excludeSemantics: true,
                onTap: () => _set(_c.copyWith(childMood: m.$1)),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _c.childMood == m.$1 ? a.peach1 : a.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _c.childMood == m.$1 ? a.coral : a.line, width: 1.5),
                  ),
                  child: Text(m.$2, style: css(22, height: 1.2)),
                ),
              ),
            ),
          ],
        ]),
        _lab(context, wt('weaning_ci_diapers')),
        opt(const [('ok', 'weaning_ci_diapers_ok'), ('few', 'weaning_ci_diapers_few')], _c.diapers, (v) => _set(_c.copyWith(diapers: v))),
        tg(_c.childSick, 'weaning_ci_sick', (v) => _set(_c.copyWith(childSick: v))),
      ]),
      WCard(children: [
        _lab(context, '🤱 ${wt('weaning_ci_breasts')}'),
        opt(const [('none', 'weaning_ci_full_none'), ('some', 'weaning_ci_full_some'), ('much', 'weaning_ci_full_much')], _c.fullness,
            (v) => _set(_c.copyWith(fullness: v))),
        tg(_c.lump, 'weaning_ci_lump', (v) => _set(_c.copyWith(lump: v))),
        tg(_c.red, 'weaning_ci_red', (v) => _set(_c.copyWith(red: v))),
        tg(_c.fever, 'weaning_ci_fever', (v) => _set(_c.copyWith(fever: v))),
      ]),
      WCard(children: [
        _lab(context, '💗 ${wt('weaning_ci_mother')}'),
        opt(const [('good', 'weaning_ci_mother_good'), ('mixed', 'weaning_ci_mother_mixed'), ('low', 'weaning_ci_mother_low')], _c.motherMood,
            (v) => _set(_c.copyWith(motherMood: v))),
      ]),
      WBtn(key: const ValueKey('weaning-ci-save'), label: wt('weaning_ci_save'), disabled: !checkinComplete(_c), onTap: _submit),
      _small(context, wt('weaning_ci_note')),
    ]);
  }
}

class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.ctx});
  final WeaningCtx ctx;
  @override
  Widget build(BuildContext context) {
    final r = ctx.local.lastResult;
    if (r == null) return CheckinScreen(ctx: ctx);
    final plan = ctx.plan;
    return _Wean(children: [
      WAlert(tone: r.tone, title: wt(r.title), children: [
        _list([for (final k in r.items) _li(context, '•', Text(fillEmergencyNumber(wt(k), ctx.emergency)), square: false)]),
      ]),
      if (r.emergency) _Call(ctx: ctx),
      if (plan != null && (r.action == 'extend' || r.action == 'slow'))
        WCard(children: [_h3(context, wt('weaning_res_updated_title')), _p(context, wt('weaning_res_updated_text'))]),
      if (plan != null && r.action == 'offerPause' && plan.status == 'active')
        WBtn(
          label: wt('weaning_res_pause_btn'),
          ghost: true,
          onTap: () {
            ctx.setPlan(pausePlan(plan, 'manual'));
            ctx.toast(wt('weaning_toast_paused'));
            ctx.go('hub', reset: true);
          },
        ),
      if (r.moodLink) WBtn(label: wt('weaning_res_mood_btn'), ghost: true, onTap: () => ctx.openTool('mood-diary')),
      WBtn(label: wt(plan != null ? 'weaning_back_to_plan' : 'weaning_back_to_guide'), onTap: () => ctx.go(plan != null ? 'hub' : 'intro', reset: true)),
    ]);
  }
}

// ── Guides ───────────────────────────────────────────────────────────────────────────────────
class NutritionScreen extends StatelessWidget {
  const NutritionScreen({super.key, required this.ctx});
  final WeaningCtx ctx;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final allergy = ctx.local.readiness.allergy == true;
    final cups = ctx.local.cups.date == ctx.today ? ctx.local.cups.n : 0;
    final ml = cups * cupMl;
    final status = milkStatus(cups);
    void setCups(int n) => ctx.update((s) => s.copyWith(cups: (date: ctx.today, n: math.max(0, math.min(maxCups, n)))));
    final tone = status == 'over' ? 'red' : status == 'good' ? 'mint' : 'sky';
    return _Wean(children: [
      if (allergy)
        WAlert(tone: 'amber', title: wt('weaning_nut_allergy_title'), children: [Text(wt('weaning_nut_allergy_text'))])
      else ...[
        KeyedSubtree(
          key: const ValueKey('weaning-cow-milk'),
          child: WCard(children: [_h3(context, wt('weaning_nut_milk_title')), _p(context, wt('weaning_nut_milk_text'))]),
        ),
        WCard(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: _h3(context, wf('weaning_nut_today', {'ml': ml}))),
            WPill(wt('weaning_nut_status_$status'), tone: tone),
          ]),
          ExcludeSemantics(
            child: WrapRow(gap: 6, children: [
              for (var i = 0; i < maxCups; i++)
                Container(
                  width: 34,
                  height: 42,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: a.surface,
                    border: Border.all(color: i < cups && (i + 1) * cupMl > milkMaxMl ? a.alertInk : a.lineStrong, width: 2),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(10)),
                  ),
                  alignment: Alignment.bottomCenter,
                  // `.a-wean-cup.full::after { height: 75%; background: #f4f1ea }` (literal)
                  child: i < cups ? const FractionallySizedBox(heightFactor: 0.75, widthFactor: 1, child: ColoredBox(color: V4Auto(0xFFF4F1EA))) : null,
                ),
            ]),
          ),
          WrapRow(gap: 8, children: [
            WBtn(label: wt('weaning_nut_cup_minus'), ghost: true, small: true, disabled: cups <= 0, onTap: () => setCups(cups - 1)),
            WBtn(key: const ValueKey('weaning-cup-plus'), label: wt('weaning_nut_cup_plus'), small: true, disabled: cups >= maxCups, onTap: () => setCups(cups + 1)),
          ]),
          if (status == 'over') WAlert(key: const ValueKey('weaning-milk-over'), tone: 'red', title: wt('weaning_nut_status_over'), children: [Text(wt('weaning_nut_over_warn'))]),
          _small(context, wt('weaning_nut_target')),
        ]),
      ],
      WCard(children: [
        _h3(context, wt('weaning_nut_iron_title')),
        _list([
          for (final (i, ic) in const ['🥩', '🫘', '🥣', '💧'].indexed) _li(context, ic, Text(wt('weaning_nut_iron_${i + 1}'))),
        ]),
        WBtn(
          label: wt('weaning_nut_solid_btn'),
          ghost: true,
          small: true,
          onTap: () => ctx.openTool('solid-food-guide'),
          trailing: ctx.isPremium ? null : _premiumPill(context),
        ),
      ]),
      _small(context, wt('weaning_disclaimer')),
    ]);
  }
}

class MotherScreen extends StatelessWidget {
  const MotherScreen({super.key, required this.ctx});
  final WeaningCtx ctx;
  @override
  Widget build(BuildContext context) => _Wean(children: [
        WCard(children: [
          _h3(context, wt('weaning_mother_body_title')),
          _list([for (final i in const [1, 2, 3]) _li(context, '$i', Text(wt('weaning_mother_body_$i')))]),
        ]),
        WCard(children: [
          _h3(context, wt('weaning_mother_feel_title')),
          _p(context, wt('weaning_mother_feel_text')),
          WBtn(label: wt('weaning_mother_mood_btn'), ghost: true, small: true, onTap: () => ctx.openTool('mood-diary'), trailing: _freePill()),
        ]),
        WAlert(tone: 'red', title: wt('weaning_mother_doctor_title'), children: [
          Text(fillEmergencyNumber(wt('weaning_mother_doctor_text'), ctx.emergency)),
          _Call(ctx: ctx),
        ]),
        WCard(children: [_h3(context, wt('weaning_mother_bind_title')), _p(context, wt('weaning_mother_bind_text'))]),
        _small(context, wt('weaning_disclaimer')),
      ]);
}

const int _mythCount = 7;

class MythsScreen extends StatelessWidget {
  const MythsScreen({super.key, required this.ctx});
  final WeaningCtx ctx;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final myths = [for (var i = 1; i <= _mythCount; i++) (wt('weaning_myth_$i'), wt('weaning_myth_${i}_fact'))];
    return _Wean(children: [
      _small(context, wt('weaning_myths_intro')),
      for (final (i, m) in myths.indexed)
        Container(
          key: ValueKey('weaning-myth-$i'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(18), boxShadow: a.cardShadow),
          child: Gap(gap: 6, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('🚫', style: css(13)),
              const SizedBox(width: 8),
              Expanded(child: Text(m.$1, style: css(13, weight: FontWeight.w700, color: a.ink))),
            ]),
            Padding(padding: const EdgeInsetsDirectional.only(start: 26), child: Text(m.$2, style: css(12.5, color: a.bodyText))),
          ]),
        ),
      WBtn(
        label: wt('weaning_myths_share'),
        ghost: true,
        onTap: () => ctx.share(wt('weaning_myths_title'), myths.map((m) => '🚫 ${m.$1}\n${m.$2}').join('\n\n')),
      ),
    ]);
  }
}

class NightScreen extends StatelessWidget {
  const NightScreen({super.key, required this.ctx});
  final WeaningCtx ctx;
  @override
  Widget build(BuildContext context) => _Wean(children: [
        WCard(children: [_h3(context, wt('weaning_night_sep_title')), _p(context, wt('weaning_night_sep_text'))]),
        WCard(children: [
          _h3(context, wt('weaning_night_stages_title')),
          _list([
            for (final i in const [1, 2, 3])
              _li(
                context,
                '$i',
                Text.rich(TextSpan(children: [
                  TextSpan(text: wt('weaning_night_stage${i}_title'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: ' ${wt('weaning_night_stage${i}_text')}'),
                ])),
              ),
          ]),
        ]),
        WAlert(tone: 'amber', title: wt('weaning_night_nocry_title'), children: [Text(wt('weaning_night_nocry_text'))]),
        WBtn(label: wt('weaning_night_sleep_btn'), ghost: true, small: true, onTap: () => ctx.openTool('sleep-training')),
      ]);
}

class FinishScreen extends StatelessWidget {
  const FinishScreen({super.key, required this.ctx});
  final WeaningCtx ctx;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final plan = ctx.plan;
    final from = plan != null ? plan.steps.first.start : ctx.today;
    final to = plan != null && plan.status == 'finished' ? isoDay(jsParseDate(plan.updatedAt) ?? DomainClock.now()) : ctx.today;
    final heroKey = ctx.childGender == 'girl'
        ? 'weaning_finish_hero_girl'
        : ctx.childGender == 'boy'
            ? 'weaning_finish_hero_boy'
            : 'weaning_finish_hero_other';
    return _Wean(children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: a.peach1, borderRadius: BorderRadius.circular(24)),
        child: Gap(gap: 8, children: [
          Text(wf(heroKey, {'name': ctx.childName}), style: css(22, weight: FontWeight.w800, height: 1.15, em: -0.02, color: a.ink)),
          Text(wf('weaning_finish_range', {'from': ctx.fmt(from), 'to': ctx.fmt(to)}), style: css(13, color: a.bodyText)),
        ]),
      ),
      WCard(children: [
        _h3(context, wt('weaning_finish_memory_title')),
        _p(context, wt('weaning_finish_memory_text')),
        WBtn(label: wt('weaning_finish_album_btn'), small: true, onTap: () => ctx.openTool('baby-album')),
      ]),
      WCard(children: [_h3(context, wt('weaning_finish_next_title')), _p(context, wt('weaning_finish_next_text'))]),
      WCard(children: [_h3(context, wt('weaning_finish_relact_title')), _p(context, wt('weaning_finish_relact_text'))]),
    ]);
  }
}

/// `<a href="tel:…">` through the safety strip's launcher.
void Function(String number) weaningCall(WidgetRef ref) => (number) => unawaited(ref.read(safetyCallLauncherProvider)(Uri(scheme: 'tel', path: number)));
