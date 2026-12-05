// Ported from: src/styles/anacan-design.css (.a-icon-btn, .a-card), src/components/ui/input.tsx (shadcn Input),
//              framer-motion initial/animate/exit props used by the entry screens (InitialLanguageScreen,
//              AuthScreen, ResetPassword, consent gate …)
//
// Small building blocks shared by the entry-flow gates, in the v4 "Yeni Dizayn" style (2026-12): v4 page
// background, 46px white round buttons, soft-fill fields inside white cards and solid coral pill buttons.
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';

/// `@/assets/brand-mark.png`.
const String kBrandMarkAsset = 'assets/images/entry/brand-mark.png';

/// `public/brand-mark*.png` are not used here; flags live in `assets/images/entry/flags/<iso>.png`.
String flagAsset(String iso) => 'assets/images/entry/flags/${iso.toLowerCase()}.png';

/// Inline `style={{ fontSize, fontWeight, letterSpacing: 'Xem', lineHeight }}` → [TextStyle].
/// Default line height 1.5 (Tailwind preflight, inherited), CSS half-leading.
TextStyle css(double size, FontWeight weight, {Color? color, double? lsEm, double? lsPx, double height = 1.5}) =>
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      leadingDistribution: TextLeadingDistribution.even,
      letterSpacing: lsPx ?? (lsEm == null ? null : lsEm * size),
    );

/// CSS `box-shadow: x y blur spread color` (Flutter's blurRadius = CSS blur / 2 sigma-wise is handled by
/// [BoxShadow] itself: blurRadius equals the CSS blur length).
BoxShadow cssShadow(double y, double blur, double spread, Color color, {double x = 0}) =>
    BoxShadow(offset: Offset(x, y), blurRadius: blur, spreadRadius: spread, color: color);

// ── v4 page ─────────────────────────────────────────────────────────────────────────────────────

/// `0 12px 28px rgba(217,58,64,.35)`: the big bottom primary action.
final List<BoxShadow> kEntryPrimaryShadow = [v4Shadow(12, 28, const V4Auto(0x59D93A40))];

/// Full-screen entry page: v4 background (pink gradient in light, flat `bg` in dark) and the safe area
/// (status bar / notch on top, home indicator at the bottom) applied to [child].
class EntryPage extends StatelessWidget {
  const EntryPage({super.key, required this.child, this.safeTop = true, this.safeBottom = true});
  final Widget child;
  final bool safeTop;
  final bool safeBottom;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Material(
      type: MaterialType.transparency,
      child: AScope(
        child: V4AdaptiveBackground(
          child: SizedBox.expand(
            child: Padding(
              padding: EdgeInsets.only(top: safeTop ? pad.top : 0, bottom: safeBottom ? pad.bottom : 0),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Buttons, fields ────────────────────────────────────────────────────────────────────────────

/// v4 round header button: 46px surface circle, card shadow, ink icon (`.a-icon-btn` in the old style).
class EntryIconButton extends StatelessWidget {
  const EntryIconButton({super.key, required this.child, required this.onTap, this.size = 46, this.semanticLabel});
  final Widget child;
  final VoidCallback? onTap;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.45 : 1,
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: a.surface, shape: BoxShape.circle, boxShadow: V4.cardShadow),
            child: IconTheme.merge(data: IconThemeData(color: a.ink), child: child),
          ),
        ),
      ),
    );
  }
}

/// v4 primary pill: solid coral, white 15/16px w600 label; [height] 52 inside cards, 60 (with the coral shadow) for
/// the main bottom action. Disabled / busy = the same colour at [dimmedOpacity]. [gestureKey] goes on the
/// [GestureDetector] (tests read its `onTap`).
class EntryPrimaryButton extends StatelessWidget {
  const EntryPrimaryButton({
    super.key,
    this.gestureKey,
    required this.child,
    required this.onTap,
    this.enabled = true,
    this.dimmed = false,
    this.height = 60,
    this.dimmedOpacity = 0.45,
    this.animate = true,
  });

  final Key? gestureKey;
  final Widget child;
  final VoidCallback? onTap;

  /// Semantics `enabled`.
  final bool enabled;

  /// Rendered at [dimmedOpacity] (disabled or busy).
  final bool dimmed;
  final double height;
  final double dimmedOpacity;
  final bool animate;

  /// The label style of the button.
  static TextStyle labelStyle(double height) =>
      AV4.text(height >= 56 ? 16 : 15, weight: FontWeight.w600, color: const Color(0xFFFFFFFF), height: 1.25);

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final big = height >= 56;
    final box = Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: a.coral,
        borderRadius: BorderRadius.circular(height / 2),
        boxShadow: big && !dimmed ? kEntryPrimaryShadow : null,
      ),
      child: DefaultTextStyle.merge(style: labelStyle(height), child: child),
    );
    return GestureDetector(
      key: gestureKey,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Semantics(
        button: true,
        enabled: enabled,
        child: animate
            ? AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                curve: ACurves.cssEase,
                opacity: dimmed ? dimmedOpacity : 1,
                child: box,
              )
            : Opacity(opacity: dimmed ? dimmedOpacity : 1, child: box),
      ),
    );
  }
}

/// v4 brand / hero icon tile: tinted rounded square with an icon in the tint ink.
class EntryIconTile extends StatelessWidget {
  const EntryIconTile({
    super.key,
    required this.icon,
    required this.tint,
    required this.ink,
    this.size = 64,
    this.iconSize = 28,
    this.radius,
    this.shadow,
  });
  final AIconData icon;
  final Color tint;
  final Color ink;
  final double size;
  final double iconSize;
  final double? radius;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(radius ?? size * 0.34), boxShadow: shadow),
        child: AIcon(icon, size: iconSize, color: ink, strokeWidth: 1.8),
      );
}

/// Entry text field in the v4 style. Inside a white card ([inCard], default) it uses the soft fill with a 1px line
/// (radius 24); on the page it is a white pill (radius 28, no border). Height 56, leading icon 18 soft, 15px text.
/// The focused field shows a coral outline ([focusColor]).
class EntryField extends StatefulWidget {
  const EntryField({
    super.key,
    required this.icon,
    this.controller,
    this.placeholder,
    this.obscure = false,
    this.trailing,
    this.focusColor,
    this.height = 56,
    this.radius,
    this.paddingStart = 48,
    this.inCard = true,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.style,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.enabled = true,
    this.semanticLabel,
    this.autofillHints,
    this.fieldKey,
  });

  final AIconData icon;
  final TextEditingController? controller;
  final String? placeholder;
  final bool obscure;
  final Widget? trailing;

  /// Focus outline colour (coral by default).
  final Color? focusColor;
  final double height;
  final double? radius;
  final double paddingStart;
  final bool inCard;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final TextStyle? style;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final bool enabled;
  final String? semanticLabel;
  final Iterable<String>? autofillHints;
  final Key? fieldKey;

  /// The decoration shared by every v4 entry field (also the country trigger in the auth form).
  static BoxDecoration decoration(BuildContext context, {bool inCard = true, bool focused = false, Color? focusColor, double? radius}) {
    final a = context.a;
    final border = focused
        ? Border.all(color: focusColor ?? a.coral, width: 1.5)
        : inCard
            ? Border.all(color: a.line)
            : null;
    return BoxDecoration(
      color: AV4.fieldFill(context, inCard: inCard),
      borderRadius: BorderRadius.circular(radius ?? (inCard ? 24 : 28)),
      border: border,
    );
  }

  @override
  State<EntryField> createState() => _EntryFieldState();
}

class _EntryFieldState extends State<EntryField> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final focused = _focus.hasFocus;
    final accent = widget.focusColor ?? a.coral;
    final base = widget.style ?? AV4.text(15, color: a.ink, height: 1.25);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      curve: ACurves.tailwind,
      height: widget.height,
      decoration: EntryField.decoration(context,
          inCard: widget.inCard, focused: focused, focusColor: accent, radius: widget.radius),
      child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(
          child: Padding(
            padding: EdgeInsetsDirectional.only(start: widget.paddingStart - 2, end: widget.trailing != null ? 46 : 18),
            child: Center(
              child: TextField(
                key: widget.fieldKey,
                controller: widget.controller,
                focusNode: _focus,
                enabled: widget.enabled,
                obscureText: widget.obscure,
                keyboardType: widget.keyboardType,
                textCapitalization: widget.textCapitalization,
                inputFormatters: widget.inputFormatters,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
                textInputAction: widget.textInputAction,
                autofillHints: widget.autofillHints,
                autocorrect: false,
                enableSuggestions: !widget.obscure,
                style: base,
                cursorColor: a.coral,
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: widget.placeholder,
                  hintStyle: base.copyWith(color: AV4.placeholder(context)),
                  semanticCounterText: widget.semanticLabel,
                ),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          start: 18,
          child: IgnorePointer(
            child: AIcon(widget.icon, size: 18, color: focused ? accent : a.inkSoft),
          ),
        ),
        if (widget.trailing != null) PositionedDirectional(end: 16, child: widget.trailing!),
      ]),
    );
  }
}

/// `w-6 h-6 border-[3px] border-white/30 border-t-white rounded-full` rotating 0.8 s linear (framer) or
/// `animate-spin` (1 s) — [period] picks which.
class EntryRingSpinner extends StatefulWidget {
  const EntryRingSpinner({
    super.key,
    this.size = 24,
    this.stroke = 3,
    this.color = const Color(0xFFFFFFFF),
    this.trackColor = const V4Auto(0x4DFFFFFF),
    this.period = const Duration(milliseconds: 800),
    this.topGap = false,
  });

  /// `border-white border-t-transparent` (ResetPassword): the top quarter is the gap instead of the accent.
  final bool topGap;
  final double size, stroke;
  final Color color, trackColor;
  final Duration period;

  @override
  State<EntryRingSpinner> createState() => _EntryRingSpinnerState();
}

class _EntryRingSpinnerState extends State<EntryRingSpinner> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!animationsDisabled(context) && !_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c,
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _RingPainter(widget.stroke, widget.color, widget.trackColor, topGap: widget.topGap),
        ),
      );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.stroke, this.color, this.track, {this.topGap = false});
  final bool topGap;
  final double stroke;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    if (topGap) {
      canvas.drawArc(rect, -math.pi / 4, math.pi * 3 / 2, false, p..color = color);
      return;
    }
    canvas.drawArc(rect, 0, math.pi * 2, false, p..color = track);
    // border-top only: the top quarter (−135° … −45°).
    canvas.drawArc(rect, -math.pi * 3 / 4, math.pi / 2, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color || old.track != track || old.stroke != stroke;
}

/// lucide `Loader2` + `animate-spin` (1 s linear).
class EntryLoader extends StatefulWidget {
  const EntryLoader({super.key, this.size = 16, this.color});
  final double size;
  final Color? color;

  @override
  State<EntryLoader> createState() => _EntryLoaderState();
}

class _EntryLoaderState extends State<EntryLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!animationsDisabled(context) && !_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _c, child: AIcon(AIcons.loaderCircle, size: widget.size, color: widget.color));
}

// ── framer-motion helpers ─────────────────────────────────────────────────────────────────────

/// framer `initial={{opacity, x, y, scale}} animate={{opacity: 1, x: 0, y: 0, scale: 1}}`.
///
/// * [duration] given → one tween over every property with framer's default ease.
/// * otherwise → x/y/scale follow [spring] (framer default for transforms: 500/25, or `type: 'spring'`
///   configs), opacity a 300 ms tween.
///
/// Reduced motion → rendered in the final state.
class MotionIn extends StatefulWidget {
  const MotionIn({
    super.key,
    required this.child,
    this.opacity = 0,
    this.offset = Offset.zero,
    this.scale = 1,
    this.delay = Duration.zero,
    this.duration,
    this.spring,
  });

  final Widget child;
  final double opacity;
  final Offset offset;
  final double scale;
  final Duration delay;
  final Duration? duration;
  final SpringDescription? spring;

  @override
  State<MotionIn> createState() => _MotionInState();
}

class _MotionInState extends State<MotionIn> with TickerProviderStateMixin {
  late final AnimationController _fade =
      AnimationController(vsync: this, duration: widget.duration ?? const Duration(milliseconds: 300));
  late final AnimationController _move = AnimationController.unbounded(vsync: this, value: 0);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (animationsDisabled(context)) {
      _fade.value = 1;
      _move.value = 1;
      return;
    }
    Future<void>.delayed(widget.delay, () {
      if (!mounted) return;
      _fade.forward();
      if (widget.duration != null) {
        _move.animateTo(1, duration: widget.duration, curve: ACurves.framerDefault);
      } else {
        _move.animateWith(SpringSimulation(widget.spring ?? ASprings.transform, 0, 1, 0));
      }
    });
  }

  @override
  void dispose() {
    _fade.dispose();
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_fade, _move]),
        child: widget.child,
        builder: (context, child) {
          final f = widget.duration != null ? ACurves.framerDefault.transform(_fade.value) : _fade.value;
          final m = _move.value;
          final o = widget.opacity + (1 - widget.opacity) * f;
          final offset = widget.offset * (1 - m);
          final s = widget.scale + (1 - widget.scale) * m;
          Widget out = child!;
          if (s != 1) out = Transform.scale(scale: s, child: out);
          if (offset != Offset.zero) out = Transform.translate(offset: offset, child: out);
          return o >= 1 ? out : Opacity(opacity: o.clamp(0.0, 1.0), child: out);
        },
      );
}

/// `<AnimatePresence mode="wait">` around one keyed child: the old child plays [exitOffset]/fade over
/// [exitDuration], then the new child mounts (its own [MotionIn] plays the enter animation).
class PresenceSwitcher extends StatefulWidget {
  const PresenceSwitcher({
    super.key,
    required this.childKey,
    required this.child,
    this.exitOffset = Offset.zero,
    this.exitDuration = const Duration(milliseconds: 300),
  });

  final Object childKey;
  final Widget child;
  final Offset exitOffset;
  final Duration exitDuration;

  @override
  State<PresenceSwitcher> createState() => _PresenceSwitcherState();
}

class _PresenceSwitcherState extends State<PresenceSwitcher> with SingleTickerProviderStateMixin {
  late Object _shownKey = widget.childKey;
  late Widget _shown = widget.child;
  late final AnimationController _exit = AnimationController(vsync: this, duration: widget.exitDuration);

  @override
  void didUpdateWidget(PresenceSwitcher old) {
    super.didUpdateWidget(old);
    if (widget.childKey == _shownKey) {
      _shown = widget.child;
      return;
    }
    if (animationsDisabled(context)) {
      _swap();
      return;
    }
    if (!_exit.isAnimating) {
      _exit.forward(from: 0).whenComplete(() {
        if (mounted) setState(_swap);
      });
    }
  }

  void _swap() {
    _shownKey = widget.childKey;
    _shown = widget.child;
    _exit.value = 0;
  }

  @override
  void dispose() {
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _exit,
        child: KeyedSubtree(key: ValueKey(_shownKey), child: _shown),
        builder: (context, child) {
          final v = ACurves.framerDefault.transform(_exit.value);
          if (v == 0) return child!;
          return Opacity(
            opacity: 1 - v,
            child: Transform.translate(offset: widget.exitOffset * v, child: child),
          );
        },
      );
}

/// Brand mark image (`<img src={logoImage}>`).
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, required this.size});
  final double size;
  @override
  Widget build(BuildContext context) =>
      Image.asset(kBrandMarkAsset, width: size, height: size, fit: BoxFit.contain, semanticLabel: 'Anacan');
}

/// CSS `text-transform: uppercase` under `lang` = az / tr (and Crimean Tatar): `i` → `İ` (dotted capital), like
/// the browser does; other languages use the default mapping.
String cssUppercase(String text, String language) {
  final l = language.toLowerCase();
  if (l == 'az' || l == 'tr' || l == 'crh') return text.replaceAll('i', 'İ').toUpperCase();
  return text.toUpperCase();
}
