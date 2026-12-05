// Ported from: src/components/StartupScreen.tsx, src/components/SplashScreen.tsx, src/styles/startup.css
//              (.anacan-startup*, @keyframes startup-progress, prefers-reduced-motion), index.html (bootstrap splash)
//
// One widget for the whole visual hand-off: the native launch screen → the bootstrap splash shown while
// `runAppStartup` runs (index.html's `.anacan-startup`) → Index's 350 ms brand splash → the "auth loading"
// StartupScreen. index.html ships `brand-mark-white.png` at 120 px, but `startup.css` (linked after the inline
// style) repaints the screen cream, which leaves a white-on-cream mark; docs/HEADER_SPLASH_38.md says the
// bootstrap, splash and loading screens share the 96 px mark + wordmark, so the bootstrap phase renders this
// widget too (docs/flutter/APP_ROOT.md, "Parity notes").
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import '../../design/motion.dart' show animationsDisabled;
import '../../design/widgets/v4.dart' show V4, V4PageBackground;
import 'package:anacan/design/widgets/v4.dart' show V4Auto;

/// `src/assets/brand-mark.png` (512×512, coral disc).
const String kBrandMarkAsset = 'assets/images/brand-mark.png';

/// v4 page colour under the pink gradient (light); the end stop of the v4 page gradient.
const Color kStartupBackground = V4.bg;
const Color kStartupInk = V4.ink;

/// Dark page (`context.a.bg` of the dark palette).
const Color kStartupBackgroundDark = V4Auto(0xFF161922);
const Color kStartupInkDark = Color(0xFFFFFFFF);

/// v4 progress track (#F3E9EA) and coral bar (#D93A40).
const Color _kTrack = V4.track;
const Color _kBar = V4.primary;
const Color _kTrackDark = V4Auto(0x33FFFFFF);

/// v4 hero shadow `0 10px 28px rgba(217,58,64,.12)`.
final List<BoxShadow> _kMarkShadow = V4.heroShadow;

/// `<StartupScreen />`: `role="status" aria-label="Anacan" aria-busy`.
class StartupScreen extends StatelessWidget {
  const StartupScreen({super.key, this.dark});

  /// `html.dark`. Null → the ambient [Theme] brightness (Theme.of falls back to light without a theme).
  final bool? dark;

  @override
  Widget build(BuildContext context) {
    final isDark = dark ?? (Theme.of(context).brightness == Brightness.dark);
    final mq = MediaQuery.maybeOf(context);
    final pad = mq?.viewPadding ?? EdgeInsets.zero;
    final ink = isDark ? kStartupInkDark : kStartupInk;
    final content = Padding(
      // padding: max(24px, safe-top) 24px max(24px, safe-bottom)
      padding: EdgeInsets.fromLTRB(24, pad.top > 24 ? pad.top : 24, 24, pad.bottom > 24 ? pad.bottom : 24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _BrandMark(),
            const SizedBox(height: 20),
            // v4 brand title: Plus Jakarta 28 w600, -.01em.
            Text(
              'Anacan',
              textDirection: TextDirection.ltr,
              style: V4
                  .t(28, weight: FontWeight.w600, height: 1.2, ls: -0.01, color: ink)
                  .copyWith(decoration: TextDecoration.none),
            ),
            const SizedBox(height: 20),
            ExcludeSemantics(child: StartupProgress(dark: isDark)),
          ],
        ),
      ),
    );
    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Anacan',
      child: ColoredBox(
        color: isDark ? kStartupBackgroundDark : kStartupBackground,
        // Light: the v4 pink page gradient; dark: the flat dark page.
        child: isDark ? content : V4PageBackground(child: content),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: _kMarkShadow),
      child: Image.asset(kBrandMarkAsset, width: 96, height: 96, fit: BoxFit.contain, excludeFromSemantics: true),
    );
  }
}

/// `.anacan-startup-progress`: 48×3 track, a 24 px bar sliding to translateX(24px) and back
/// (1.4 s ease-in-out infinite alternate). Reduced motion: no animation, full width at 65 % opacity.
class StartupProgress extends StatefulWidget {
  const StartupProgress({super.key, this.dark = false});

  /// Dark page: a translucent white track.
  final bool dark;

  static const Duration period = Duration(milliseconds: 1400);

  @override
  State<StartupProgress> createState() => _StartupProgressState();
}

class _StartupProgressState extends State<StartupProgress> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: StartupProgress.period);
  bool? _reduced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = animationsDisabled(context);
    if (reduced == _reduced) return;
    _reduced = reduced;
    if (reduced) {
      _c.stop();
    } else {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = _reduced ?? false;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Container(
        width: 48,
        height: 3,
        color: widget.dark ? _kTrackDark : _kTrack,
        // A block child starts at the inline start; the keyframe moves it +24 px in both directions
        // (in RTL it slides out of the clipped track, as in the WebView).
        alignment: AlignmentDirectional.centerStart,
        child: reduced
            ? Opacity(
                opacity: 0.65,
                child: Container(
                  width: 48,
                  height: 3,
                  decoration: BoxDecoration(color: _kBar, borderRadius: BorderRadius.circular(3)),
                ),
              )
            : AnimatedBuilder(
                animation: _c,
                builder: (context, child) =>
                    Transform.translate(offset: Offset(24 * Curves.easeInOut.transform(_c.value), 0), child: child),
                child: Container(
                  width: 24,
                  height: 3,
                  decoration: BoxDecoration(color: _kBar, borderRadius: BorderRadius.circular(3)),
                ),
              ),
      ),
    );
  }
}

/// `<SplashScreen onComplete>`: the StartupScreen; GateHost owns the 350 ms timer and the once-per-process flag.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const StartupScreen();
}
