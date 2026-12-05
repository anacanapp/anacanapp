// Anacan v4 "Yeni Dizayn" (2026-12) shared building blocks. Every value is copied from the design canvas
// artboards (390x844, Plus Jakarta Sans). CSS box-shadow blur B maps to Flutter blurRadius (B/2-0.5)/0.57735.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../icons.g.dart';
import '../theme.dart';

/// CSS `box-shadow` blur → Flutter [BoxShadow.blurRadius].
double v4Blur(double cssBlur) => cssBlur <= 1 ? 0 : (cssBlur / 2 - 0.5) / 0.57735;

/// CSS `box-shadow: 0 y blur color`.
BoxShadow v4Shadow(double y, double blur, Color color, {double x = 0, double spread = 0}) =>
    BoxShadow(color: color, offset: Offset(x, y), blurRadius: v4Blur(blur), spreadRadius: spread);

/// A const colour with a light and a dark value. Its channels resolve when read (at build / paint time) from
/// [V4.isDark], so `const` widgets and default parameters keep working and still follow the theme.
class V4Color extends Color {
  const V4Color(super.light, this.dark);

  /// The dark-mode value.
  final Color dark;

  @override
  double get a => V4._dark ? dark.a : super.a;
  @override
  double get r => V4._dark ? dark.r : super.r;
  @override
  double get g => V4._dark ? dark.g : super.g;
  @override
  double get b => V4._dark ? dark.b : super.b;
}

/// A const light colour whose dark value is derived automatically (hue kept, lightness mirrored): very light
/// backgrounds and tints become dark tinted surfaces, dark inks become light inks, vivid accents stay. Used for
/// one-off hexes of v4 screens that have no palette token.
class V4Auto extends Color {
  const V4Auto(super.light);

  Color get _d => v4AutoDark(Color.from(alpha: super.a, red: super.r, green: super.g, blue: super.b));

  @override
  double get a => V4._dark ? _d.a : super.a;
  @override
  double get r => V4._dark ? _d.r : super.r;
  @override
  double get g => V4._dark ? _d.g : super.g;
  @override
  double get b => V4._dark ? _d.b : super.b;
}

/// The automatic dark counterpart of a light-mode colour (see [V4Auto]).
Color v4AutoDark(Color c) {
  final hsl = HSLColor.fromColor(c);
  final l = hsl.lightness, s = hsl.saturation;
  double nl, ns = s;
  if (l >= 0.85) {
    // page / card / tint backgrounds -> dark tinted surfaces
    nl = 0.13 + (1 - l) * 0.9;
    ns = (s * 0.45).clamp(0.0, 0.4);
  } else if (l < 0.35) {
    // inks -> light inks
    nl = 0.93 - l * 0.35;
    ns = s * 0.5;
  } else if (s > 0.5 && l < 0.65) {
    // vivid accents (coral, greens, blues) stay recognisable
    nl = (l + 0.06).clamp(0.0, 1.0);
  } else if (l < 0.6) {
    // muted greys / soft text -> lighter
    nl = 0.62 + (l - 0.35) * 0.6;
    ns = s * 0.6;
  } else {
    // light accents, borders, placeholders -> mid dark
    nl = 1.0 - l + 0.12;
    ns = s * 0.6;
  }
  return hsl.withLightness(nl.clamp(0.0, 1.0)).withSaturation(ns.clamp(0.0, 1.0)).toColor().withValues(alpha: c.a);
}

/// Design palette (hex values used by the artboards). Each colour is a [V4Color]: the artboard hex in light,
/// the v4 dark value in dark. `white` stays pure white (text and icons on coral); cards use [surface].
abstract final class V4 {
  static bool _dark = false;

  /// True while the app renders in dark mode.
  static bool get isDark => _dark;

  /// Sets the palette brightness. Called from builds that depend on the theme ([AScope], page backgrounds,
  /// the app root, which also rebuilds the tree when the brightness changes).
  static void syncBrightness(bool dark) => _dark = dark;

  /// Card / sheet surface: white in light, the dark card colour in dark.
  static const Color surface = V4Color(0xFFFFFFFF, Color(0xFF2A2023));

  /// Text / icons on the coral primary.
  static const Color onPrimary = Color(0xFFFFFFFF);

  /// Soft field fill inside a white card (#F8F2F2).
  static const Color fieldSoft = V4Color(0xFFF8F2F2, Color(0xFF34292D));

  /// Soft surface (#F6EFEE).
  static const Color surfaceSoft = V4Color(0xFFF6EFEE, Color(0xFF34292D));

  /// Translucent white (rgba(255,255,255,.7)) used for segmented tracks and info rows.
  static const Color glass = V4Color(0xB3FFFFFF, Color(0xB32A2023));

  /// Neutral ink #1C1719.
  static const Color neutralInk = V4Color(0xFF1C1719, Color(0xFFF5ECEE));

  static const Color ink = V4Color(0xFF2A1A1F, Color(0xFFF5ECEE));
  static const Color soft = V4Color(0xFF735F65, Color(0xFFC7B5BA));
  static const Color soft2 = V4Color(0xFF6B5A56, Color(0xFFC2B1AD));
  static const Color soft3 = V4Color(0xFF5E474D, Color(0xFFCDB8BE));
  static const Color body = V4Color(0xFF45343A, Color(0xFFE4D6D9));
  static const Color faint = V4Color(0xFF8A7B80, Color(0xFF9A898E));
  static const Color primary = V4Color(0xFFD93A40, Color(0xFFE8484E));
  static const Color primaryText = V4Color(0xFFC4262E, Color(0xFFFF8A8F));
  static const Color deep = V4Color(0xFF9E2B2E, Color(0xFFFFB3B6));
  static const Color heart = V4Color(0xFFFF5A5F, Color(0xFFFF6B70));
  static const Color bg = V4Color(0xFFFBF1EF, Color(0xFF1B1416));
  static const Color white = V4Color(0xFFFFFFFF, Color(0xFF2A2023));
  static const Color line = V4Color(0xFFF1E7E8, Color(0xFF3A2E32));
  static const Color line2 = V4Color(0xFFE9DCDD, Color(0xFF4A3B40));
  static const Color track = V4Color(0xFFF3E9EA, Color(0xFF3A2E32));
  static const Color coralTint = V4Color(0xFFFFE7E1, Color(0xFF3E2427));
  static const Color pinkTint = V4Color(0xFFFFE4E6, Color(0xFF3D2329));
  static const Color lavTint = V4Color(0xFFEDE6FB, Color(0xFF2D2640));
  static const Color lavInk = V4Color(0xFF5B3FA8, Color(0xFFC4B3F5));
  static const Color lavDeep = V4Color(0xFF4B3290, Color(0xFFD7CAFA));
  static const Color amberTint = V4Color(0xFFFFF0DC, Color(0xFF3A2D1B));
  static const Color amberInk = V4Color(0xFF9A5A00, Color(0xFFF0BE73));
  static const Color amberDeep = V4Color(0xFF7A4700, Color(0xFFF6CF92));
  static const Color greenTint = V4Color(0xFFE7F4EA, Color(0xFF1E3326));
  static const Color greenInk = V4Color(0xFF2F7A45, Color(0xFF8DD3A1));
  static const Color green2 = V4Color(0xFF2F8A4A, Color(0xFF7CCB92));
  static const Color blueTint = V4Color(0xFFE3F2FC, Color(0xFF1B2D3C));
  static const Color blueInk = V4Color(0xFF1F5E8C, Color(0xFF8EC5EE));

  /// `0 6px 18px rgba(196,38,46,.07)` — every white card.
  static final List<BoxShadow> cardShadow = [v4Shadow(6, 18, const V4Color(0x12C4262E, Color(0x40000000)))];

  /// `0 10px 28px rgba(217,58,64,.12)` — hero cards.
  static final List<BoxShadow> heroShadow = [v4Shadow(10, 28, const V4Color(0x1FD93A40, Color(0x59000000)))];

  /// `0 10px 24px rgba(217,58,64,.4)` — FAB / primary floating button.
  static final List<BoxShadow> fabShadow = [v4Shadow(10, 24, const V4Color(0x66D93A40, Color(0x4DE8484E)))];

  /// `0 8px 24px rgba(120,40,55,.10)` — bottom nav.
  static final List<BoxShadow> navShadow = [v4Shadow(8, 24, const V4Color(0x1A782837, Color(0x66000000)))];

  /// Hero card: `linear-gradient(150deg, #FFFFFF, #FFE6E6, #F8B9BD)`.
  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment(-0.5, -0.866),
    end: Alignment(0.5, 0.866),
    colors: [V4Color(0xFFFFFFFF, Color(0xFF2E2226)), V4Color(0xFFFFE6E6, Color(0xFF3E262B)), V4Color(0xFFF8B9BD, Color(0xFF5A2C33))],
  );

  /// Progress fill `linear-gradient(90deg, #FF8D89, #D93A40)`.
  static const LinearGradient progressGradient = LinearGradient(colors: [Color(0xFFFF8D89), Color(0xFFD93A40)]);

  /// Text style in the design font. [ls] is letter-spacing in em.
  static TextStyle t(double size,
      {FontWeight weight = FontWeight.w400, Color? color, double? height, double ls = 0, FontStyle? style}) =>
      TextStyle(
        fontFamily: AFonts.ui,
        fontFamilyFallback: AFonts.scopeFallback,
        fontSize: size,
        fontWeight: weight,
        color: color ?? ink,
        height: height,
        letterSpacing: ls * size,
        fontStyle: style,
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// CSS `linear-gradient(<deg>deg, ...)` begin/end for a box (approximation for square-ish boxes).
  static LinearGradient linear(double deg, List<Color> colors, [List<double>? stops]) {
    final r = (deg - 90) * 3.141592653589793 / 180;
    final dx = math.cos(r), dy = math.sin(r);
    return LinearGradient(begin: Alignment(-dx, -dy), end: Alignment(dx, dy), colors: colors, stops: stops);
  }

}

/// The viewport-fixed v4 page background: `linear-gradient(180deg, #F9CFD0 0, #FCE6E4 [mid]px, #FBF1EF [end]px)`
/// in light; a deep rose to plum-black gradient in dark.
class V4PageBackground extends StatelessWidget {
  const V4PageBackground({super.key, this.child, this.top = const Color(0xFFF9CFD0), this.mid = 300, this.end = 700});
  final Widget? child;

  /// Top colour in light mode.
  final Color top;
  final double mid;
  final double end;

  @override
  Widget build(BuildContext context) {
    final dark = AnacanTokens.of(context).isDark;
    V4.syncBrightness(dark);
    return LayoutBuilder(builder: (context, c) {
      final h = c.maxHeight.isFinite && c.maxHeight > 0 ? c.maxHeight : 844.0;
      final s1 = (mid / h).clamp(0.0, 1.0), s2 = (end / h).clamp(0.0, 1.0);
      final colors = dark
          ? const [Color(0xFF3A1F26), Color(0xFF261A1E), Color(0xFF1B1416), Color(0xFF1B1416)]
          : [top, const Color(0xFFFCE6E4), const Color(0xFFFBF1EF), const Color(0xFFFBF1EF)];
      return DecoratedBox(
        decoration: BoxDecoration(
          color: colors.last,
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors, stops: [0, s1, s2, 1]),
        ),
        child: child ?? const SizedBox.expand(),
      );
    });
  }
}

/// Alias of [V4PageBackground] (brightness-aware), kept for the screens that adopted it.
class V4AdaptiveBackground extends StatelessWidget {
  const V4AdaptiveBackground({super.key, this.child, this.mid = 300, this.end = 700});
  final Widget? child;
  final double mid;
  final double end;

  @override
  Widget build(BuildContext context) {
    return V4PageBackground(mid: mid, end: end, child: child);
  }
}

/// White card: radius 28, `0 6px 18px rgba(196,38,46,.07)`.
class V4Card extends StatelessWidget {
  const V4Card({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.radius = 28,
    this.color = V4.white,
    this.gradient,
    this.shadow,
    this.onTap,
    this.border,
    this.clip = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final Color color;
  final Gradient? gradient;
  final List<BoxShadow>? shadow;
  final VoidCallback? onTap;
  final BoxBorder? border;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    Widget box = Container(
      margin: margin,
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow ?? V4.cardShadow,
        border: border,
      ),
      padding: padding,
      child: child,
    );
    if (onTap != null) {
      box = GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: box);
    }
    return box;
  }
}

/// 46px white circle header button (`aria-label` → [semanticLabel]).
class V4RoundButton extends StatelessWidget {
  const V4RoundButton({
    super.key,
    this.icon,
    this.svg,
    this.child,
    this.onTap,
    this.size = 46,
    this.iconSize = 20,
    this.color = V4.white,
    this.iconColor = V4.ink,
    this.semanticLabel,
    this.badge = false,
    this.shadow,
  });
  final AIconData? icon;
  final String? svg;
  final Widget? child;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final Color color;
  final Color iconColor;
  final String? semanticLabel;
  final bool badge;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) {
    final inner = child ??
        (svg != null
            ? V4Svg(svg!, size: iconSize, color: iconColor)
            : AIcon(icon ?? AIcons.arrowLeft, size: iconSize, color: iconColor, strokeWidth: 1.8, mirrorInRtl: icon == null));
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(color: color, shape: BoxShape.circle, boxShadow: shadow),
                child: Center(child: inner),
              ),
            ),
            if (badge)
              Positioned(
                top: 10,
                right: 11,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                      color: V4.primary, shape: BoxShape.circle, border: Border.all(color: V4.white, width: 2)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Inline lucide-style SVG (design `.ic`: stroke currentColor, width 1.7, round caps). Pass the inner markup
/// (`<path d=…/>…`) or a whole `<svg>`.
class V4Svg extends StatelessWidget {
  const V4Svg(this.markup, {super.key, this.size = 20, this.color = V4.ink, this.strokeWidth = 1.7, this.fill = 'none'});
  final String markup;
  final double size;
  final Color color;
  final double strokeWidth;
  final String fill;

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  Widget build(BuildContext context) {
    final hex = _hex(color);
    final a = color.a;
    final src = markup.trimLeft().startsWith('<svg')
        ? markup.replaceAll('currentColor', hex)
        : '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="$fill" stroke="$hex" '
            'stroke-opacity="$a" stroke-width="$strokeWidth" stroke-linecap="round" stroke-linejoin="round">'
            '${markup.replaceAll('currentColor', hex)}</svg>';
    return SvgPicture.string(src, width: size, height: size);
  }
}

/// Filter chip / tab: height 44, radius 22, 14px w600; selected = #D93A40 + white.
class V4Chip extends StatelessWidget {
  const V4Chip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.dot,
    this.height = 44,
    this.fontSize = 14,
    this.padding = 16,
    this.bg,
    this.fg,
    this.leading,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Color? dot;
  final double height;
  final double fontSize;
  final double padding;
  final Color? bg;
  final Color? fg;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final b = bg ?? (selected ? V4.primary : V4.white);
    final f = fg ?? (selected ? V4.onPrimary : V4.ink);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: padding),
          decoration: BoxDecoration(color: b, borderRadius: BorderRadius.circular(height / 2)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (dot != null) ...[
              Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
              const SizedBox(width: 8),
            ],
            if (leading != null) ...[leading!, const SizedBox(width: 6)],
            Text(label, style: V4.t(fontSize, weight: FontWeight.w600, color: f, height: 1)),
          ]),
        ),
      ),
    );
  }
}

/// Horizontal chip row with 20px side padding and 8px gaps.
class V4ChipRow extends StatelessWidget {
  const V4ChipRow({super.key, required this.children, this.padding = const EdgeInsets.symmetric(horizontal: 20), this.gap = 8});
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(width: gap), children[i]],
      ]),
    );
  }
}

/// Section title row: 20px w600 (-0.01em) + optional right link (13px w600 #C4262E).
class V4SectionTitle extends StatelessWidget {
  const V4SectionTitle(this.title,
      {super.key, this.action, this.onAction, this.padding = const EdgeInsets.fromLTRB(20, 26, 20, 12), this.size = 20});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: V4.t(size, weight: FontWeight.w600, ls: -0.01, height: 1.2)),
          ),
        ),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            child: Text(action!, style: V4.t(13, weight: FontWeight.w600, color: V4.primaryText)),
          ),
      ]),
    );
  }
}

/// Tool screen header: 46px back circle, eyebrow (11px uppercase soft), title 22px w600, optional trailing.
class V4ToolHeader extends StatelessWidget {
  const V4ToolHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.onBack,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(20, 60, 20, 0),
    this.backLabel = 'Geri',
  });
  final String title;
  final String? eyebrow;
  final VoidCallback? onBack;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final String backLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(children: [
        V4RoundButton(
          onTap: onBack ?? () => Navigator.of(context).maybePop(),
          semanticLabel: backLabel,
          child: const V4Svg('<path d="M15 18l-6-6 6-6"/>', size: 20, strokeWidth: 1.8),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (eyebrow != null)
              Text(eyebrow!.toUpperCase(),
                  style: V4.t(11, weight: FontWeight.w600, color: V4.soft, ls: 0.08, height: 1.3)),
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: V4.t(22, weight: FontWeight.w600, ls: -0.01, height: 1.2)),
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ]),
    );
  }
}

/// The v4 top bar of every inner screen and tool (the artboards' `padding: 11px 0 16px` header inside the screen's own
/// 20px gutter): 46px white back circle (mirrored in RTL), eyebrow 11px w600 uppercase #735F65, title 22px w600 and
/// the right-side actions (gap 8). The legacy `ToolHeader` / `ATopbar` render through it.
class V4TopBar extends StatelessWidget {
  const V4TopBar({
    super.key,
    required this.title,
    this.eyebrow,
    this.eyebrowChild,
    this.onBack,
    this.actions = const <Widget>[],
    this.leading,
    this.padding = const EdgeInsets.only(top: 11, bottom: 16),
    this.titleSize = 22,
    this.backLabel = 'Geri',
    this.titleMaxLines = 2,
    this.backKey,
  });
  final String title;
  final String? eyebrow;
  final Widget? eyebrowChild;
  final VoidCallback? onBack;
  final List<Widget> actions;

  /// Replaces the back button and the titles (custom headers).
  final Widget? leading;
  final EdgeInsetsGeometry padding;
  final double titleSize;
  final String backLabel;
  final int titleMaxLines;

  /// Optional key for the back button (tests and callers find it by key).
  final Key? backKey;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // Theme colours (equal to the v4 hexes in light; readable in dark).
    final a = context.a;
    final eyebrowStyle = V4.t(11, weight: FontWeight.w600, color: a.onBgSoft, ls: 0.06, height: 1.27);
    final Widget? eyebrowWidget = eyebrowChild != null
        ? DefaultTextStyle.merge(style: eyebrowStyle, child: eyebrowChild!)
        : (eyebrow != null && eyebrow!.isNotEmpty)
            ? Text(eyebrow!.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: eyebrowStyle)
            : null;
    return Padding(
      padding: padding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Row(children: [
          Expanded(
            child: leading ??
                Row(children: [
                  if (onBack != null) ...[
                    // Own semantics node, so the back label never merges with the title.
                    Semantics(
                      container: true,
                      child: V4RoundButton(
                        key: backKey,
                        onTap: onBack,
                        semanticLabel: backLabel,
                        color: a.surface,
                        shadow: V4.cardShadow,
                        child: Transform.flip(flipX: rtl, child: V4Svg('<path d="M19 12H5M12 19l-7-7 7-7"/>', size: 20, color: a.ink)),
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      if (eyebrowWidget != null) ...[eyebrowWidget, const SizedBox(height: 2)],
                      Semantics(
                        header: true,
                        child: Text(title,
                            maxLines: titleMaxLines,
                            overflow: TextOverflow.ellipsis,
                            style: V4.t(titleSize, weight: FontWeight.w600, color: a.onBg, ls: -0.01, height: 1.25)),
                      ),
                    ]),
                  ),
                ]),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: 12),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < actions.length; i++) ...[if (i > 0) const SizedBox(width: 8), actions[i]],
            ]),
          ],
        ]),
      ),
    );
  }
}

/// Progress bar: track #F3E9EA, fill 90deg #FF8D89→#D93A40.
class V4Progress extends StatelessWidget {
  const V4Progress({super.key, required this.value, this.height = 8, this.track = V4.track, this.fill});
  final double value;
  final double height;
  final Color track;
  final Gradient? fill;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Stack(fit: StackFit.expand, children: [
          ColoredBox(color: track),
          FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: value.clamp(0.0, 1.0),
            child: DecoratedBox(decoration: BoxDecoration(gradient: fill ?? V4.progressGradient)),
          ),
        ]),
      ),
    );
  }
}

/// Tinted rounded icon tile (`width/height size; border-radius radius; background tint; color ink`).
class V4IconTile extends StatelessWidget {
  const V4IconTile({super.key, this.icon, this.svg, this.size = 44, this.radius = 14, required this.tint, required this.ink, this.iconSize = 22, this.child});
  final AIconData? icon;
  final String? svg;
  final double size;
  final double radius;
  final Color tint;
  final Color ink;
  final double iconSize;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(radius)),
      alignment: Alignment.center,
      child: child ??
          (svg != null
              ? V4Svg(svg!, size: iconSize, color: ink)
              : AIcon(icon!, size: iconSize, color: ink, strokeWidth: 1.7)),
    );
  }
}

/// Primary pill button (#D93A40, white 15px w600). [height] 52 by default.
class V4Button extends StatelessWidget {
  const V4Button({super.key, required this.label, this.onTap, this.height = 52, this.expand = true, this.bg = V4.primary, this.fg = V4.onPrimary, this.leading, this.fontSize = 15, this.shadow});
  final String label;
  final VoidCallback? onTap;
  final double height;
  final bool expand;
  final Color bg;
  final Color fg;
  final Widget? leading;
  final double fontSize;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: height,
          width: expand ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(height / 2), boxShadow: shadow),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            Text(label, style: V4.t(fontSize, weight: FontWeight.w600, color: fg, height: 1)),
          ]),
        ),
      ),
    );
  }
}

/// 60px floating action button (#D93A40, white icon, coral shadow).
class V4Fab extends StatelessWidget {
  const V4Fab({super.key, this.onTap, this.semanticLabel, this.size = 60});
  final VoidCallback? onTap;
  final String? semanticLabel;
  final double size;

  @override
  Widget build(BuildContext context) {
    return V4RoundButton(
      size: size,
      color: V4.primary,
      shadow: V4.fabShadow,
      onTap: onTap,
      semanticLabel: semanticLabel,
      child: const V4Svg('<path d="M12 5v14M5 12h14"/>', size: 26, color: V4.onPrimary, strokeWidth: 2),
    );
  }
}

/// A v4 screen pushed outside the shell (tool screens): fixed gradient behind a scrolling column.
class V4Screen extends StatelessWidget {
  const V4Screen({super.key, required this.children, this.bottomPadding = 40, this.overlay, this.mid = 300, this.end = 700, this.controller});
  final List<Widget> children;
  final double bottomPadding;
  final Widget? overlay;
  final double mid;
  final double end;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: V4PageBackground(
        mid: mid,
        end: end,
        child: AScope(
          child: Stack(children: [
            Positioned.fill(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: ListView(
                  controller: controller,
                  padding: EdgeInsets.only(bottom: bottomPadding + MediaQuery.paddingOf(context).bottom),
                  children: children,
                ),
              ),
            ),
            ?overlay,
          ]),
        ),
      ),
    );
  }
}

extension V4TokensX on AnacanTokens {
  /// True when the app runs the v4 palette.
  bool get isV4 => a.bg == V4.bg;
}

/// App-root sync of the [V4] palette brightness. On a light / dark switch every element below is rebuilt once,
/// so `const` widgets (which do not depend on the theme) repaint with the other [V4Color] values.
class V4BrightnessScope extends StatefulWidget {
  const V4BrightnessScope({super.key, required this.child});
  final Widget child;

  @override
  State<V4BrightnessScope> createState() => _V4BrightnessScopeState();
}

class _V4BrightnessScopeState extends State<V4BrightnessScope> {
  bool? _last;

  void _rebuildAll() {
    if (!mounted) return;
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
  }

  @override
  Widget build(BuildContext context) {
    final dark = AnacanTokens.of(context).isDark;
    V4.syncBrightness(dark);
    if (_last != null && _last != dark) WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll());
    _last = dark;
    return widget.child;
  }
}
