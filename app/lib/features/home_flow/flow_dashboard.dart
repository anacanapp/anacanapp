// Ported from: src/components/flow/FlowDashboard.tsx
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import '../../domain/cycle/cycle_predictions.dart' as cp;
import '../../domain/cycle/cycle_utils.dart';
import '../../domain/cycle/period_flow.dart';
import '../../domain/dates/local_date.dart' show storedCalendarDate;
import '../../domain/js_compat.dart' show differenceInCalendarDays, jsRoundInt, parseIsoDateFns, startOfDay;
import '../../state/user_store.dart';
import '../../shell/nav/ids.dart' show ScreenId;
import '../home/home_inputs.dart' show homeNavigationProvider;
import '../stories/stories.dart' show azOrdinal;
import '../ttc/ttc_section.dart';
import 'daily_story_cards.dart';
import 'data/flow_hooks.dart';
import 'data/phase_info.dart';
import 'flow_cycle_screen.dart';
import 'flow_platform.dart';
import 'period_delay_banner.dart';
import 'widgets/flow_common.dart';
import 'widgets/flow_ui.dart';
import 'widgets/flow_v4.dart';

/// date-fns `differenceInDays(left, right)`: whole days, the last partial day not counted.
int differenceInDaysFns(DateTime left, DateTime right) {
  int cmp(DateTime a, DateTime b) => a.isBefore(b) ? -1 : (a.isAfter(b) ? 1 : 0);
  final sign = cmp(left, right);
  final diff = differenceInCalendarDays(left, right).abs();
  final moved = DateTime(left.year, left.month, left.day - sign * diff, left.hour, left.minute, left.second, left.millisecond);
  final notFull = cmp(moved, right) == -sign ? 1 : 0;
  final r = sign * (diff - notFull);
  return r == 0 ? 0 : r;
}

const _categories = ['all', 'nutrition', 'exercise', 'selfcare', 'mood'];

class FlowDashboard extends ConsumerStatefulWidget {
  const FlowDashboard({super.key});
  @override
  ConsumerState<FlowDashboard> createState() => _FlowDashboardState();
}

class _FlowDashboardState extends ConsumerState<FlowDashboard> {
  String _category = 'all';

  // ── period dialogs ──

  Future<void> _openPeriodDialog(List<Map<String, dynamic>> periodDays) async {
    final now = flowNow();
    final since = ymd(DateTime(now.year, now.month, now.day - 89));
    final initialKeys = [
      for (final l in periodDays)
        if ((l['log_date'] as String).compareTo(since) >= 0 && hasPeriodFlow(l['flow_intensity'])) l['log_date'] as String,
    ];
    var selected = initialKeys.isNotEmpty ? [for (final k in initialKeys) parseIsoDateFns(k)!] : [now];
    var marking = false;
    final toast = flowToast(context);
    await showFlowAlertDialog<void>(
      context,
      builder: (ctx) {
        final s = ctx.tokens.shadcn;
        return StatefulBuilder(
          builder: (ctx, setD) {
            Future<void> submit() async {
              setD(() => marking = true);
              try {
                final keys = {for (final d in selected) ymd(d)};
                final added = keys.where((d) => !initialKeys.contains(d)).toList();
                final removed = initialKeys.where((d) => !keys.contains(d)).toList();
                final m = ref.read(recordPeriodDaysMutation.notifier);
                if (removed.isNotEmpty) await m.mutateAsync(PeriodWrite(dates: removed, flow: 'clear'));
                if (added.isNotEmpty) await m.mutateAsync(PeriodWrite(dates: added, flow: 'unspecified', preserveExisting: true));
                toast?.success(
                  tr('flow_days_saved', 'Period günləri qeyd edildi'),
                  description: tr('flow_selected_day_count', '{count} gün seçilib').replaceFirst('{count}', '${selected.length}'),
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              } catch (_) {
                toast?.error(tr('flowdashboard_xeta_bas_verdi_yeniden_cehd_ed_816221', 'Xəta baş verdi, yenidən cəhd edin'));
              } finally {
                if (ctx.mounted) setD(() => marking = false);
              }
            }

            return ShadAlertDialogPanel(
              title: tr('flow_record_days', 'Period günlərini qeyd et'),
              description: tr('flow_select_observed_days', 'Axın olan günləri seçin. Hər gün ayrıca qeyd olunur; gələcək günlər proqnoz olaraq qalır.'),
              body: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Center(
                    child: ShadDayPicker(
                      multiple: true,
                      selected: selected,
                      onSelect: (d) => setD(() => selected = d),
                      isDisabled: (d) => d.isAfter(flowNow()),
                    ),
                  ),
                ),
                Text(
                  tr('flow_selected_day_count', '{count} gün seçilib').replaceFirst('{count}', '${selected.length}'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 20 / 14, color: s.mutedForeground),
                ),
              ],
              actions: [
                ShadButton(outline: true, label: tr('flowdashboard_legv_et_b5e49c', 'Ləğv et'), onPressed: marking ? null : () => Navigator.of(ctx).pop()),
                ShadButton(
                  label: marking ? tr('untranslated_qeyd_edilir_df7cba', 'Qeyd edilir...') : tr('flow_qeyd_et', 'Qeyd et'),
                  color: TwColors.red500,
                  foreground: TwColors.white,
                  onPressed: marking || (selected.isEmpty && initialKeys.isEmpty) ? null : () => unawaited(submit()),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _openPeriodEndDialog(DateTime lastPeriodDate) async {
    var end = flowNow();
    var marking = false;
    final toast = flowToast(context);
    await showFlowAlertDialog<void>(
      context,
      builder: (ctx) {
        final s = ctx.tokens.shadcn;
        return StatefulBuilder(
          builder: (ctx, setD) {
            Future<void> submit() async {
              setD(() => marking = true);
              try {
                final start = startOfDay(lastPeriodDate);
                final e = startOfDay(end);
                final len = differenceInCalendarDays(e, start) + 1;
                if (len < 1 || len > 90) throw StateError('INVALID_PERIOD_RANGE');
                await ref
                    .read(recordPeriodDaysMutation.notifier)
                    .mutateAsync(
                      PeriodWrite(
                        dates: [for (var i = 0; i < len; i++) DateTime(start.year, start.month, start.day + i)],
                        flow: 'unspecified',
                        complete: true,
                        preserveExisting: true,
                      ),
                    );
                toast?.success(tr('flowdashboard_period_bitisi_qeyd_edildi_7aef98', 'Period bitişi qeyd edildi! ✅'));
                if (ctx.mounted) Navigator.of(ctx).pop();
              } catch (_) {
                toast?.error(tr('flowdashboard_xeta_bas_verdi_yeniden_cehd_ed_816221', 'Xəta baş verdi, yenidən cəhd edin'));
              } finally {
                if (ctx.mounted) setD(() => marking = false);
              }
            }

            final bold = TextStyle(fontWeight: FontWeight.w700, color: s.mutedForeground);
            return ShadAlertDialogPanel(
              title: tr('flowdashboard_period_bitisi_d0fdcc', '✅ Period bitişi'),
              description: tr('flowdashboard_periodunuzun_bitdiyi_tarixi_se_aa37b7', 'Periodunuzun bitdiyi tarixi seçin:'),
              body: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Center(
                    child: ShadDayPicker(
                      selected: [end],
                      onSelect: (d) => d.isEmpty ? null : setD(() => end = d.first),
                      isDisabled: (d) => d.isAfter(flowNow()) || d.isBefore(startOfDay(lastPeriodDate)),
                    ),
                  ),
                ),
                Text.rich(
                  TextSpan(
                    text: '${tr('flowdashboard_secilen_tarix_104372', 'Seçilən tarix:')} ',
                    children: [
                      TextSpan(text: flowFormat(end, 'd MMMM yyyy'), style: bold),
                      TextSpan(text: ' ${trInline('FlowDashboard.tsx', '• Period:')} '),
                      TextSpan(text: '${differenceInCalendarDays(end, lastPeriodDate) + 1} ${tr('flowdashboard_gun_54e78d', 'gün')}', style: bold),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 20 / 14, color: s.mutedForeground),
                ),
              ],
              actions: [
                ShadButton(outline: true, label: tr('flowdashboard_legv_et_b5e49c', 'Ləğv et'), onPressed: marking ? null : () => Navigator.of(ctx).pop()),
                ShadButton(
                  label: marking ? tr('untranslated_qeyd_edilir_df7cba', 'Qeyd edilir...') : tr('flow_qeyd_et', 'Qeyd et'),
                  color: TwColors.green600,
                  foreground: TwColors.white,
                  onPressed: marking ? null : () => unawaited(submit()),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ── build ──

  void _openScreen(FlowCycleTab tab, {bool expandLogger = false}) => unawaited(openFlowCycleScreen(context, tab: tab, expandLogger: expandLogger));

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userStoreProvider);
    final cycleLength = ref.watch(effectiveCycleLengthProvider);
    final periodLength = user.periodLength;
    final language = user.language;
    final now = flowNow();
    final cycleData = user.getCycleData(today: now);
    final cycles = ref.watch(cycleHistoryQuery).data ?? const <Map<String, dynamic>>[];
    final adaptive = cp.computeAdaptiveCycleStats(toCycleHistory(cycles), cycleLength == 0 ? 28 : cycleLength, periodLength == 0 ? 5 : periodLength);
    final periodDays = ref.watch(periodDayLogsQuery(null)).data ?? const <Map<String, dynamic>>[];
    // Keeps the auto-disposed period mutation alive for the period dialogs (the inline calendar did this before).
    ref.watch(recordPeriodDaysMutation);
    final labels = ref.watch(flowUpcomingLabelsQuery).data;
    final profile = ref.watch(flowProfileRowProvider);
    final conceive = profile?['flow_goal'] == 'conceive';

    String dyn(String? db, String az, String key, String en) {
      if (language == 'en') return en;
      if (language == 'az') return (db != null && db.isNotEmpty) ? db : tr(key, az);
      return tr(key, az);
    }

    final labelNext = dyn(labels?['flow_label_next_period'], 'Növbəti Period', 'flowdashboard_novbeti_period_b29c4a', 'Upcoming Period');
    final labelFertile = dyn(labels?['flow_label_fertile_window'], 'Reproduktiv Dövr', 'flowdashboard_reproduktiv_dovr_80642c', 'Fertile Window');
    final labelOvulation = dyn(labels?['flow_label_ovulation_day'], 'Ovulyasiya Günü', 'flowdashboard_ovulyasiya_gunu_811e84', 'Ovulation Day');

    final lastPeriodDate = storedCalendarDate(cycleData?.lastPeriodDate) ?? now;
    final cl = cycleLength == 0 ? 28 : cycleLength;
    final pl = periodLength == 0 ? 5 : periodLength;
    final phaseInfo = getPhaseInfoForDate(now, lastPeriodDate, cycleLength, periodLength);
    final todayPeriod = periodDays.where((l) => l['log_date'] == ymd(now)).firstOrNull;
    final phase = todayPeriod != null && hasPeriodFlow(todayPeriod['flow_intensity']) ? 'menstrual' : phaseInfo.phase;
    final currentDay = phaseInfo.dayInCycle;
    final nextPeriod = getNextPeriodDate(lastPeriodDate, cycleLength);
    final fertile = getFertileWindow(lastPeriodDate, cycleLength);
    final logs = ref.watch(flowDailyLogsQuery((null, null))).data ?? const <Map<String, dynamic>>[];
    final refined = cp.refineOvulation([for (final l in logs) cp.OvulationSignalLog.fromJson(l)], lastPeriodDate, fertile.ovulationDate);
    final ovulation = refined.ovulationDate ?? fertile.ovulationDate;
    final fertileStart = refined.fertileWindowStart ?? fertile.start;
    final fertileEnd = refined.fertileWindowEnd ?? fertile.end;
    final tipsQ = ref.watch(phaseTipsQuery(phase));
    final tips = tipsQ.data ?? const <Map<String, dynamic>>[];
    final filtered = _category == 'all' ? tips : tips.where((t) => t['category'] == _category).toList();
    final daysUntil = differenceInDaysFns(nextPeriod, now);
    final info = kPhaseInfo[phase]!;
    final slots = ref.watch(flowHomeSlotsProvider);
    final style = _phaseStyle[phase]!;
    final today = DateTime(now.year, now.month, now.day);
    int daysTo(DateTime d) => differenceInCalendarDays(DateTime(d.year, d.month, d.day), today);

    // ── headline + mode switch ──
    final headline = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: trInline('flow_dashboard.dart', 'Tsiklin {day} günü').replaceFirst('{day}', _dayLabel(currentDay))),
                  const TextSpan(text: '\n'),
                  TextSpan(
                    text: info.labelAz,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              key: const ValueKey('flow-headline'),
              style: V4.t(24, ls: -0.02, height: 1.2),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Semantics(
            button: true,
            label: trInline('flow_dashboard.dart', 'Rejimi dəyiş, seçilib: Dövr izləmə'),
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => ref.read(homeNavigationProvider).navigate(ScreenId.editProfile.id),
              child: Container(
                height: 44,
                padding: const EdgeInsetsDirectional.only(start: 6, end: 12),
                decoration: BoxDecoration(color: const V4Auto(0xD9FFFFFF), borderRadius: BorderRadius.circular(22)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: V4.coralTint, shape: BoxShape.circle),
                      child: const V4Svg(FlowIcons.drop, size: 18, color: V4.primaryText, strokeWidth: 1.8),
                    ),
                    const SizedBox(width: 6),
                    Text(trInline('flow_dashboard.dart', 'Dövr'), style: V4.t(13, weight: FontWeight.w600, height: 1.2)),
                    const SizedBox(width: 6),
                    const V4Svg(FlowIcons.chevronDown, size: 16, strokeWidth: 1.8),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );

    // ── hero card ──
    final daysToFertile = daysTo(fertileStart);
    final inFertile = daysToFertile <= 0 && daysTo(fertileEnd) >= 0;
    String heroTitle;
    String heroSub;
    List<String> chips;
    final cycleChip = '$cl ${tr('flowdashboard_gun_tsikl_bb0ab6', 'gün tsikl')}';
    if (conceive && (daysToFertile > 0 || inFertile)) {
      heroTitle = inFertile
          ? trInline('flow_dashboard.dart', 'Məhsuldar pəncərədəsiniz')
          : trInline('flow_dashboard.dart', 'Məhsuldar pəncərə {n} gün sonra').replaceFirst('{n}', '$daysToFertile');
      final peakStart = ovulation.subtract(const Duration(days: 2));
      heroSub = trInline('flow_dashboard.dart', 'Ən yüksək şans {range} arasıdır.').replaceFirst('{range}', _range(peakStart, ovulation, long: true));
      chips = [
        '${trInline('flow_dashboard.dart', 'Məhsuldar')}: ${_range(fertileStart, fertileEnd)}',
        '${trInline('flow_dashboard.dart', 'Ovulyasiya')}: ${flowFormat(ovulation, 'd MMM')}',
        cycleChip,
      ];
    } else {
      heroTitle = daysUntil > 0
          ? trInline('flow_dashboard.dart', 'Növbəti period {n} gün sonra').replaceFirst('{n}', '$daysUntil')
          : trInline('flow_dashboard.dart', 'Period bu gün gözlənilir');
      heroSub = _phaseLine(phase);
      chips = [
        tr('flowdashboard_x_gun_qaldi', '{days} gün qaldı').replaceFirst('{days}', '${daysUntil > 0 ? daysUntil : 0}'),
        cycleChip,
        '$pl ${tr('flowdashboard_gun_period_957849', 'gün period')}',
      ];
    }
    final forecast =
        (adaptive.basedOnCycles >= 2
                ? tr('flowdashboard_adaptiv_proqnoz', 'Proqnoz son {n} tsiklə əsasən öyrənir · dəqiqlik ±{sd} gün')
                      .replaceFirst('{n}', '${adaptive.basedOnCycles}')
                      .replaceFirst('{sd}', '${jsRoundInt(adaptive.stdDev) < 1 ? 1 : jsRoundInt(adaptive.stdDev)}')
                : tr('flowdashboard_proqnoz_deqiqlesir', 'Proqnoz dəqiqləşir — period günlərini qeyd etməyə davam edin 📈'))
            .replaceAll('📈', '')
            .trim();

    Widget pillButton({
      required String label,
      required String icon,
      required Color bg,
      required Color fg,
      required VoidCallback onTap,
      bool expand = true,
      Key? key,
    }) => Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              V4Svg(icon, size: 16, color: fg, strokeWidth: 1.8),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: V4.t(14, weight: FontWeight.w600, color: fg, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final hero = Container(
      key: const ValueKey('flow-hero'),
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(gradient: V4.heroGradient, borderRadius: BorderRadius.circular(30), boxShadow: V4.heroShadow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(
                label: trInline(
                  'flow_dashboard.dart',
                  'Tsikl dairəsi: {len} günün {day} günü',
                ).replaceFirst('{len}', '$cl').replaceFirst('{day}', _dayLabel(currentDay)),
                excludeSemantics: true,
                child: FlowCycleRing(
                  cycleLength: cl,
                  periodLength: pl,
                  day: currentDay,
                  fertileStroke: conceive ? 14 : 10,
                  center: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$currentDay', style: V4.t(36, weight: FontWeight.w700, ls: -0.03, height: 1)),
                      const SizedBox(height: 2),
                      Text(tr('flowdashboard_gun_54e78d', 'gün'), style: V4.t(12, color: V4.soft2, height: 1.25)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(heroTitle, style: V4.t(16, weight: FontWeight.w600, height: 1.3)),
                    const SizedBox(height: 8),
                    Text(heroSub, style: V4.t(12, color: V4.soft3, height: 1.4)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [for (final c in chips) FlowTag(c, bg: const V4Auto(0xE6FFFFFF), fg: V4.body)],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: const V4Auto(0xBFFFFFFF), borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                const V4Svg(FlowIcons.trend, size: 15, color: V4.primaryText, strokeWidth: 1.8),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(forecast, style: V4.t(12, color: V4.soft3, height: 1.4)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: pillButton(
                  key: const ValueKey('flow-period-start'),
                  label: trInline('flow_dashboard.dart', 'Period başladı'),
                  icon: FlowIcons.drop,
                  bg: V4.primary,
                  fg: V4.onPrimary,
                  onTap: () => unawaited(_openPeriodDialog(periodDays)),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: trInline('flow_dashboard.dart', 'Təqvim'),
                excludeSemantics: true,
                child: GestureDetector(
                  key: const ValueKey('flow-open-calendar'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openScreen(FlowCycleTab.calendar),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(trInline('flow_dashboard.dart', 'Təqvim'), style: V4.t(14, weight: FontWeight.w600, height: 1.2)),
                        const SizedBox(width: 4),
                        const V4Svg(FlowIcons.chevronRight, size: 15, strokeWidth: 1.8),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (phase == 'menstrual' && cycleData != null) ...[
            const SizedBox(height: 8),
            pillButton(
              label: tr('flowdashboard_periodum_bitdi_c1b3ea', '✅ Periodum bitdi').replaceAll('✅', '').trim(),
              icon: FlowIcons.check,
              bg: V4.white,
              fg: V4.green2,
              onTap: () => unawaited(_openPeriodEndDialog(lastPeriodDate)),
            ),
          ],
        ],
      ),
    );

    // ── week strip ──
    final weekStart = DateTime(today.year, today.month, today.day - today.weekday % 7);
    final week = [for (var i = 0; i < 7; i++) DateTime(weekStart.year, weekStart.month, weekStart.day + i)];
    final logged = {
      for (final l in periodDays)
        if (hasPeriodFlow(l['flow_intensity'])) l['log_date'] as String,
    };
    final recorded = {for (final l in periodDays) l['log_date'] as String};
    final dayLabels = [
      tr('day_sun_short', 'B'),
      tr('day_mon_short', 'BE'),
      tr('day_tue_short', 'ÇA'),
      tr('day_wed_short', 'Ç'),
      tr('day_thu_short', 'CA'),
      tr('day_fri_short', 'C'),
      tr('day_sat_short', 'Ş'),
    ];
    Widget weekDay(int i) {
      final d = week[i];
      final key = ymd(d);
      final p = getPhaseInfoForDate(d, lastPeriodDate, cycleLength, periodLength);
      final isPeriod = logged.contains(key) || (!recorded.contains(key) && p.isPeriodDay);
      final isFertile = !isPeriod && p.isFertileDay;
      final isToday = d == today;
      final bg = isPeriod ? V4.pinkTint : (isFertile ? FlowColors.lavTint : V4.white);
      final fg = isPeriod ? V4.deep : (isFertile ? V4.lavDeep : (isToday ? V4.ink : V4.body));
      return Column(
        children: [
          Text(
            dayLabels[i],
            style: V4.t(11, weight: FontWeight.w600, color: V4.soft, height: 1.3),
          ),
          const SizedBox(height: 4),
          Container(
            key: ValueKey('flow-week-$key'),
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(14),
              border: isToday ? Border.all(color: V4.primary, width: 2) : null,
            ),
            child: Text(
              '${d.day}',
              style: V4.t(14, weight: FontWeight.w600, color: fg, height: 1.2),
            ),
          ),
        ],
      );
    }

    Widget legendDot(Color? fill, String label, {Color? ring}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: ring != null ? Border.all(color: ring, width: 1.5) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: V4.t(11, color: V4.soft2, height: 1.3)),
      ],
    );

    final weekStrip = Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(_range(week.first, week.last), style: V4.t(13, weight: FontWeight.w600, height: 1.25)),
                ),
                FlowLink(trInline('flow_dashboard.dart', 'Bütün təqvim'), onTap: () => _openScreen(FlowCycleTab.calendar)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < 7; i++) ...[if (i > 0) const SizedBox(width: 4), Expanded(child: weekDay(i))],
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
            child: Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                legendDot(FlowColors.coral, trInline('flow_dashboard.dart', 'Period')),
                legendDot(FlowColors.lav, trInline('flow_dashboard.dart', 'Məhsuldar')),
                legendDot(null, trInline('flow_dashboard.dart', 'Bu gün'), ring: V4.primary),
              ],
            ),
          ),
        ],
      ),
    );

    // ── today trackers ──
    final todayLog = ref.watch(flowDailyLogQuery(ymd(now))).data;
    final waterState = ref.watch(flowWaterProvider);
    final water = waterState.glasses;
    final waterTarget = waterState.target;
    final moodValue = (todayLog?['mood'] as num?)?.toInt();
    final moodLabels = [
      tr('flowdailylogger_cox_pis_e041c5', 'Çox pis'),
      tr('common_pis', 'Pis'),
      'Normal',
      tr('flowdailylogger_yaxsi_9d8595', 'Yaxşı'),
      tr('flowdailylogger_ela_720a0e', 'Əla'),
    ];
    final symptomCount = (todayLog?['symptoms'] as List?)?.length ?? 0;
    final reminders = ref.watch(flowRemindersQuery).data ?? const <Map<String, dynamic>>[];
    final pill = reminders.where((r) => r['reminder_type'] == 'pill').firstOrNull;
    final pillOn = pill?['is_enabled'] == true;
    final pillTime = pill?['time_of_day'] as String?;

    Widget tracker({
      required Key key,
      required String icon,
      required Color tint,
      required Color ink,
      required String value,
      required String label,
      required String aria,
      required Color btnBg,
      required Color btnFg,
      required VoidCallback onTap,
    }) => Container(
      key: key,
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(22), boxShadow: V4.cardShadow),
      child: Column(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
            child: V4Svg(icon, size: 18, color: ink, strokeWidth: 1.8),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: V4.t(14, weight: FontWeight.w600, height: 1.25),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: V4.t(11, color: V4.soft, height: 1.25),
          ),
          const SizedBox(height: 6),
          Semantics(
            button: true,
            label: aria,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Container(
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: btnBg, borderRadius: BorderRadius.circular(22)),
                child: V4Svg(FlowIcons.plus, size: 16, color: btnFg, strokeWidth: 1.8),
              ),
            ),
          ),
        ],
      ),
    );

    final trackers = Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: tracker(
              key: const ValueKey('flow-track-water'),
              icon: FlowIcons.drop,
              tint: V4.blueTint,
              ink: V4.blueInk,
              value: '$water / $waterTarget',
              label: tr('common_su_water', 'Su'),
              aria: tr('waterwidget_add_glass', '1 stəkan əlavə et'),
              btnBg: V4.blueTint,
              btnFg: V4.blueInk,
              onTap: waterState.add,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: tracker(
              key: const ValueKey('flow-track-mood'),
              icon: FlowIcons.smile,
              tint: FlowColors.amberTint,
              ink: V4.amberInk,
              value: moodValue != null && moodValue >= 1 && moodValue <= 5 ? moodLabels[moodValue - 1] : '—',
              label: tr('flowdailylogger_ehval_0457f9', 'Əhval'),
              aria: trInline('flow_dashboard.dart', 'Əhvalı qeyd et'),
              btnBg: FlowColors.amberTint,
              btnFg: V4.amberDeep,
              onTap: () => _openScreen(FlowCycleTab.calendar, expandLogger: true),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: tracker(
              key: const ValueKey('flow-track-symptom'),
              icon: FlowIcons.pulse,
              tint: FlowColors.lavTint,
              ink: V4.lavInk,
              value: symptomCount > 0 ? trInline('flow_dashboard.dart', '{n} qeyd').replaceFirst('{n}', '$symptomCount') : '—',
              label: trInline('flow_dashboard.dart', 'Simptom'),
              aria: trInline('flow_dashboard.dart', 'Simptom əlavə et'),
              btnBg: FlowColors.lavTint,
              btnFg: V4.lavDeep,
              onTap: () => _openScreen(FlowCycleTab.calendar, expandLogger: true),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: tracker(
              key: const ValueKey('flow-track-pill'),
              icon: FlowIcons.pill,
              tint: V4.pinkTint,
              ink: V4.primaryText,
              value: pillOn && pillTime != null && pillTime.length >= 5 ? pillTime.substring(0, 5) : '—',
              label: trInline('flow_dashboard.dart', 'Həb'),
              aria: tr('pillremindercard_heb_xatirlatmasi_e3e934', 'Həb Xatırlatması'),
              btnBg: V4.pinkTint,
              btnFg: V4.deep,
              onTap: () => _openScreen(FlowCycleTab.reminders),
            ),
          ),
        ],
      ),
    );

    // ── phase tips ──
    final tipTabs = Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(
          children: [
            for (final (i, cat) in _categories.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              V4Chip(
                label: cat == 'all' ? tr('flowdashboard_hamisi_c73c4d', 'Hamısı') : kCategoryInfo[cat]!.labelAz,
                selected: _category == cat,
                onTap: () => setState(() => _category = cat),
              ),
            ],
          ],
        ),
      ),
    );
    Widget tipRow(Map<String, dynamic> tip, bool last) {
      final st = _categoryStyle[tip['category']] ?? _categoryStyle['general']!;
      return Container(
        key: ValueKey('tip-${tip['id']}'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          border: last ? null : const Border(bottom: BorderSide(color: FlowColors.divider)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            V4IconTile(size: 40, radius: 14, tint: st.$2, ink: st.$3, svg: st.$1, iconSize: 19),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${tip['title'] ?? ''}', style: V4.t(14, weight: FontWeight.w600, height: 1.3)),
                  const SizedBox(height: 3),
                  Text('${tip['content'] ?? ''}', style: V4.t(13, color: V4.soft3, height: 1.45)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final shownTips = filtered.take(5).toList();
    final tipsCard = Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
      child: tipsQ.isLoading
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: SizedBox(width: 24, height: 24, child: _Spinner(color: V4.primary)),
              ),
            )
          : shownTips.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
              child: Text(
                tr('flowdashboard_bu_kateqoriyada_meslehet_yoxdur_2e13ec', 'Bu kateqoriyada məsləhət yoxdur'),
                textAlign: TextAlign.center,
                style: V4.t(13, color: V4.soft2, height: 1.45),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final (i, tip) in shownTips.indexed) tipRow(tip, i == shownTips.length - 1)],
            ),
    );

    // ── upcoming ──
    String? inDays(int n) =>
        n > 0 ? trInline('flow_dashboard.dart', '{n} gün sonra').replaceFirst('{n}', '$n') : (n == 0 ? tr('flowdashboard_bu_gun_786fd4', 'Bu gün') : null);
    Widget upcomingRow({
      required String icon,
      required Color tint,
      required Color ink,
      required String title,
      required String sub,
      String? chip,
      Color? chipBg,
      Color? chipFg,
      bool last = false,
    }) => Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: FlowColors.divider)),
      ),
      child: Row(
        children: [
          V4IconTile(size: 40, radius: 14, tint: tint, ink: ink, svg: icon, iconSize: 19),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: V4.t(14, weight: FontWeight.w600, height: 1.3)),
                const SizedBox(height: 2),
                Text(sub, style: V4.t(12, color: V4.soft2, height: 1.3)),
              ],
            ),
          ),
          if (chip != null) ...[const SizedBox(width: 8), FlowTag(chip, bg: chipBg!, fg: chipFg!)],
        ],
      ),
    );
    final fertileChip = refined.confirmed
        ? (refined.source == 'mucus' ? tr('flowdashboard_maye_tesdiqli', '💧 Maye təsdiqli') : tr('flowdashboard_test_tesdiqli', '✓ Test təsdiqli'))
        : (inFertile ? tr('flowdashboard_bu_gun_786fd4', 'Bu gün') : inDays(daysToFertile));
    final ovuChip = refined.confirmed
        ? (refined.source == 'opk_peak'
              ? tr('flowdashboard_pik_lh', '🌟 Pik LH')
              : refined.source == 'opk_positive'
              ? tr('flowdashboard_lh_yukselisi', '➕ LH yüksəlişi')
              : tr('flowdashboard_maye_siqnali', '💧 Maye siqnalı'))
        : inDays(daysTo(ovulation));
    final upcoming = Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
      child: Column(
        children: [
          upcomingRow(
            icon: FlowIcons.drop,
            tint: V4.pinkTint,
            ink: V4.primaryText,
            title: labelNext,
            sub: flowFormat(nextPeriod, 'd MMMM'),
            chip: daysUntil > 0
                ? tr('flowdashboard_x_gun_qaldi', '{days} gün qaldı').replaceFirst('{days}', '$daysUntil')
                : tr('flowdashboard_bu_gun_786fd4', 'Bu gün'),
            chipBg: V4.coralTint,
            chipFg: V4.deep,
          ),
          upcomingRow(
            icon: FlowIcons.heart,
            tint: FlowColors.lavTint,
            ink: V4.lavInk,
            title: labelFertile,
            sub: _range(fertileStart, fertileEnd, long: true),
            chip: fertileChip,
            chipBg: FlowColors.lavTint,
            chipFg: V4.lavDeep,
          ),
          upcomingRow(
            icon: FlowIcons.sparkle,
            tint: FlowColors.amberTint,
            ink: V4.amberInk,
            title: labelOvulation,
            sub: flowFormat(ovulation, 'd MMMM'),
            chip: ovuChip,
            chipBg: FlowColors.amberTint,
            chipFg: V4.amberDeep,
            last: true,
          ),
        ],
      ),
    );

    // ── daily insights (kept from the previous home; not in the artboard) ──
    final hours = tr('common_hours', 'saat');
    Widget insight(String icon, Color tint, Color ink, String label, String value) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(22), boxShadow: V4.cardShadow),
      child: Row(
        children: [
          V4IconTile(size: 36, radius: 12, tint: tint, ink: ink, svg: icon, iconSize: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, maxLines: 2, style: V4.t(11, color: V4.soft2, height: 1.3)),
                const SizedBox(height: 1),
                Text(value, style: V4.t(15, weight: FontWeight.w700, height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    );
    final insights = [
      insight(
        FlowIcons.bolt,
        FlowColors.amberTint,
        V4.amberInk,
        tr('flowdashboard_enerji_seviyyesi_961691', 'Enerji Səviyyəsi'),
        phase == 'follicular' || phase == 'ovulation' ? tr('flowdashboard_yuksek_492584', 'Yüksək') : tr('common_normal', 'Normal'),
      ),
      insight(
        FlowIcons.clock,
        V4.blueTint,
        V4.blueInk,
        tr('flowdashboard_tovsiye_edilen_yuxu_e219dd', 'Tövsiyə Edilən Yuxu'),
        phase == 'luteal' ? '8-9 $hours' : '7-8 $hours',
      ),
      insight(
        FlowIcons.food,
        V4.pinkTint,
        V4.primaryText,
        tr('untranslated_fokus_qida_lyi3h2', 'Fokus Qida'),
        phase == 'menstrual'
            ? tr('flowdashboard_demir_30bf6c', 'Dəmir')
            : phase == 'luteal'
            ? tr('flowdashboard_maqnezium_f7238a', 'Maqnezium')
            : tr('flowdashboard_protein_a47bc2', 'Protein'),
      ),
      insight(
        FlowIcons.pulse,
        FlowColors.greenTint,
        V4.greenInk,
        tr('flowdashboard_mesq_intensivliyi_f59d1b', 'Məşq İntensivliyi'),
        phase == 'menstrual'
            ? tr('flowdashboard_yungul_2a8010', 'Yüngül')
            : phase == 'ovulation'
            ? tr('flowdashboard_intensiv_f123bc', 'İntensiv')
            : tr('common_orta', 'Orta'),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        headline,
        const PeriodDelayBanner(),
        FlowGoalSection(lastPeriodDate: lastPeriodDate, cycleLength: cl, periodLength: pl, ovulation: ovulation, ovulationConfirmed: refined.confirmed),
        hero,
        weekStrip,

        FlowSectionTitle(
          trInline('flow_dashboard.dart', 'Bu günü qeyd et'),
          action: trInline('flow_dashboard.dart', 'Statistika'),
          onAction: () => _openScreen(FlowCycleTab.stats),
        ),
        trackers,

        FlowSectionTitle(
          trInline('flow_dashboard.dart', 'Faza məsləhətləri'),
          trailing: FlowTag(info.labelAz, bg: style.$1, fg: style.$2, height: 28, fontSize: 12, padding: 12),
        ),
        tipTabs,
        tipsCard,

        FlowSectionTitle(tr('flowdashboard_qarsidan_gelenler_dc6614', 'Qarşıdan Gələnlər')),
        upcoming,
        if (slots.upcomingAppointments != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Builder(builder: slots.upcomingAppointments!),
          ),
        if (slots.partnerHomeCard != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Builder(builder: (ctx) => slots.partnerHomeCard!(ctx, daysUntil)),
          ),

        const DailyStoryCards(),

        // Daily insights (not in the artboard): v4 tiles below the designed sections.
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: insights[0]),
                  const SizedBox(width: 8),
                  Expanded(child: insights[1]),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: insights[2]),
                  const SizedBox(width: 8),
                  Expanded(child: insights[3]),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// `d MMM – d MMM` (`29 Noy – 5 Dek`); with [long] `5 – 11 Dekabr` when both days share the month.
String _range(DateTime a, DateTime b, {bool long = false}) {
  if (long) {
    if (a.month == b.month && a.year == b.year) return '${a.day} – ${flowFormat(b, 'd MMMM')}';
    return '${flowFormat(a, 'd MMMM')} – ${flowFormat(b, 'd MMMM')}';
  }
  return '${flowFormat(a, 'd MMM')} – ${flowFormat(b, 'd MMM')}';
}

/// One-line phase summary of the hero card.
String _phaseLine(String phase) => switch (phase) {
  'menstrual' => trInline('flow_dashboard.dart', 'Menstrual faza: bədəninizə qulaq asın və dincəlin.'),
  'ovulation' => trInline('flow_dashboard.dart', 'Ovulyasiya fazası: məhsuldar günlərin zirvəsi.'),
  'luteal' => trInline('flow_dashboard.dart', 'Luteal faza: özünüzə qayğı göstərin, PMS əlamətləri ola bilər.'),
  _ => trInline('flow_dashboard.dart', 'Follikulyar faza: enerji və əhval yüksəlir.'),
};

/// Phase pill colours (background, text).
const Map<String, (Color, Color)> _phaseStyle = {
  'menstrual': (V4.pinkTint, V4.primaryText),
  'follicular': (FlowColors.greenTint, V4.greenInk),
  'ovulation': (FlowColors.lavTint, V4.lavInk),
  'luteal': (FlowColors.amberTint, V4.amberInk),
};

/// Tip category icon (svg, tint, ink).
const Map<String, (String, Color, Color)> _categoryStyle = {
  'nutrition': (FlowIcons.food, V4.pinkTint, V4.primaryText),
  'exercise': (FlowIcons.pulse, FlowColors.greenTint, V4.greenInk),
  'selfcare': (FlowIcons.people, FlowColors.lavTint, V4.lavInk),
  'mood': (FlowIcons.sparkle, V4.blueTint, V4.blueInk),
  'intimacy': (FlowIcons.heart, V4.pinkTint, V4.primaryText),
  'general': (FlowIcons.bolt, FlowColors.amberTint, V4.amberInk),
};

/// `w-6 h-6 rounded-full animate-spin` with `border: 2px solid var(--a-peach-2); border-top-color: transparent`.
class _Spinner extends StatefulWidget {
  const _Spinner({required this.color});
  final Color color;
  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner> with SingleTickerProviderStateMixin {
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
  Widget build(BuildContext context) => RotationTransition(
    turns: _c,
    child: CustomPaint(painter: _SpinnerPainter(widget.color), size: const Size(24, 24)),
  );
}

class _SpinnerPainter extends CustomPainter {
  _SpinnerPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color;
    // three of four border sides visible (top transparent): a 270° arc starting at 3 o'clock' minus the top quarter.
    canvas.drawArc((Offset.zero & size).deflate(1), -0.25 * 3.14159265, 1.5 * 3.14159265, false, p);
  }

  @override
  bool shouldRepaint(_SpinnerPainter old) => old.color != color;
}

/// "14-cü" in Azerbaijani; other languages get the bare number (their templates carry their own wording).
String _dayLabel(int day) => currentLanguage() == 'az' ? '$day${azOrdinal(day)}' : '$day';
