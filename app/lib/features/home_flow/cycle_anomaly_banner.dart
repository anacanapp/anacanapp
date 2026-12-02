// Ported from: src/components/flow/CycleAnomalyBanner.tsx
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import 'data/flow_hooks.dart';
import 'widgets/flow_ui.dart';
import 'widgets/flow_v4.dart';

class CycleAnomaly {
  const CycleAnomaly(this.warn, this.title, this.message);
  final bool warn;
  final String title;
  final String message;
}

/// The anomaly list the banner shows (empty → nothing rendered).
List<CycleAnomaly> cycleAnomalies(List<Map<String, dynamic>> cycles, CycleStatsData stats) {
  if (!cycles.any((c) => c['cycle_length'] != null && c['cycle_length'] != 0)) return const [];
  return [
    if (stats.shortestCycle > 0 && stats.shortestCycle < 21)
      CycleAnomaly(
          true,
          tr('cycleanomalybanner_qisa_tsikl_askar_edildi_b0e734', 'Qısa tsikl aşkar edildi'),
          tr('flow_shortest_cycle_msg', 'Ən qısa tsikliniz {days} gündür. 21 gündən az tsikllər həkim müraciəti tələb edə bilər.')
              .replaceFirst('{days}', '${stats.shortestCycle}')),
    if (stats.longestCycle > 35)
      CycleAnomaly(
          true,
          tr('cycleanomalybanner_uzun_tsikl_askar_edildi_14479e', 'Uzun tsikl aşkar edildi'),
          tr('flow_longest_cycle_msg', 'Ən uzun tsikliniz {days} gündür. 35 gündən uzun tsikllər PCOS və ya hormonal disbalans əlaməti ola bilər.')
              .replaceFirst('{days}', '${stats.longestCycle}')),
    if (cycles.length >= 3 && stats.cycleVariation > 7)
      CycleAnomaly(
          false,
          tr('cycleanomalybanner_duzensiz_tsikl_7b2693', 'Düzənsiz tsikl'),
          tr('flow_cycle_diff_msg', 'Tsikllər arasında {days} gün fərq var. Bu stress, çəki dəyişikliyi və ya tireoid problemlərlə bağlı ola bilər.')
              .replaceFirst('{days}', '${stats.cycleVariation}')),
  ];
}

class CycleAnomalyBanner extends ConsumerWidget {
  const CycleAnomalyBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cycles = ref.watch(cycleHistoryQuery).data ?? const <Map<String, dynamic>>[];
    final anomalies = cycleAnomalies(cycles, ref.watch(cycleStatsProvider));
    if (anomalies.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final an in anomalies)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: FramerEnter(
            dy: 6,
            child: V4Card(
              radius: 24,
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  V4IconTile(
                    size: 42,
                    radius: 14,
                    tint: an.warn ? FlowColors.amberTint : V4.blueTint,
                    ink: an.warn ? V4.amberInk : V4.blueInk,
                    svg: an.warn ? FlowIcons.warn : FlowIcons.info,
                    iconSize: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(an.title, style: V4.t(15, weight: FontWeight.w700, height: 1.3))),
                ]),
                const SizedBox(height: 10),
                Text(an.message, style: V4.t(13, color: V4.body, height: 1.55)),
              ]),
            ),
          ),
        ),
    ]);
  }
}
