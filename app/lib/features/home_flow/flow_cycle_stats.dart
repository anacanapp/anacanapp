// Ported from: src/components/flow/FlowCycleStats.tsx
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import '../../domain/cycle/cycle_predictions.dart' show isAnomalousCycleLength;
import '../../domain/dates/local_date.dart' show storedCalendarDate;
import 'copy/flow_copy.dart';
import 'data/flow_hooks.dart';
import 'widgets/flow_common.dart';
import 'widgets/flow_ui.dart';
import 'widgets/flow_v4.dart';

class FlowCycleStats extends ConsumerWidget {
  const FlowCycleStats({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = ref.watch(cycleHistoryQuery);
    final cycles = q.data ?? const <Map<String, dynamic>>[];
    final stats = ref.watch(cycleStatsProvider);
    if (q.isLoading) {
      return const FlowSkeletonCard(bars: [(height: 60, radius: 16), (height: 60, radius: 16)]);
    }
    final day = tr('flowcyclestats_gun_54e78d', 'gün');
    Widget tile(String icon, Color tint, Color ink, String label, String value) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: V4.bg, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            V4IconTile(size: 36, radius: 12, tint: tint, ink: ink, svg: icon, iconSize: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(11, color: V4.soft2, height: 1.3)),
                const SizedBox(height: 1),
                Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: V4.t(16, weight: FontWeight.w700, height: 1.3)),
              ]),
            ),
          ]),
        );
    final tiles = [
      tile(FlowIcons.calendar, V4.pinkTint, V4.primaryText, tr('untranslated_orta_tsikl_vxzcvs', 'Orta Tsikl'), '${stats.averageCycleLength} $day'),
      tile(FlowIcons.clock, V4.blueTint, V4.blueInk, tr('untranslated_orta_period_tvx5me', 'Orta Period'), '${stats.averagePeriodLength} $day'),
      tile(FlowIcons.trend, FlowColors.amberTint, V4.amberInk, tr('untranslated_diapazon_dgfplg', 'Diapazon'), '${stats.shortestCycle}–${stats.longestCycle} $day'),
      tile(FlowIcons.pulse, FlowColors.greenTint, V4.greenInk, tr('untranslated_variasiya_nbjh0m', 'Variasiya'),
          '${stats.cycleVariation} ${tr('flowcyclestats_gun_ferq_d595f3', 'gün fərq')}'),
    ];
    final shown = cycles.take(3).toList();
    return AFadeIn(
      child: V4Card(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(tr('flowcyclestats_tsikl_statistikasi_e8cbea', 'Tsikl Statistikası'), style: V4.t(17, weight: FontWeight.w700, height: 1.25)),
              ),
            ),
            Text(tr('flowcyclestats_tsikl_count', '{count} tsikl').replaceFirst('{count}', '${stats.totalCycles}'),
                style: V4.t(13, weight: FontWeight.w600, color: V4.soft2, height: 1.25)),
          ]),
          const SizedBox(height: 12),
          IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: tiles[0]), const SizedBox(width: 8), Expanded(child: tiles[1])])),
          const SizedBox(height: 8),
          IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: tiles[2]), const SizedBox(width: 8), Expanded(child: tiles[3])])),
          if (stats.anomalousCycles > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(feature37Text('cycle_anomaly_note').replaceFirst('{n}', '${stats.anomalousCycles}'), style: V4.t(12, color: V4.soft2, height: 1.5)),
            ),
          if (cycles.isNotEmpty) ...[
            const SizedBox(height: 14),
            flowEyebrow(tr('flowcyclestats_son_tsikller_7e7eb6', 'Son Tsikllər'), weight: FontWeight.w700),
            const SizedBox(height: 12),
            for (var i = 0; i < shown.length; i++) _row(shown[i], i == shown.length - 1, day),
          ],
          if (cycles.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 4),
              child: Column(children: [
                const V4Svg(FlowIcons.calendar, size: 32, color: V4.faint),
                const SizedBox(height: 8),
                Text(tr('flowcyclestats_tsikl_tarixi_yoxdur_b78f8c', 'Tsikl tarixi yoxdur'), textAlign: TextAlign.center, style: V4.t(14, weight: FontWeight.w700, height: 1.3)),
                const SizedBox(height: 3),
                Text(tr('flowcyclestats_period_gunlerini_qeyd_etdikde__f44b96', 'Period günlərini qeyd etdikdə tarix yaranacaq'),
                    textAlign: TextAlign.center, style: V4.t(12, color: V4.soft2, height: 1.4)),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _row(Map<String, dynamic> c, bool last, String day) {
    final start = storedCalendarDate(c['start_date']);
    final end = storedCalendarDate(c['end_date']);
    final length = c['cycle_length'] as num?;
    final period = c['period_length'] as num?;
    final range = start == null ? '—' : (end != null && end != start ? '${flowFormat(start, 'd MMM')} – ${flowFormat(end, 'd MMM')}' : flowFormat(start, 'd MMM'));
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: FlowColors.divider))),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: V4.bg, borderRadius: BorderRadius.circular(13)),
          child: Text('#${c['cycle_number']}', style: V4.t(13, weight: FontWeight.w700, color: V4.soft2, height: 1.2)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(range, style: V4.t(14, weight: FontWeight.w700, height: 1.3)),
            const SizedBox(height: 2),
            Text(
              length != null && length != 0
                  ? tr('flowcyclestats_gun_tsikl_f123bc', '{length} gün tsikl').replaceFirst('{length}', '$length')
                  : tr('flowcyclestats_davam_edir_f842cd', 'Davam edir'),
              style: V4.t(12, color: V4.soft2, height: 1.3),
            ),
          ]),
        ),
        if (isAnomalousCycleLength(length)) ...[
          const SizedBox(width: 6),
          FlowTag(feature37Text('cycle_anomaly_badge'), bg: FlowColors.amberTint, fg: V4.amberDeep, weight: FontWeight.w700),
        ],
        if (period != null && period != 0) ...[
          const SizedBox(width: 6),
          FlowTag('$period $day', bg: V4.pinkTint, fg: V4.primaryText, weight: FontWeight.w700),
        ],
      ]),
    );
  }
}
