// Ported from: design/sakit/sakit.css + sakit_anacan2.html (`.col.mommy` overrides) — "Sakit · Anacan" visual
//              design test (branch design/sakit-ana); no React counterpart
//
// Colours, card / chip / button widgets and text styles of the Sakit mockup, used by the mommy home only. Every
// Sakit widget renders inside a [SakitScope] (installed by MommyDashboard); the shared `mommy_ui.dart` widgets
// switch to the Sakit look only below a scope, so the partner home and other screens that reuse them keep the
// current design. Dark mode keeps the Sakit accents on the existing dark surfaces.
import 'package:flutter/widgets.dart';

import '../motion.dart';
import '../theme.dart';

/// `--bg`, `--card`, `--fg` … of sakit.css, resolved for the current brightness.
@immutable
class SakitPalette {
  const SakitPalette._({
    required this.dark,
    required this.bg,
    required this.card,
    required this.fg,
    required this.fg2,
    required this.muted,
    required this.line,
    required this.sec,
    required this.priSoft,
    required this.bumpL,
    required this.mommyL,
    required this.mommyInk,
    required this.peach,
    required this.sky,
    required this.sun,
    required this.sunInk,
    required this.cardShadow,
    required this.heroGradient,
  });

  final bool dark;
  final Color bg, card, fg, fg2, muted, line, sec;
  final Color priSoft, bumpL, mommyL, mommyInk, peach, sky, sun, sunInk;
  final List<BoxShadow> cardShadow;
  final List<Color> heroGradient;

  /// `--pri` coral and its dark shade (same in both themes).
  static const Color pri = Color(0xFFFF5C61);
  static const Color priDark = Color(0xFFE9474D);
  static const Color bump = Color(0xFF9E59CF);
  static const Color mommy = Color(0xFF37BE9C);

  static SakitPalette of(BuildContext context) {
    final tokens = AnacanTokens.of(context);
    final t = tokens.a;
    if (!tokens.isDark) {
      return SakitPalette._(
        dark: false,
        bg: const Color(0xFFFAF8F5),
        card: const Color(0xFFFFFFFF),
        fg: const Color(0xFF32221B),
        fg2: const Color(0xFF6E5649),
        muted: const Color(0xFFA08C80),
        line: const Color(0xFFEEE7DE),
        sec: const Color(0xFFF3ECE2),
        priSoft: const Color(0xFFFFE9E8),
        bumpL: const Color(0xFFF4EBFA),
        mommyL: const Color(0xFFE7F9F4),
        mommyInk: const Color(0xFF2A9E80),
        peach: const Color(0xFFFFE7DA),
        sky: const Color(0xFFE5F1FC),
        sun: const Color(0xFFFFF4D9),
        sunInk: const Color(0xFFB7790E),
        // `0 2px 10px rgba(80,45,20,.04)`
        cardShadow: const [BoxShadow(color: Color(0x0A502D14), offset: Offset(0, 2), blurRadius: 8.4)],
        // `.mommy .hero { linear-gradient(160deg, #E3F6EF 0, #F1FBF7 55%, #fff 100%) }`
        heroGradient: const [Color(0xFFE3F6EF), Color(0xFFF1FBF7), Color(0xFFFFFFFF)],
      );
    }
    return SakitPalette._(
      dark: true,
      bg: t.bg,
      card: t.surface,
      fg: t.ink,
      fg2: t.bodyText,
      muted: t.inkSoft,
      line: t.line,
      sec: t.surfaceSoft,
      priSoft: pri.withValues(alpha: 0.16),
      bumpL: bump.withValues(alpha: 0.2),
      mommyL: mommy.withValues(alpha: 0.18),
      mommyInk: const Color(0xFF6ED9BC),
      peach: const Color(0xFFFF9A6A).withValues(alpha: 0.16),
      sky: const Color(0xFF59A5F2).withValues(alpha: 0.18),
      sun: const Color(0xFFFFC94A).withValues(alpha: 0.16),
      sunInk: const Color(0xFFF2C14E),
      cardShadow: const [],
      heroGradient: [Color.alphaBlend(mommy.withValues(alpha: 0.2), t.surface), Color.alphaBlend(mommy.withValues(alpha: 0.08), t.surface), t.surface],
    );
  }
}

/// Marks a subtree as Sakit-styled and switches its text to Nunito (the app's body font, which has the 900
/// weight the mockup uses; Arabic keeps Noto Sans Arabic).
class SakitScope extends StatelessWidget {
  const SakitScope({super.key, required this.child});
  final Widget child;

  /// True below a [SakitScope].
  static bool on(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_SakitMarker>() != null;

  @override
  Widget build(BuildContext context) {
    final tokens = AnacanTokens.of(context);
    return _SakitMarker(
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontFamily: tokens.arabic ? AFonts.notoArabic : AFonts.nunito,
          fontFamilyFallback: tokens.arabic ? AFonts.bodyArabicFallback : const <String>[],
          color: SakitPalette.of(context).fg,
        ),
        child: child,
      ),
    );
  }
}

class _SakitMarker extends InheritedWidget {
  const _SakitMarker({required super.child});
  @override
  bool updateShouldNotify(_SakitMarker oldWidget) => false;
}

/// Text styles of the mockup classes.
abstract final class SakitText {
  static TextStyle _s(double size, FontWeight w, Color color, {double height = 1.4, double? ls}) =>
      TextStyle(fontSize: size, fontWeight: w, color: color, height: height, letterSpacing: ls, leadingDistribution: TextLeadingDistribution.even);

  /// `.sh h3`
  static TextStyle sectionTitle(SakitPalette p) => _s(19, FontWeight.w900, p.fg, height: 1.3, ls: -0.3);

  /// `.sh a`
  static TextStyle sectionLink(SakitPalette p) => _s(13.5, FontWeight.w800, SakitPalette.pri);

  /// `.trk b`
  static TextStyle trackerTitle(SakitPalette p) => _s(15.5, FontWeight.w900, p.fg);

  /// `.trk span`
  static TextStyle trackerSub(SakitPalette p) => _s(12.5, FontWeight.w700, p.muted);

  /// `.lr b`
  static TextStyle rowTitle(SakitPalette p) => _s(14.5, FontWeight.w800, p.fg);

  /// `.lr span`
  static TextStyle rowSub(SakitPalette p) => _s(12, FontWeight.w600, p.muted);

  /// `.msg small` / `.eyc small` (upper-case the string yourself).
  static TextStyle eyebrow(Color color) => _s(11.5, FontWeight.w900, color, ls: 0.92);

  /// `.msg p`
  static TextStyle body(SakitPalette p) => _s(13.5, FontWeight.w600, p.fg2, height: 1.5);

  /// `.btnp` / `.btns`
  static TextStyle button(Color color) => _s(13.5, FontWeight.w900, color, height: 1.3);
}

/// `.card` / `.trk` / `.list`: white, radius 22, soft warm shadow, no border.
class SakitCard extends StatelessWidget {
  const SakitCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 14),
    this.color,
    this.gradient,
    this.radius = 22,
    this.clip = false,
    this.shadow,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Gradient? gradient;
  final double radius;
  final bool clip;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) {
    final p = SakitPalette.of(context);
    return Container(
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? p.card) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow ?? p.cardShadow,
      ),
      child: child,
    );
  }
}

/// A 3D art PNG from `assets/design_sakit/` (256 px, transparent).
class SakitArt extends StatelessWidget {
  const SakitArt(this.name, {super.key, required this.size});
  final String name;
  final double size;

  static String path(String name) => 'assets/design_sakit/$name.png';

  @override
  Widget build(BuildContext context) => Image.asset(
        path(name),
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
      );
}

/// `.ic` / `.trk .ic`: tinted rounded square that crops a slightly larger 3D icon (`img { width: 50px }`).
class SakitIconChip extends StatelessWidget {
  const SakitIconChip({super.key, required this.art, required this.tint, this.size = 44, this.radius = 13});
  final String art;
  final Color tint;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(radius)),
        child: OverflowBox(maxWidth: size * 1.2, maxHeight: size * 1.2, child: SakitArt(art, size: size * 1.2)),
      );
}

/// `.sh`: 19px / 900 title, coral link baseline-aligned on the end side, 12px below.
class SakitSectionHead extends StatelessWidget {
  const SakitSectionHead({super.key, required this.title, this.link, this.bottom = 12});
  final String title;
  final Widget? link;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final p = SakitPalette.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(2, 0, 2, bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(title, style: SakitText.sectionTitle(p))),
          if (link != null) ...[const SizedBox(width: 10), link!],
        ],
      ),
    );
  }
}

enum SakitButtonKind {
  /// `.btnp`: coral, white text.
  primary,

  /// `.btns`: `--sec` sand, ink text.
  secondary,

  /// Running / confirm state: `--pri-dark`.
  strong,
}

/// `.btnp` / `.btns`: radius 14, padding 10/14, 13.5px / 900.
class SakitButton extends StatelessWidget {
  const SakitButton({super.key, required this.child, this.onPressed, this.kind = SakitButtonKind.primary, this.block = false, this.tapScale = 0.95});
  final Widget child;
  final VoidCallback? onPressed;
  final SakitButtonKind kind;
  final bool block;
  final double tapScale;

  @override
  Widget build(BuildContext context) {
    final p = SakitPalette.of(context);
    final (bg, fg) = switch (kind) {
      SakitButtonKind.primary => (SakitPalette.pri, const Color(0xFFFFFFFF)),
      SakitButtonKind.secondary => (p.sec, p.fg),
      SakitButtonKind.strong => (SakitPalette.priDark, const Color(0xFFFFFFFF)),
    };
    return PressScale(
      scale: tapScale,
      enabled: onPressed != null,
      onTap: onPressed,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        child: Container(
          width: block ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
          child: DefaultTextStyle.merge(
            style: SakitText.button(fg),
            maxLines: 1,
            softWrap: false,
            child: IconTheme.merge(
              data: IconThemeData(color: fg),
              child: block ? Center(widthFactor: 1, child: child) : child,
            ),
          ),
        ),
      ),
    );
  }
}

/// `.eyc`: tinted card (radius 22, padding 14/16) with a 900 eyebrow, a 16/900 title, a 13/600 body capped at 74%
/// width and a 3D mascot cropped at the bottom end corner (`right: -4px; bottom: -10px; width: 96px`).
class SakitEyebrowCard extends StatelessWidget {
  const SakitEyebrowCard({
    super.key,
    required this.background,
    required this.eyebrow,
    required this.eyebrowColor,
    required this.title,
    required this.art,
    this.body,
    this.trailing,
    this.footer,
    this.artSize = 96,
  });

  final Color background;
  final String eyebrow;
  final Color eyebrowColor;
  final String title;
  final String? body;
  final String art;
  final double artSize;

  /// Next to the eyebrow (e.g. an age-band pill).
  final Widget? trailing;

  /// Below the body, inside the text column (e.g. a progress strip or a "see all" link).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final p = SakitPalette.of(context);
    return SakitCard(
      color: background,
      shadow: const [],
      clip: true,
      padding: EdgeInsets.zero,
      child: Stack(children: [
        PositionedDirectional(end: -4, bottom: -10, child: SakitArt(art, size: artSize)),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: artSize - 6),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: LayoutBuilder(builder: (context, c) {
              final textWidth = c.maxWidth * 0.74;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Flexible(child: Text(eyebrow, style: SakitText.eyebrow(eyebrowColor))),
                  if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                ]),
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: SizedBox(
                    width: c.maxWidth - artSize * 0.6,
                    child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.3, color: p.fg)),
                  ),
                ),
                if (body != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: SizedBox(
                      width: textWidth,
                      child: Text(body!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.45, color: p.fg2)),
                    ),
                  ),
                if (footer != null) Padding(padding: const EdgeInsets.only(top: 8), child: SizedBox(width: textWidth, child: footer)),
              ]);
            }),
          ),
        ),
      ]),
    );
  }
}

/// `.pl` / `.st2` / `.lvl`: small tinted pill label.
class SakitPill extends StatelessWidget {
  const SakitPill({super.key, required this.text, required this.background, required this.color, this.fontSize = 10.5, this.padding});
  final String text;
  final Color background;
  final Color color;
  final double fontSize;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding ?? const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w900, color: color, height: 1.4)),
      );
}

/// The four-point sparkle of the Anacan.AI orb (`M12 3c.5 4.3 2.4 6.2 6.7 6.7 …`, 24×24 viewBox), filled.
class SakitSparkle extends StatelessWidget {
  const SakitSparkle({super.key, this.size = 26, this.color = const Color(0xFFFFFFFF)});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _SparklePainter(color));
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final path = Path()
      ..moveTo(12, 3)
      ..cubicTo(12.5, 7.3, 14.4, 9.2, 18.7, 9.7)
      ..cubicTo(14.4, 10.2, 12.5, 12.1, 12, 16.4)
      ..cubicTo(11.5, 12.1, 9.6, 10.2, 5.3, 9.7)
      ..cubicTo(9.6, 9.2, 11.5, 7.3, 12, 3)
      ..close();
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, paint);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.color != color;
}

/// `.ni.ai .orb`: 56px coral radial-gradient orb with a white sparkle and a coral glow.
class SakitOrb extends StatelessWidget {
  const SakitOrb({super.key, this.size = 56, this.active = false, this.ringColor = const Color(0xFFFFFFFF), this.child});
  final double size;
  final bool active;
  final Color ringColor;

  /// Replaces the sparkle (e.g. the partner's compass).
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          // `radial-gradient(circle at 35% 30%, #FFB4A8, var(--pri) 70%)`
          gradient: const RadialGradient(
            center: Alignment(-0.3, -0.4),
            radius: 0.85,
            colors: [Color(0xFFFFB4A8), SakitPalette.pri],
            stops: [0, 0.7],
          ),
          boxShadow: [
            if (active) BoxShadow(color: ringColor, spreadRadius: 4),
            // `0 10px 22px rgba(255,92,97,.42)`
            const BoxShadow(color: Color(0x6BFF5C61), offset: Offset(0, 10), blurRadius: 18.2),
          ],
        ),
        child: child ?? SakitSparkle(size: size * 26 / 56),
      );
}
