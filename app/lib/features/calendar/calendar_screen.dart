// Ported from: src/components/CalendarScreen.tsx (ScreenId `calendar`: month grid with cycle / appointment / mood
//              markers, legend, selected-day details, add / edit appointment), src/hooks/usePeriodDayLogs.ts (query)
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/js_compat.dart' show DomainClock;

import '../../core/cache/cache.dart';
import '../../core/data/row.dart' hide Row;
import '../../core/i18n/date_utils.dart' show formatDatePattern;
import '../../core/i18n/tr.dart';
import '../../design/design.dart';
import '../../domain/cycle/cycle_utils.dart';
import '../../domain/cycle/period_flow.dart';
import '../../domain/dates/local_date.dart';
import '../../state/user_store.dart';
import '../home/appointments/upcoming_appointments.dart' show appointmentSheetOpenerProvider, dateFnsFormat;
import '../home/data/appointments.dart';
import '../home/data/daily_logs.dart';
import '../home/data/home_repository.dart';
import '../home/home_inputs.dart';
import '../home/widgets/home_widgets.dart';

/// `usePeriodDayLogs()` — key `['period-day-logs', userId, undefined, undefined]`, stale 0.
final periodDayLogsQuery = queryProvider<Rows>((ref) {
  final userId = ref.watch(homeUserIdProvider);
  return QueryOptions<Rows>(
    queryKey: ['period-day-logs', userId, null, null],
    enabled: userId != null,
    staleTime: Duration.zero,
    codec: QueryCodecs.rows,
    queryFn: (_) async => userId == null ? <Map<String, dynamic>>[] : ref.read(homeRepositoryProvider).periodDayLogs(userId),
  );
});

/// Palette dot colours (`DOT`).
abstract final class CalendarDots {
  static const Color period = V4Auto(0xFFFF8AA4); // pink-2
  static const Color fertile = V4Auto(0xFF63BD8B); // green-2
  static const Color ovulation = V4Auto(0xFFFFC94D); // yellow-2
  static const Color appointment = V4Auto(0xFFAB84EE); // lav-2
  static const Color mood = V4Auto(0xFF63ACDF); // blue-2
}

typedef CalendarDayEvent = ({String type, String label, Color color});

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key, required this.onBack, this.now});
  final VoidCallback onBack;
  final DateTime Function()? now;

  @override
  ConsumerState<CalendarScreen> createState() => CalendarScreenState();
}

class CalendarScreenState extends ConsumerState<CalendarScreen> {
  late DateTime _month = _today();
  DateTime? _selected;

  DateTime _today() => (widget.now ?? DomainClock.now)();

  void selectDate(DateTime d) => setState(() => _selected = d);

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userStoreProvider);
    final lifeStage = user.lifeStage;
    final cycleLength = user.cycleLength;
    final periodLength = user.periodLength;
    final appointments = ref.watch(appointmentsQuery).data ?? const <Appointment>[];
    ref.watch(dailyLogsProvider);
    final logs = ref.watch(dailyLogsProvider).logs;
    final periodDays = ref.watch(periodDayLogsQuery).data ?? const <Map<String, dynamic>>[];
    final today = _today();
    final cycleData = user.getCycleData(today: today);
    final preg = user.getPregnancyData();
    final lastPeriodDate = cycleData?.lastPeriodDate ?? today;
    final t = context.a;
    final open = ref.read(appointmentSheetOpenerProvider);

    List<CalendarDayEvent> eventsOf(DateTime day) {
      final events = <CalendarDayEvent>[];
      final key = localDateKey(day);
      for (final a in appointments.where((a) => a.eventDate == key)) {
        events.add((type: 'appointment', label: a.title, color: CalendarDots.appointment));
      }
      final log = logs.where((l) => l['log_date'] == key).firstOrNull;
      final mood = log?.number('mood');
      if (mood != null && mood != 0) {
        events.add((type: 'mood', label: tr('calendarscreen_ehval_qeyd_aa4f19', 'Əhval qeyd'), color: CalendarDots.mood));
      }
      if (lifeStage == 'flow' && cycleData != null) {
        final info = getPhaseInfoForDate(day, lastPeriodDate, cycleLength, periodLength);
        final period = periodDays.where((p) => p['log_date'] == key).firstOrNull;
        if (period != null && hasPeriodFlow(period['flow_intensity'])) {
          events.add((type: 'period', label: tr('flow_had_flow', 'Axın oldu'), color: CalendarDots.period));
        } else if (period == null && info.isPeriodDay) {
          events.add((type: 'period', label: tr('flow_predicted_period', 'Proqnozlaşdırılan period'), color: CalendarDots.period));
        }
        if (info.isOvulationDay) {
          events.add((type: 'ovulation', label: 'Ovulyasiya', color: CalendarDots.ovulation));
        } else if (info.isFertileDay && !info.isPeriodDay) {
          events.add((type: 'fertile', label: tr('calendarscreen_fertil_gun_653ae1', 'Fertil gün'), color: CalendarDots.fertile));
        }
      }
      final due = preg?.dueDate;
      if (lifeStage == 'bump' && due != null && _sameDay(day, due)) {
        events.add((type: 'appointment', label: tr('calendarscreen_dogus_tarixi_e2caea', 'Doğuş tarixi'), color: CalendarDots.appointment));
      }
      return events;
    }

    ({Color? bg, Color? ink}) styleOf(DateTime day) {
      if (lifeStage != 'flow' || cycleData == null) return (bg: null, ink: null);
      final info = getPhaseInfoForDate(day, lastPeriodDate, cycleLength, periodLength);
      final period = periodDays.where((p) => p['log_date'] == localDateKey(day)).firstOrNull;
      if (period != null && hasPeriodFlow(period['flow_intensity'])) return (bg: t.pink2, ink: t.pinkInk);
      if (period == null && info.isPeriodDay) return (bg: t.pink1, ink: t.pinkInk);
      if (info.isOvulationDay) return (bg: t.yellow1, ink: t.yellowInk);
      if (info.isFertileDay) return (bg: t.green1, ink: t.greenInk);
      return (bg: null, ink: null);
    }

    final first = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final padding = first.weekday - 1; // Monday first
    final currentCycleDay = lifeStage == 'flow' && cycleData != null ? getCycleDayForDate(today, lastPeriodDate, cycleLength) : null;
    final selected = _selected;
    final selectedEvents = selected == null ? const <CalendarDayEvent>[] : eventsOf(selected);
    final selectedAppointments = selected == null ? const <Appointment>[] : appointments.where((a) => a.eventDate == localDateKey(selected)).toList();

    // v4 round button: 46px white circle with the card shadow.
    Widget iconBtn(AIconData icon, VoidCallback onTap, String label, {double scale = 0.95, Key? key}) => V4RoundButton(
      key: key,
      semanticLabel: label,
      onTap: onTap,
      color: t.surface,
      shadow: V4.cardShadow,
      child: AIcon(icon, size: 20, color: t.ink, mirrorInRtl: icon == AIcons.arrowLeft || icon == AIcons.chevronLeft || icon == AIcons.chevronRight),
    );

    final stats = [
      (icon: AIcons.droplets, value: periodLength, label: tr('calendarscreen_gun_period_957849', 'gün period'), bg: t.pink1, ink: t.pinkInk),
      (icon: AIcons.calendar, value: cycleLength, label: tr('calendarscreen_gun_tsikl_bb0ab6', 'gün tsikl'), bg: t.lav1, ink: t.lavInk),
      (
        icon: AIcons.sparkles,
        value: cycleLength - 14,
        label: tr('calendarscreen_ovulyasiya_gunu_e20a0b', 'ovulyasiya günü'),
        bg: t.yellow1,
        ink: t.yellowInk,
      ),
    ];
    final legend = [
      (color: CalendarDots.period, label: tr('untranslated_menstruasiya_6pect0', 'Menstruasiya')),
      (color: CalendarDots.fertile, label: tr('calendarscreen_fertil_gunler_65de2c', 'Fertil günlər')),
      (color: CalendarDots.ovulation, label: tr('untranslated_ovulyasiya_h9aw8t', 'Ovulyasiya')),
      (color: CalendarDots.appointment, label: tr('untranslated_randevu_xc37do', 'Randevu')),
    ];
    final weekdays = [
      'B.e.',
      tr('calendarscreen_c_a_5c29b2', 'Ç.a.'),
      tr('calendarscreen_c_399abb', 'Ç.'),
      'C.a.',
      'C.',
      tr('calendarscreen_s_f3ddc2', 'Ş.'),
      'B.',
    ];

    Widget card(Widget child) => ACard(child: child);

    final header = V4TopBar(
      backKey: const ValueKey('calendar-back'),
      title: tr('calendarscreen_teqvim_584bdd', 'Təqvim'),
      eyebrowChild: currentCycleDay == null
          ? null
          : Text(
              cssUppercase('${tr('calendarscreen_tsikl_gunu_51cdf3', 'Tsikl günü:')} $currentCycleDay / $cycleLength', user.language),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
      onBack: widget.onBack,
      backLabel: tr('common_geri', 'Geri'),
      actions: [
        if (selected != null)
          iconBtn(
            AIcons.plus,
            () => open(context, defaultDate: selected),
            tr('calendarscreen_elave_et_6e1b9b', 'Əlavə et'),
            key: const ValueKey('calendar-add'),
          ),
      ],
    );

    final grid = LayoutBuilder(
      builder: (context, c) {
        final cell = (c.maxWidth - 6 * 4) / 7;
        final cells = <Widget>[
          for (var i = 0; i < padding; i++) SizedBox(width: cell, height: cell),
          for (var d = 1; d <= daysInMonth; d++)
            Builder(
              builder: (context) {
                final day = DateTime(_month.year, _month.month, d);
                final events = eventsOf(day);
                final st = styleOf(day);
                final isToday = _sameDay(day, today);
                final isSel = selected != null && _sameDay(day, selected);
                final bg = isSel ? t.coral : (st.bg ?? (isToday ? t.coralSoft : const Color(0x00000000)));
                final fg = isSel ? t.onCoral : (st.ink ?? (isToday ? t.coralText : t.ink));
                return GestureDetector(
                  key: ValueKey('calendar-day-$d'),
                  onTap: () => selectDate(day),
                  child: PressScale(
                    child: Container(
                      width: cell,
                      height: cell,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(cell / 2),
                        border: isSel ? null : Border.all(color: isToday ? t.coral : const Color(0x00000000), width: 1.5),
                        boxShadow: isSel ? <BoxShadow>[v4Shadow(4, 12, const V4Auto(0x40D93A40))] : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$d',
                            style: AV4.text(14, weight: isToday || isSel ? FontWeight.w600 : FontWeight.w500, color: fg, height: 1.3),
                          ),
                          if (events.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0; i < events.length && i < 3; i++) ...[
                                    if (i > 0) const SizedBox(width: 2),
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(color: isSel ? const Color(0xFFFFFFFF) : events[i].color, shape: BoxShape.circle),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ];
        return Wrap(spacing: 4, runSpacing: 4, children: cells);
      },
    );

    final slivers = <Widget>[
      SliverToBoxAdapter(child: header),
      if (lifeStage == 'flow')
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                for (var i = 0; i < stats.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      // v4 stat tile: radius 22, tint background, icon + 24px number + 12px label in the tint ink.
                      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                      decoration: BoxDecoration(color: stats[i].bg, borderRadius: BorderRadius.circular(22)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AIcon(stats[i].icon, size: 19, color: stats[i].ink),
                          const SizedBox(height: 10),
                          Text(
                            '${stats[i].value}',
                            style: AV4.text(24, weight: FontWeight.w700, color: stats[i].ink, ls: -0.02, height: 1.1),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            stats[i].label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AV4.text(12, weight: FontWeight.w600, color: stats[i].ink, height: 1.25),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: FramerEnter(
          y: 20,
          child: card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      iconBtn(
                        AIcons.chevronLeft,
                        () => setState(() => _month = DateTime(_month.year, _month.month - 1, 1)),
                        tr('calendarscreen_evvelki_ay', 'Əvvəlki ay'),
                        key: const ValueKey('calendar-prev'),
                      ),
                      Text(
                        _capitalize(formatDatePattern(_month, 'MMMM yyyy')),
                        key: const ValueKey('calendar-month'),
                        style: AV4.text(17, weight: FontWeight.w600, color: t.ink, ls: -0.01, height: 1.3),
                      ),
                      iconBtn(
                        AIcons.chevronRight,
                        () => setState(() => _month = DateTime(_month.year, _month.month + 1, 1)),
                        tr('calendarscreen_novbeti_ay', 'Növbəti ay'),
                        key: const ValueKey('calendar-next'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      for (var i = 0; i < 7; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              weekdays[i],
                              textAlign: TextAlign.center,
                              style: AV4.text(12, weight: FontWeight.w600, color: t.inkSoft, height: 1.3),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                grid,
              ],
            ),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 14),
          child: FramerEnter(
            y: 20,
            delay: const Duration(milliseconds: 100),
            child: card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(tr('calendarscreen_isareler_c13095', 'İşarələr'), style: AV4.text(17, weight: FontWeight.w600, color: t.ink, ls: -0.01)),
                  ),
                  LayoutBuilder(
                    builder: (context, c) {
                      final w = (c.maxWidth - 8) / 2;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final l in legend)
                            Container(
                              width: w,
                              height: 40,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(color: AV4.fieldFill(context, inCard: true), borderRadius: BorderRadius.circular(20), border: Border.all(color: t.line)),
                              child: Row(
                                children: [
                                  Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(color: l.color, shape: BoxShape.circle),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      l.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AV4.text(12.5, weight: FontWeight.w600, color: AV4.soft2(context), height: 1.3),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      if (selected != null)
        SliverToBoxAdapter(
          child: Padding(
            key: const ValueKey('calendar-selected'),
            padding: const EdgeInsets.only(top: 14),
            child: FramerEnter(
              key: ValueKey(localDateKey(selected)),
              y: 20,
              child: card(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  dateFnsFormat(selected, 'd MMMM, EEEE'),
                                  style: AV4.text(17, weight: FontWeight.w600, color: t.ink, ls: -0.01, height: 1.35),
                                ),
                                if (lifeStage == 'flow' && cycleData != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      '${tr('calendarscreen_tsikl_gunu_51cdf3', 'Tsikl günü:')} ${getCycleDayForDate(selected, lastPeriodDate, cycleLength)}',
                                      style: AV4.text(12.5, weight: FontWeight.w500, color: AV4.soft2(context), height: 1.4),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          AButton(
                            key: const ValueKey('calendar-add-soft'),
                            variant: AButtonVariant.pillSoft,
                            onPressed: () => open(context, defaultDate: selected),
                            leading: const AIcon(AIcons.plus, size: 14),
                            child: Text(tr('calendarscreen_elave_et_6e1b9b', 'Əlavə et')),
                          ),
                        ],
                      ),
                    ),
                    if (selectedEvents.isEmpty && selectedAppointments.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: V4IconTile(icon: AIcons.calendar, size: 56, radius: 18, iconSize: 26, tint: t.coralSoft, ink: t.coralText),
                            ),
                            Text(
                              tr('calendarscreen_bu_gun_ucun_hadise_yoxdur_a394c8', 'Bu gün üçün hadisə yoxdur'),
                              style: AV4.text(13.5, color: AV4.soft2(context), height: 1.45),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      for (final e in selectedEvents)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            decoration: BoxDecoration(color: AV4.fieldFill(context, inCard: true), borderRadius: BorderRadius.circular(22), border: Border.all(color: t.line)),
                            child: Row(
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(color: e.color, shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    e.label,
                                    style: AV4.text(14, weight: FontWeight.w600, color: t.ink, height: 1.35),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      for (final a in selectedAppointments)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: GestureDetector(
                            key: ValueKey('calendar-appt-${a.id}'),
                            onTap: () => open(context, appointment: a),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              decoration: BoxDecoration(color: AV4.fieldFill(context, inCard: true), borderRadius: BorderRadius.circular(22), border: Border.all(color: t.line)),
                              child: Row(
                                children: [
                                  Container(
                                    width: 12,
                                    height: 12,
                                    decoration: const BoxDecoration(color: CalendarDots.appointment, shape: BoxShape.circle),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      a.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AV4.text(14, weight: FontWeight.w600, color: t.ink, height: 1.35),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  DefaultTextStyle.merge(
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.inkSoft),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (a.reminderEnabled) ...[AIcon(AIcons.bell, size: 12, color: t.inkSoft), const SizedBox(width: 6)],
                                        if (a.eventTime != null) ...[
                                          Text(a.eventTime!.length > 5 ? a.eventTime!.substring(0, 5) : a.eventTime!),
                                          const SizedBox(width: 6),
                                        ],
                                        AIcon(AIcons.chevronRight, size: 14, color: t.inkSoft, mirrorInRtl: true),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: 96)),
    ];

    return AScope(
      child: ColoredBox(
        color: AV4.dark(context) ? t.bg : const Color(0x00000000),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: CustomScrollView(key: const ValueKey('calendar-scroll'), slivers: slivers),
        ),
      ),
    );
  }
}

/// `className="capitalize"` (first letter of each word).
String _capitalize(String s) => s.split(' ').map((w) => w.isEmpty ? w : (w[0] == 'i' ? 'İ' : w[0].toUpperCase()) + w.substring(1)).join(' ');
