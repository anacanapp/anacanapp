// Ported from: (Flutter-only) prototype `dayPlan()`, `miniRing()`, `celebrate()` and the `[data-plan]` transition
//              check of `render()` (anacanapp/prototype/anacan-prototype.html), in the v4 card style of the homes.
//
// "Bu günün planı": a white card with a 44 px progress ring ("x/y"), the title and "N addım qalıb" / "Hamısı
// tamamlandı. Əla gün!", then one row per item (tick circle, label + sub, tinted icon tile). Tapping a tracked item
// opens its tool; tapping a manual item (walk, tummy time) toggles today's tick on this device. When every item is
// done the brand confetti runs and a "Möhtəşəm!" card opens, once per local day.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../domain/dates/local_date.dart' show todayKey;
import '../../../state/persisted_store.dart' show localStoreProvider;
import '../../partner/ui/confetti.dart' show showCelebrateConfetti;
import '../bump/bump_v4.dart' show bumpCheck;
import '../dashboard/water_widget.dart' show waterFallbackTargets;
import '../data/daily_logs.dart';
import '../home_inputs.dart';
import 'day_plan.dart';
import 'home_plan_copy.dart';

/// Opens the completion card; tests override it to observe the call.
typedef DayPlanCelebration = Future<void> Function(BuildContext context);

final dayPlanCelebrationProvider = Provider<DayPlanCelebration>((ref) => showDayPlanCelebration);

class DayPlanCard extends ConsumerStatefulWidget {
  const DayPlanCard({super.key, required this.stage, this.pregnancyWeek, this.margin = const EdgeInsets.only(top: 18)});

  /// `bump` | `mommy` | `flow`.
  final String stage;
  final int? pregnancyWeek;
  final EdgeInsetsGeometry margin;

  @override
  ConsumerState<DayPlanCard> createState() => _DayPlanCardState();
}

class _DayPlanCardState extends ConsumerState<DayPlanCard> {
  /// Day whose celebration is scheduled (guards rebuilds before the post-frame callback).
  String? _cheerDay;

  @override
  Widget build(BuildContext context) {
    final logsState = ref.watch(dailyLogsProvider);
    final logs = ref.read(dailyLogsProvider.notifier);
    final store = ref.watch(localStoreProvider);
    final uid = ref.watch(homeUserIdProvider);
    final vitamins = ref.watch(homeVitaminsTodayProvider);
    final kicks = ref.watch(homeKickSessionTodayProvider);
    final nav = ref.watch(homeNavigationProvider);
    final day = todayKey();

    final items = buildDayPlan(DayPlanInputs(
      stage: widget.stage,
      pregnancyWeek: widget.pregnancyWeek,
      vitamins: vitamins,
      kicks: kicks,
      water: logs.waterToday(day),
      waterGoal: waterFallbackTargets[widget.stage] ?? 8,
      moodLogged: ((logs.visibleTodayLog()?['mood'] as num?) ?? 0) > 0,
      manual: readPlanManualTicks(store, uid, day),
    ));
    final total = items.length;
    final done = items.where((i) => i.done).length;
    final loading = logsState.loading || vitamins.loading || kicks.loading;

    if (total > 0 && done == total && !loading && _cheerDay != day && !planCelebrated(store, uid, day)) {
      _cheerDay = day;
      markPlanCelebrated(store, uid, day);
      WidgetsBinding.instance.addPostFrameCallback((_) => _celebrate());
    }

    void onItem(DayPlanItem item) {
      unawaited(HapticFeedback.selectionClick());
      switch (item.action) {
        case DayPlanAction.tool:
          if (item.toolId != null) nav.openTool(item.toolId!);
        case DayPlanAction.manual:
          togglePlanManualTick(store, uid, day, item.id);
          setState(() {});
      }
    }

    return Container(
      key: const ValueKey('day-plan'),
      margin: widget.margin,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Semantics(
          container: true,
          label: '$done/$total',
          child: Row(children: [
            DayPlanRing(done: done, total: total),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Semantics(
                  header: true,
                  child: Text(homePlanText('plan_title', 'Bu günün planı'), style: V4.t(17, weight: FontWeight.w600, height: 1.3)),
                ),
                const SizedBox(height: 2),
                Text(
                  done == total
                      ? homePlanText('plan_all_done', 'Hamısı tamamlandı. Əla gün!')
                      : homePlanText('plan_left', '{n} addım qalıb', {'n': total - done}),
                  key: const ValueKey('day-plan-status'),
                  style: V4.t(12, color: V4.soft2, height: 1.3),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < items.length; i++) _PlanRow(item: items[i], first: i == 0, onTap: () => onItem(items[i])),
      ]),
    );
  }

  Future<void> _celebrate() async {
    if (!mounted) return;
    showCelebrateConfetti(context, onStart: () => unawaited(HapticFeedback.mediumImpact()));
    // The prototype opens the card 500 ms after the confetti starts.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    await ref.read(dayPlanCelebrationProvider)(context);
  }
}

/// Icon and tint per item id (prototype tones: vitamins yellow, water blue, kicks peach, tummy peach, walk green,
/// mood pink).
(AIconData, Color, Color) _look(String id) => switch (id) {
  'vit' => (AIcons.pill, V4.amberTint, V4.amberInk),
  'water' => (AIcons.droplets, V4.blueTint, V4.blueInk),
  'kick' => (AIcons.footprints, V4.coralTint, V4.primaryText),
  'tummy' => (AIcons.star, V4.coralTint, V4.primaryText),
  'walk' => (AIcons.footprints, V4.greenTint, V4.greenInk),
  _ => (AIcons.smile, V4.pinkTint, V4.primaryText),
};

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.item, required this.first, required this.onTap});
  final DayPlanItem item;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, tint, ink) = _look(item.id);
    return Semantics(
      button: true,
      checked: item.done,
      child: GestureDetector(
        key: ValueKey('day-plan-${item.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: V4.line))),
          child: Row(children: [
            _Check(on: item.done),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(
                  item.label,
                  style: V4.t(14, weight: FontWeight.w500, color: item.done ? V4.soft : V4.ink, height: 1.3).copyWith(
                    decoration: item.done ? TextDecoration.lineThrough : null,
                    decorationColor: V4.soft,
                  ),
                ),
                if (item.sub != null) ...[
                  const SizedBox(height: 2),
                  Text(item.sub!, style: V4.t(12, color: V4.soft2, height: 1.3)),
                ],
              ]),
            ),
            const SizedBox(width: 12),
            V4IconTile(icon: icon, size: 32, radius: 10, tint: tint, ink: ink, iconSize: 16),
          ]),
        ),
      ),
    );
  }
}

/// 24 px tick circle (prototype `.check`): a ring, or coral with a white tick.
class _Check extends StatelessWidget {
  const _Check({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 160),
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: on ? V4.primary : V4.surface,
      shape: BoxShape.circle,
      border: Border.all(color: on ? V4.primary : const V4Auto(0xFFD9C9CC), width: 1.5),
    ),
    child: on ? const V4Svg(bumpCheck, size: 12, color: V4.onPrimary, strokeWidth: 3) : null,
  );
}

/// `miniRing(done, total)`: 44 px, 5 px stroke, coral on coral-soft, "x/y" in the middle.
class DayPlanRing extends StatelessWidget {
  const DayPlanRing({super.key, required this.done, required this.total});
  final int done, total;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 44,
    height: 44,
    child: CustomPaint(
      painter: _RingPainter(value: total == 0 ? 0 : done / total, track: V4.coralTint, fill: V4.primary),
      child: Center(
        child: Text('$done/$total', key: const ValueKey('day-plan-ring'), style: V4.t(12, weight: FontWeight.w700, height: 1)),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.value, required this.track, required this.fill});
  final double value;
  final Color track, fill;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 5.0;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: 18);
    canvas.drawArc(rect, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track);
    final v = value.clamp(0.0, 1.0);
    if (v <= 0) return;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * v, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.track != track || old.fill != fill;
}

/// `celebrate()`: the "Möhtəşəm!" card over a dimmed page.
Future<void> showDayPlanCelebration(BuildContext context) => showDialog<void>(
  context: context,
  barrierColor: const Color(0x522A2120),
  builder: (context) => const DayPlanCelebrationCard(),
);

class DayPlanCelebrationCard extends StatelessWidget {
  const DayPlanCelebrationCard({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Semantics(
        liveRegion: true,
        child: Container(
          key: const ValueKey('day-plan-cheer'),
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          decoration: BoxDecoration(color: V4.surface, borderRadius: BorderRadius.circular(28), boxShadow: V4.cardShadow),
          child: Material(
            type: MaterialType.transparency,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const V4IconTile(icon: AIcons.partyPopper, size: 72, radius: 36, tint: V4.coralTint, ink: V4.primaryText, iconSize: 34),
              const SizedBox(height: 12),
              Text(homePlanText('cheer_title', 'Möhtəşəm!'), textAlign: TextAlign.center, style: V4.t(24, weight: FontWeight.w600, height: 1.2)),
              const SizedBox(height: 6),
              Text(
                homePlanText('cheer_body', 'Bu günün planını tam tamamladınız.'),
                textAlign: TextAlign.center,
                style: V4.t(14, color: V4.soft2, height: 1.45),
              ),
              const SizedBox(height: 16),
              V4Button(
                key: const ValueKey('day-plan-cheer-close'),
                label: homePlanText('cheer_close', 'Davam et'),
                onTap: () => Navigator.of(context).pop(),
              ),
            ]),
          ),
        ),
      ),
    ),
  );
}
