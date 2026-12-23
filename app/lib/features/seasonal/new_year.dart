// Flutter addition (New Year 2027, owner request 23 Dec 2026): a few quiet New Year touches on top of the v4 design.
// No new screens and no layout change; prototype: claude.ai artifact "Anacan · Yeni il abuhavası prototipi".
//
// - Home: a small gold star with "Yeni iliniz mübarək" above the stage header (not during pregnancy loss recovery).
// - Home: once a day, a light 3 second snowfall over the screen. It never blocks taps and is skipped when the system
//   asks for reduced motion.
// - Bottom navigation: the dot under the active tab becomes a small gold star.
// - Splash: a small gold star beside the brand mark.
//
// Everything shows only from 22 December to 7 January (Baku time, UTC+4), so it switches itself off on 8 January,
// and only while the Remote Config flag `seasonal_new_year` is not "false" (a kill switch for the next launch).
// [newYearSeasonProvider] is false unless the app wiring overrides it, so tests and goldens never depend on the date.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../services/remote_config/remote_config.dart' show remoteFlagsServiceProvider;
import '../../state/persisted_store.dart' show localStoreProvider;
import '../settings/copy/feature_copy.dart' as copy show seasonalText;

/// Muted gold, decoration only (stars, snow sparkle). Text keeps the theme's ink colours.
const Color kNewYearGold = Color(0xFFC9A24B);
const Color kNewYearGoldLight = Color(0xFFE9CD82);

/// Whether [now] falls in the New Year window: 22 December 00:00 – 7 January 23:59, Baku time (UTC+4).
bool isNewYearSeason(DateTime now) {
  final baku = now.toUtc().add(const Duration(hours: 4));
  return (baku.month == 12 && baku.day >= 22) || (baku.month == 1 && baku.day <= 7);
}

/// The Baku calendar day of [now], `yyyy-mm-dd` (once-a-day snowfall).
String bakuDay(DateTime now) {
  final b = now.toUtc().add(const Duration(hours: 4));
  return '${b.year}-${b.month.toString().padLeft(2, '0')}-${b.day.toString().padLeft(2, '0')}';
}

/// False here; the app wiring ([newYearSeasonLive]) supplies the date window and the remote flag.
final newYearSeasonProvider = Provider<bool>((ref) => false, name: 'newYearSeasonProvider');

/// The real value for the app wiring: the date window and `seasonal_new_year`.
bool newYearSeasonLive(Ref ref) => ref.watch(remoteFlagsServiceProvider).flags.seasonalNewYear && isNewYearSeason(DateTime.now());

/// Four-pointed star (the prototype's sparkle).
class NewYearStar extends StatelessWidget {
  const NewYearStar({super.key, this.size = 12, this.color = kNewYearGold});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(size: Size.square(size), painter: _StarPainter(color)));
}

class _StarPainter extends CustomPainter {
  const _StarPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final k = r * 0.14;
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + k, c.dy - k, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + k, c.dy + k, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - k, c.dy + k, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - k, c.dy - k, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.color != color;
}

/// Home: "✦ Yeni iliniz mübarək" above the stage header, and the once-a-day snowfall. Nothing out of season.
class NewYearGreeting extends ConsumerStatefulWidget {
  const NewYearGreeting({super.key});

  /// LocalStore key of the last Baku day the snowfall played.
  static const String snowKey = 'anacan:new-year-snow';

  @override
  ConsumerState<NewYearGreeting> createState() => _NewYearGreetingState();
}

class _NewYearGreetingState extends ConsumerState<NewYearGreeting> {
  bool _snowChecked = false;

  void _maybeSnow() {
    if (_snowChecked) return;
    _snowChecked = true;
    if (animationsDisabled(context)) return;
    final store = ref.read(localStoreProvider);
    final today = bakuDay(DateTime.now());
    if (store.getItem(NewYearGreeting.snowKey) == today) return;
    store.setItem(NewYearGreeting.snowKey, today);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final overlay = Overlay.maybeOf(context, rootOverlay: true);
      if (overlay == null) return;
      late final OverlayEntry entry;
      entry = OverlayEntry(builder: (_) => NewYearSnowfall(onDone: () => entry.remove()));
      overlay.insert(entry);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(newYearSeasonProvider)) return const SizedBox.shrink();
    _maybeSnow();
    final text = copy.seasonalText();
    return Padding(
      key: const ValueKey('new-year-greeting'),
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Row(children: [
        const NewYearStar(size: 11),
        const SizedBox(width: 6),
        Flexible(
          child: Text(text('greeting'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: V4.t(12.5, weight: FontWeight.w600, color: context.a.onBgSoft, height: 1.3)),
        ),
      ]),
    );
  }
}

/// About 24 soft flakes drifting down for [duration], fading out at the end; never takes taps.
class NewYearSnowfall extends StatefulWidget {
  const NewYearSnowfall({super.key, this.onDone, this.duration = const Duration(seconds: 3), this.seed = 2027});
  final VoidCallback? onDone;
  final Duration duration;
  final int seed;

  @override
  State<NewYearSnowfall> createState() => _NewYearSnowfallState();
}

class _NewYearSnowfallState extends State<NewYearSnowfall> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  late final List<_Flake> _flakes = () {
    final r = math.Random(widget.seed);
    return [
      for (var i = 0; i < 24; i++)
        _Flake(x: r.nextDouble(), delay: r.nextDouble() * 0.35, size: 2.5 + r.nextDouble() * 3.5, drift: (r.nextDouble() - 0.5) * 0.08, gold: i % 6 == 0),
    ];
  }();

  @override
  void initState() {
    super.initState();
    unawaited(_c.forward().whenComplete(() => widget.onDone?.call()));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: CustomPaint(key: const ValueKey('new-year-snowfall'), size: Size.infinite, painter: _SnowPainter(_c, _flakes)),
          ),
        ),
      );
}

class _Flake {
  const _Flake({required this.x, required this.delay, required this.size, required this.drift, required this.gold});
  final double x, delay, size, drift;
  final bool gold;
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.t, this.flakes) : super(repaint: t);
  final Animation<double> t;
  final List<_Flake> flakes;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    // Fade in over the first 10 %, out over the last 25 %.
    final fade = v < 0.1 ? v / 0.1 : (v > 0.75 ? (1 - v) / 0.25 : 1.0);
    for (final f in flakes) {
      final p = ((v - f.delay) / (1 - f.delay)).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final y = -10 + p * (size.height * 0.75);
      final x = (f.x + f.drift * math.sin(p * math.pi * 2)) * size.width;
      final base = f.gold ? kNewYearGoldLight : const Color(0xFFFFFFFF);
      final paint = Paint()
        ..color = base.withValues(alpha: 0.85 * fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.6);
      canvas.drawCircle(Offset(x, y), f.size / 2, paint);
      // A faint coral halo so white flakes read on the light page.
      canvas.drawCircle(Offset(x, y), f.size / 2 + 0.8,
          Paint()
            ..color = const Color(0xFFD93A40).withValues(alpha: 0.10 * fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8);
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) => false;
}
