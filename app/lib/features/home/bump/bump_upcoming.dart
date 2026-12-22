// Ported from: (Flutter-only) prototype `upcoming()` (anacanapp/prototype/anacan-prototype.html) in the bump home's v4
//              card style: "Qarşıda" + "Görüş" link, timeline rows (date block, title, sub, "Bu gün" / "Sabah" /
//              "N gün" chip), the compact medical disclaimer below.
//
// Shown only while `pregnancy_milestones_enabled` is on (the v4 bump artboard has no appointments list; the
// appointments stay in the calendar otherwise). Appointment rows open the appointment sheet, the hospital-bag row
// opens the bag tool, other milestone rows are informational.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../domain/js_compat.dart' show DomainClock;
import '../../../state/user_store.dart';
import '../appointments/appointment_sheet.dart' show rd;
import '../appointments/upcoming_appointments.dart' show appointmentSheetOpenerProvider, dateFnsFormat;
import '../data/appointments.dart';
import '../home_inputs.dart';
import '../plan/home_plan_copy.dart';
import 'bump_v4.dart';
import 'pregnancy_milestones.dart';

class BumpUpcoming extends ConsumerWidget {
  const BumpUpcoming({super.key, this.now});
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(homePregnancyMilestonesEnabledProvider)) return const SizedBox.shrink();
    final preg = ref.watch(userStoreProvider).getPregnancyData();
    if (preg == null) return const SizedBox.shrink();
    final uid = ref.watch(homeUserIdProvider);
    final appointments = uid == null
        ? const <Appointment>[]
        : (ref.watch(appointmentsQuery).data ?? const <Appointment>[]);
    final n = (now ?? DomainClock.now)();
    final today = DateTime(n.year, n.month, n.day);
    final events = upcomingPregnancyEvents(
      today: today,
      appointments: appointments,
      milestones: true,
      lastPeriod: preg.lastPeriodDate,
      dueDate: preg.dueDate,
    );
    final open = ref.read(appointmentSheetOpenerProvider);
    final nav = ref.watch(homeNavigationProvider);

    return Column(
      key: const ValueKey('bump-upcoming'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        BumpSectionHeader(
          title: homePlanText('upcoming_title', 'Qarşıda'),
          link: uid == null ? null : rd('upcoming_add'),
          linkKey: const ValueKey('bump-upcoming-add'),
          onLink: () => open(context),
        ),
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
          child: events.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(rd('upcoming_empty'), style: V4.t(13, color: V4.soft2, height: 1.4)),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < events.length; i++)
                      _EventRow(
                        event: events[i],
                        today: today,
                        first: i == 0,
                        onTap: switch (events[i]) {
                          UpcomingEvent(appointment: final a?) => () => open(context, appointment: a),
                          UpcomingEvent(milestone: PregnancyMilestone(toolId: final tool?)) => () => nav.openTool(tool),
                          _ => null,
                        },
                      ),
                  ],
                ),
        ),
        if (events.any((e) => e.milestone != null)) const BumpDisclaimerFootnote(margin: EdgeInsets.only(top: 8)),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.today, required this.first, this.onTap});
  final UpcomingEvent event;
  final DateTime today;
  final bool first;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final d = event.date;
    final days = DateTime.utc(
      d.year,
      d.month,
      d.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    final when = days == 0
        ? rd('today')
        : days == 1
        ? rd('tomorrow')
        : rd('in_days', {'n': days});
    final soon = days <= 7;
    final id = event.appointment?.id ?? 'ms-${event.milestone?.id}';
    final row = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: first ? null : const Border(top: BorderSide(color: V4.line)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(color: V4.coralTint, borderRadius: BorderRadius.circular(14)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${d.day}',
                  style: V4.t(16, weight: FontWeight.w700, color: V4.primaryText, height: 1.1),
                ),
                Text(
                  dateFnsFormat(d, 'MMM'),
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: V4.t(10, color: V4.primaryText, height: 1.2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V4.t(14, weight: FontWeight.w600, height: 1.3),
                ),
                if (event.sub.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  // Up to 3 lines: the "check with your doctor" ending must stay visible.
                  Text(
                    event.sub,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: V4.t(12, color: V4.soft2, height: 1.35),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: soon ? V4.coralTint : V4.surfaceSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              when,
              style: V4.t(12, weight: FontWeight.w600, color: soon ? V4.primaryText : V4.soft, height: 1),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return KeyedSubtree(key: ValueKey('bump-upcoming-$id'), child: row);
    return Semantics(
      button: true,
      child: GestureDetector(
        key: ValueKey('bump-upcoming-$id'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: row,
      ),
    );
  }
}
