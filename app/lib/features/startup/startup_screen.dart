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
import '../../design/widgets/v4.dart' show V4;
import '../seasonal/new_year.dart' show NewYearStar, kNewYearGoldLight;

/// `src/assets/brand-mark.png` (512×512, coral disc). Kept for the admission screens.
const String kBrandMarkAsset = 'assets/images/brand-mark.png';

/// `public/brand-mark-white.png`: the white mark on a transparent ground (brand rule: white mark on coral,
/// never inside a circle or round badge).
const String kBrandMarkWhiteAsset = 'assets/images/brand-mark-white.png';

/// Full-bleed brand coral (#D93A40), the same as the native launch screens, so the hand-off has no flash.
const Color kStartupBackground = Color(0xFFD93A40);
const Color kStartupInk = Color(0xFFFFFFFF);

/// Dark mode keeps the coral splash (the launch screen is the brand moment, not a themed page).
const Color kStartupBackgroundDark = kStartupBackground;
const Color kStartupInkDark = kStartupInk;

/// Progress on coral: a translucent white track and a white bar.
const Color _kTrack = Color(0x4DFFFFFF);
const Color _kBar = Color(0xFFFFFFFF);
const Color _kTrackDark = _kTrack;

/// `<StartupScreen />`: `role="status" aria-label="Anacan" aria-busy`.
class StartupScreen extends StatelessWidget {
  const StartupScreen({super.key, this.dark, this.newYear = false});

  /// New Year window (features/seasonal/new_year.dart): a small gold star beside the mark.
  final bool newYear;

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
            if (newYear)
              SizedBox(
                width: 112,
                height: 112,
                child: Stack(clipBehavior: Clip.none, children: [
                  const _BrandMark(),
                  const Positioned(top: -6, right: -14, child: NewYearStar(key: ValueKey('startup-new-year-star'), size: 18, color: kNewYearGoldLight)),
                  const Positioned(top: 18, right: -24, child: NewYearStar(size: 8, color: kNewYearGoldLight)),
                ]),
              )
            else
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
        // Full-screen coral in both themes.
        child: SizedBox.expand(child: content),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    // The bare white mark: no disc, no circle, no shadow.
    return Image.asset(kBrandMarkWhiteAsset, width: 112, height: 112, fit: BoxFit.contain, excludeFromSemantics: true);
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
