// Ported from: src/components/onboarding/OnboardingFrame.tsx, src/styles/onboarding.css
//
// `.onboarding` scope: its own palette (`--onb-*` → OnboardingTokens), Inter 15px / 1.55, max width 480,
// header (back or brand mark, progress bar, n/total), scrolling content and an optional bordered footer.
// The content scroll resets to the top and the heading takes focus on every step change.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import 'onboarding_i18n.dart';

/// v4 "Yeni Dizayn" palette and type of the onboarding scope. Colours come from the theme tokens (`context.a`), so
/// light renders the v4 artboard hexes and dark stays readable.
abstract final class OnbStyle {
  /// Kept for callers: the v4 primary button text colour (white on coral).
  static const Color primaryInk = V4.white;

  /// `.onb-error` border, now the v4 coral text colour.
  static const Color errorBorder = V4.primaryText;

  /// The onboarding palette mapped onto the v4 tokens: `bg` = soft field fill, `surface` = white card, `ink`,
  /// `muted` (#6B5A56), `line` (#F1E7E8), `soft` = coral tint, `accent` = coral, `ok` = green ink.
  static OnboardingTokens of(BuildContext context) {
    final a = context.a;
    return OnboardingTokens(
      bg: AV4.fieldFill(context, inCard: true),
      surface: a.surface,
      ink: a.ink,
      muted: AV4.soft2(context),
      line: a.line,
      soft: a.coralSoft,
      accent: a.coral,
      ok: a.ok,
    );
  }

  /// Text drawn straight on the page (not inside a white card).
  static Color onBg(BuildContext context) => context.a.onBg;
  static Color onBgSoft(BuildContext context) => AV4.dark(context) ? context.a.onBgSoft : V4.soft2;

  /// Base text: Plus Jakarta Sans (Noto Sans Arabic for ar), 15px, line-height 1.5.
  static TextStyle base(BuildContext context) {
    final tokens = AnacanTokens.of(context);
    return TextStyle(
      fontFamily: tokens.arabic ? AFonts.notoArabic : AFonts.ui,
      fontFamilyFallback: tokens.arabic ? AFonts.scopeArabicFallback : AFonts.scopeFallback,
      fontSize: 15,
      height: 1.5,
      leadingDistribution: TextLeadingDistribution.even,
      color: onBg(context),
      fontWeight: FontWeight.w500,
    );
  }

  /// v4 page title: 26px w600 (-.01em); 22-26 by width.
  static TextStyle h1(BuildContext context, {double vw = 6.6, double max = 26}) {
    final width = MediaQuery.sizeOf(context).width;
    final size = (width * vw / 100).clamp(22.0, max);
    return AV4.text(size, weight: FontWeight.w600, ls: -0.01, height: 1.25, color: onBg(context));
  }

  /// Sub copy: 14px #6B5A56.
  static TextStyle sub(BuildContext context) =>
      AV4.text(14, weight: FontWeight.w500, height: 1.5, color: onBgSoft(context));

  /// Small note: 12px soft.
  static TextStyle note(BuildContext context) =>
      AV4.text(12, weight: FontWeight.w500, height: 1.5, color: onBgSoft(context));

  /// `@media (max-width: 360px)`.
  static bool narrow(BuildContext context) => MediaQuery.sizeOf(context).width <= 360;

  /// `@media (max-height: 700px)`.
  static bool short(BuildContext context) => MediaQuery.sizeOf(context).height <= 700;

  /// v4 page gutter.
  static double inline(BuildContext context) => narrow(context) ? 16 : 20;

  /// The v4 main action shadow `0 12px 28px rgba(217,58,64,.35)`.
  static final List<BoxShadow> buttonShadow = [v4Shadow(12, 28, const V4Auto(0x59D93A40))];
}

/// `.onb-spinner` (lucide Loader2, 1 s linear rotation).
class OnbSpinner extends StatefulWidget {
  const OnbSpinner({super.key, this.size = 18, this.color});
  final double size;
  final Color? color;
  @override
  State<OnbSpinner> createState() => _OnbSpinnerState();
}

class _OnbSpinnerState extends State<OnbSpinner> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (animationsDisabled(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _c,
    child: AIcon(AIcons.loaderCircle, size: widget.size, color: widget.color),
  );
}

/// `OnboardingButton`: `.onb-primary` / `.onb-secondary`.
class OnboardingButton extends StatelessWidget {
  const OnboardingButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.disabled = false,
    this.busy = false,
    this.secondary = false,
    this.testId,
  });
  final String label;
  final VoidCallback onPressed;
  final bool disabled;
  final bool busy;
  final bool secondary;

  /// `data-testid` (kept as the widget key for tests).
  final String? testId;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final off = disabled || busy;
    // v4: primary = solid coral pill 60 (coral shadow), white 16 w600; secondary = coral text link.
    final fg = secondary ? a.coralText : a.onCoral;
    Widget body = Container(
      width: double.infinity,
      constraints: BoxConstraints(minHeight: secondary ? 46 : 60),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: secondary
          ? null
          : BoxDecoration(
              color: a.coral,
              borderRadius: BorderRadius.circular(30),
              boxShadow: off ? null : OnbStyle.buttonShadow,
            ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy) ...[OnbSpinner(color: fg), const SizedBox(width: 8)],
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: AV4.text(secondary ? 14 : 16, weight: FontWeight.w600, color: fg, height: 1.3),
            ),
          ),
        ],
      ),
    );
    if (off) body = Opacity(opacity: 0.45, child: body);
    return Semantics(
      key: testId == null ? null : ValueKey(testId),
      button: true,
      enabled: !off,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: off ? null : onPressed, child: body),
    );
  }
}

/// `OnboardingFrame`.
class OnboardingFrame extends ConsumerStatefulWidget {
  const OnboardingFrame({
    super.key,
    required this.language,
    required this.step,
    required this.child,
    this.footer,
    this.current = 0,
    this.total = 0,
    this.onBack,
    this.busy = false,
  });
  final String language;

  /// `data-onboarding-step`.
  final String step;
  final Widget child;
  final Widget? footer;
  final int current;
  final int total;
  final VoidCallback? onBack;
  final bool busy;

  @override
  ConsumerState<OnboardingFrame> createState() => _OnboardingFrameState();
}

class _OnboardingFrameState extends ConsumerState<OnboardingFrame> {
  final ScrollController _scroll = ScrollController();

  @override
  void didUpdateWidget(OnboardingFrame old) {
    super.didUpdateWidget(old);
    if (old.step != widget.step && _scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final padding = MediaQuery.paddingOf(context);
    final inline = OnbStyle.inline(context);
    final rtl = widget.language == 'ar';
    final paywallStep = widget.step == 'paywall' || widget.step == 'offer';
    final dark = AV4.dark(context);
    final header = Container(
      constraints: const BoxConstraints(minHeight: 68),
      padding: EdgeInsets.fromLTRB(inline, 11, inline, 11),
      child: Row(
        children: [
          if (widget.onBack != null)
            Semantics(
              button: true,
              label: onboardingText(widget.language, 'back'),
              child: GestureDetector(
                onTap: widget.busy ? null : widget.onBack,
                behavior: HitTestBehavior.opaque,
                child: Opacity(
                  opacity: widget.busy ? 0.5 : 1,
                  // v4 46px white round back button.
                  child: Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: a.surface, shape: BoxShape.circle, boxShadow: V4.cardShadow),
                    child: AIcon(AIcons.arrowLeft, size: 20, strokeWidth: 1.8, color: a.ink, mirrorInRtl: true),
                  ),
                ),
              ),
            )
          else
            Image.asset(
              'assets/images/brand-mark.png',
              width: 46,
              height: 46,
              fit: BoxFit.contain,
              semanticLabel: 'Anacan',
            ),
          if (widget.total > 0) ...[
            const SizedBox(width: 14),
            Expanded(
              child: Semantics(
                label: onboardingText(widget.language, 'step', {
                  'current': onboardingNumber(widget.language, widget.current),
                  'total': onboardingNumber(widget.language, widget.total),
                }),
                value: '${widget.current}/${widget.total}',
                // v4 progress: track #F3E9EA, fill 90deg #FF8D89 → #D93A40, height 8.
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    height: 8,
                    color: dark ? a.line : V4.track,
                    alignment: AlignmentDirectional.centerStart,
                    child: AnimatedFractionallySizedBox(
                      key: const ValueKey('onb-progress'),
                      duration: animationsDisabled(context) ? Duration.zero : const Duration(milliseconds: 250),
                      curve: ACurves.cssEase,
                      widthFactor: (widget.current / widget.total).clamp(0.0, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: rtl
                              ? const LinearGradient(colors: [V4Auto(0xFFD93A40), V4Auto(0xFFFF8D89)])
                              : V4.progressGradient,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${onboardingNumber(widget.language, widget.current)}/${onboardingNumber(widget.language, widget.total)}',
              style: AV4
                  .text(12, weight: FontWeight.w600, color: OnbStyle.onBgSoft(context))
                  .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ],
        ],
      ),
    );
    final content = Expanded(
      child: SingleChildScrollView(
        key: ValueKey('onb-content-${widget.step}'),
        controller: _scroll,
        padding: EdgeInsetsDirectional.fromSTEB(
          inline,
          4,
          inline,
          paywallStep ? (padding.bottom > 16 ? padding.bottom : 16) : 20,
        ),
        child: widget.child,
      ),
    );
    // v4 bottom action area: no bar, the 60px coral button floats on the page above the home indicator.
    final footer = widget.footer == null
        ? null
        : Padding(
            padding: EdgeInsetsDirectional.fromSTEB(inline, 8, inline, padding.bottom > 16 ? padding.bottom : 16),
            child: widget.footer,
          );
    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Material(
        type: MaterialType.transparency,
        child: V4AdaptiveBackground(
          child: DefaultTextStyle(
            style: OnbStyle.base(context),
            child: Padding(
              padding: EdgeInsets.only(top: padding.top),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    key: ValueKey('onboarding-step-${widget.step}'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [header, content, ?footer],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `<h1>` + optional `.onb-sub`.
class OnbTitle extends StatelessWidget {
  const OnbTitle(this.heading, {super.key, this.subtitle, this.summary = false});
  final String heading;
  final String? subtitle;

  /// Inside `.onb-summary-heading` (clamp(22, 5.8vw, 25), margin 0 0 7; sub 13/1.55, margin 0).
  final bool summary;

  @override
  Widget build(BuildContext context) {
    final style = summary ? OnbStyle.h1(context, vw: 5.8, max: 25) : OnbStyle.h1(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(top: summary ? 0 : 4, bottom: summary ? 7 : 10),
          child: Semantics(header: true, child: Text(heading, style: style)),
        ),
        if (subtitle != null)
          Padding(
            padding: EdgeInsets.only(bottom: summary ? 0 : 20),
            child: Text(
              subtitle!,
              style: summary ? OnbStyle.sub(context).copyWith(fontSize: 13, height: 1.55) : OnbStyle.sub(context),
            ),
          ),
      ],
    );
  }
}

/// `.onb-list`: a v4 white card (radius 28) whose rows carry a green tint check tile.
class OnbCheckList extends StatelessWidget {
  const OnbCheckList(this.items, {super.key, this.done, this.iconSize = 19, this.muted = false});
  final List<String> items;

  /// `.onb-save-steps li[data-done]`: done items in ink with a green tick, others muted.
  final List<bool>? done;
  final double iconSize;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final soft = AV4.soft2(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(28), boxShadow: V4.cardShadow),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: i == 0 ? null : Border(top: BorderSide(color: a.line)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Builder(
                      builder: (context) {
                        final on = done == null || done![i];
                        return Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: on ? a.green1 : a.surfaceSoft, shape: BoxShape.circle),
                          child: AIcon(
                            AIcons.check,
                            size: iconSize * 0.75,
                            strokeWidth: 2.4,
                            color: on ? a.greenInk : soft,
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        items[i],
                        style: AV4.text(
                          14,
                          weight: FontWeight.w500,
                          height: 1.45,
                          color: done == null ? a.ink : (done![i] ? a.ink : soft),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// `.onb-note` paragraph.
class OnbNote extends StatelessWidget {
  const OnbNote(this.text, {super.key, this.tight = false});
  final String text;

  /// `.onb-payment-disclosure .onb-note` (line-height 1.5, margin 6).
  final bool tight;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: tight ? 6 : 10),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: OnbStyle.note(context).copyWith(height: tight ? 1.45 : 1.55),
    ),
  );
}

/// `.onb-feedback`.
class OnbFeedback extends StatelessWidget {
  const OnbFeedback(this.text, {super.key, this.compact = false});
  final String text;

  /// `.onb-paywall .onb-feedback` (padding 10 12).
  final bool compact;
  @override
  Widget build(BuildContext context) => Container(
    // v4 info row: radius 24, rgba(255,255,255,.7), 13px #6B5A56.
    decoration: BoxDecoration(color: AV4.translucent(context), borderRadius: BorderRadius.circular(compact ? 20 : 24)),
    padding: compact
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: AIcon(AIcons.info, size: 16, color: context.a.coralText),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: AV4.text(
              13,
              weight: FontWeight.w500,
              height: 1.45,
              color: AV4.dark(context) ? context.a.ink : V4.soft2,
            ),
          ),
        ),
      ],
    ),
  );
}

/// `.onb-error` (role=alert).
class OnbError extends StatelessWidget {
  const OnbError(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      // v4 coral tint row with a 1px coral edge.
      decoration: BoxDecoration(
        color: context.a.coralSoft,
        border: Border.all(color: context.a.coralText.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: AIcon(AIcons.circleAlert, size: 16, color: context.a.coralText),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AV4.text(13, weight: FontWeight.w500, height: 1.45, color: context.a.ink),
            ),
          ),
        ],
      ),
    ),
  );
}

/// `.onb-legal` link row.
class OnbLegalLinks extends StatelessWidget {
  const OnbLegalLinks({super.key, required this.links, this.disabled = false});
  final List<(String label, VoidCallback onTap)> links;
  final bool disabled;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 18,
    runSpacing: 6,
    children: [
      for (final (label, onTap) in links)
        Semantics(
          button: true,
          enabled: !disabled,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: disabled ? null : onTap,
            behavior: HitTestBehavior.opaque,
            child: Opacity(
              opacity: disabled ? 0.5 : 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    style: AV4.text(13, weight: FontWeight.w600, color: context.a.coralText),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// `currentLanguage()` for widgets that are not given one.
String onboardingLanguageOf(WidgetRef ref) => ref.watch(appLanguageProvider);
