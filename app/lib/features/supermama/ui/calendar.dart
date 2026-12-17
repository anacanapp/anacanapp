// Ported from: content/supermama-integration/v2/app.html (`calendar()`: the "Dərs təqvimi" concept screen)
//
// A seven-day strip from today (a dot marks days with classes) and the classes of the chosen day, with the same
// booking / waitlist card as the hub. The schedule comes from supermama_schedule_v1 (14 days).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../domain/js_compat.dart' show DomainClock;
import '../../settings/ui/settings_ui.dart' show px;
import '../data/api.dart';
import '../supermama_providers.dart';
import 'hub.dart' show SmClassCard, smDate;
import 'sm_ui.dart';
import 'supermama_tool.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// The classes that start on [day] (local time), earliest first.
List<SmClass> smClassesOn(List<SmClass> classes, DateTime day) {
  final d = _day(day);
  return [for (final c in classes) if (_day(c.startsAt.toLocal()) == d) c]..sort((x, y) => x.startsAt.compareTo(y.startsAt));
}

class SupermamaCalendar extends ConsumerStatefulWidget {
  const SupermamaCalendar({super.key});
  @override
  ConsumerState<SupermamaCalendar> createState() => _SupermamaCalendarState();
}

class _SupermamaCalendarState extends ConsumerState<SupermamaCalendar> {
  late DateTime _selected = _day(DomainClock.now());

  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final a = context.a;
    final today = _day(DomainClock.now());
    final schedule = ref.watch(supermamaScheduleQuery);
    final classes = schedule.data ?? const <SmClass>[];
    final days = [for (var i = 0; i < 7; i++) today.add(Duration(days: i))];
    final list = smClassesOn(classes, _selected);
    return SmWrap(children: [
      Row(children: [
        for (var i = 0; i < days.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: _DayButton(day: days[i], on: days[i] == _selected, dot: smClassesOn(classes, days[i]).isNotEmpty, onTap: () => setState(() => _selected = days[i]))),
        ],
      ]),
      const SizedBox(height: 4),
      if (schedule.isError) SmMessage(t('loading_error'), ok: false),
      if (!schedule.isPending && !schedule.isError && list.isEmpty)
        SmBox(small: true, child: Text(t('day_empty'), textAlign: TextAlign.center, style: px(14, color: a.onBgFaint, height: 1.4))),
      for (final c in list) SmClassCard(key: ValueKey('sm-class-${c.id}'), item: c, showDate: false),
    ]);
  }
}

class _DayButton extends StatelessWidget {
  const _DayButton({required this.day, required this.on, required this.dot, required this.onTap});
  final DateTime day;
  final bool on;
  final bool dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final a = context.a;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        key: ValueKey('sm-day-${day.month}-${day.day}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 64,
          decoration: BoxDecoration(color: on ? a.coral : a.surface.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(18)),
          child: Stack(children: [
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(smDate(day, 'EEE', sm.language), maxLines: 1, style: px(12, weight: FontWeight.w600, color: on ? a.onCoral : a.inkSoft, height: 1.3)),
                Text('${day.day}', style: px(18, weight: FontWeight.w700, color: on ? a.onCoral : a.ink, height: 1.25)),
              ]),
            ),
            if (dot)
              Positioned(
                bottom: 7,
                left: 0,
                right: 0,
                child: Center(child: Container(width: 4, height: 4, decoration: BoxDecoration(color: on ? a.onCoral : a.coral, shape: BoxShape.circle))),
              ),
          ]),
        ),
      ),
    );
  }
}
