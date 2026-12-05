// Ported from: src/components/flow/FlowMoodChart.tsx (recharts AreaChart → fl_chart; deviations in README)
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import '../../domain/dates/local_date.dart' show storedCalendarDate;
import 'data/flow_hooks.dart';
import 'widgets/flow_common.dart';
import 'widgets/flow_ui.dart';
import 'widgets/flow_v4.dart';

// FlowMoodChart.tsx literals: mood #ec4899, energy #f59e0b.
const Color _mood = V4Auto(0xFFEC4899);
const Color _energy = V4Auto(0xFFF59E0B);

class MoodPoint {
  const MoodPoint(this.date, this.dayLabel, this.mood, this.energy, this.pain, this.sleep);
  final String date;
  final String dayLabel;
  final num? mood;
  final num? energy;
  final num? pain;
  final num? sleep;
}

num? _truthy(Object? v) => v is num && v != 0 ? v : null;

/// The last 14 days (oldest first) with the logged values.
List<MoodPoint> moodChartData(List<Map<String, dynamic>> rows, DateTime now) => [
      for (var i = 13; i >= 0; i--)
        () {
          final d = DateTime(now.year, now.month, now.day - i);
          final key = ymd(d);
          final r = rows.where((x) => x['log_date'] == key).firstOrNull;
          return MoodPoint(key, flowFormat(d, 'd'), _truthy(r?['mood']), _truthy(r?['energy_level']), _truthy(r?['pain_level']),
              _truthy(r?['sleep_quality']));
        }(),
    ];

String _avg(List<Map<String, dynamic>> rows, String key) {
  final w = rows.where((r) => _truthy(r[key]) != null).toList();
  if (w.isEmpty) return '-';
  return (w.fold<num>(0, (s, r) => s + (r[key] as num)) / w.length).toStringAsFixed(1);
}

class FlowMoodChart extends ConsumerWidget {
  const FlowMoodChart({super.key, this.onLog});

  /// "Əhval qeyd et" of the empty state (opens the daily log). Hidden when null.
  final VoidCallback? onLog;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = context.a;
    final s = context.tokens.shadcn;
    final q = ref.watch(flowMoodChartQuery);
    final rows = q.data ?? const <Map<String, dynamic>>[];
    if (q.isLoading) return const FlowSkeletonCard(bars: [(height: 150, radius: 16)]);
    final data = moodChartData(rows, flowNow());
    final title = tr('flowmoodchart_ehval_qrafiki_fe3531', 'Əhval Qrafiki');
    final last14 = tr('flowmoodchart_son_14_gun_6be43a', 'Son 14 gün');

    LineChartBarData area(Color c, num? Function(MoodPoint) pick) {
      final spots = [for (var i = 0; i < data.length; i++) if (pick(data[i]) != null) FlSpot(i.toDouble(), pick(data[i])!.toDouble())];
      return LineChartBarData(
        spots: spots, // connectNulls: missing days are skipped, the line joins the logged ones
        isCurved: true,
        preventCurveOverShooting: true,
        color: c,
        barWidth: 2,
        dotData: FlDotData(getDotPainter: (_, _, _, _) => FlDotCirclePainter(radius: 3, color: c, strokeWidth: 2, strokeColor: c)),
        belowBarData: BarAreaData(
          show: true,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.05, 0.95],
            colors: [c.withValues(alpha: 0.3), c.withValues(alpha: 0)],
          ),
        ),
      );
    }

    Widget chart() => SizedBox(
          height: 160, // h-40
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 5, 5, 5), // recharts default chart margin
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: 13,
                minY: 0,
                maxY: 5,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: const AxisTitles(),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      interval: 1,
                      getTitlesWidget: (v, meta) => SideTitleWidget(
                        meta: meta,
                        space: 4,
                        child: Text(data[v.toInt().clamp(0, 13)].dayLabel, style: TextStyle(fontSize: 10, color: s.mutedForeground)),
                      ),
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => a.surface,
                    tooltipBorder: BorderSide(color: a.lineStrong),
                    tooltipBorderRadius: BorderRadius.circular(8),
                    tooltipPadding: const EdgeInsets.all(12),
                    fitInsideHorizontally: true,
                    getTooltipItems: (spots) => [
                      for (var i = 0; i < spots.length; i++)
                        i == 0 ? _tooltip(context, data[spots[i].x.toInt()]) : null,
                    ],
                  ),
                ),
                lineBarsData: [area(_mood, (p) => p.mood), area(_energy, (p) => p.energy)],
              ),
              duration: Duration.zero,
            ),
          ),
        );

    Widget tile(String icon, Color tint, Color ink, String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              V4Svg(icon, size: 20, color: ink),
              const SizedBox(height: 4),
              Text(value, style: V4.t(16, weight: FontWeight.w700, height: 1.25)),
              const SizedBox(height: 4),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(11, color: V4.soft2, height: 1.25)),
            ]),
          ),
        );
    String avg(String key) {
      final v = _avg(rows, key);
      return v == '-' ? '—' : v;
    }

    return AFadeIn(
      child: V4Card(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(child: Semantics(header: true, child: Text(title, style: V4.t(17, weight: FontWeight.w700, height: 1.25)))),
            Text(last14, style: V4.t(13, weight: FontWeight.w600, color: V4.soft2, height: 1.25)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            tile(FlowIcons.smileStat, V4.pinkTint, V4.primaryText, avg('mood'), tr('flowmoodchart_orta_ehval_d444a0', 'Orta Əhval')),
            const SizedBox(width: 8),
            tile(FlowIcons.boltStat, FlowColors.amberTint, V4.amberInk, avg('energy_level'), tr('untranslated_orta_enerji_ojxdi0', 'Orta Enerji')),
            const SizedBox(width: 8),
            tile(FlowIcons.heart, FlowColors.lavTint, V4.lavInk, '${rows.length}', tr('flowmoodchart_qeyd_sayi_3b2708', 'Qeyd Sayı')),
          ]),
          const SizedBox(height: 12),
          if (rows.isNotEmpty) ...[
            chart(),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 14, children: [
                ALegendItem(color: _mood, label: tr('flowmoodchart_ehval_0457f9', 'Əhval')),
                ALegendItem(color: _energy, label: tr('untranslated_enerji_q6zcss', 'Enerji')),
              ]),
            ),
          ] else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: V4.bg, borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                Expanded(
                  child: Text(
                      trInline('flow_mood_chart.dart', 'Hələ əhval qeydi yoxdur. Bir neçə gün qeyd etdikdən sonra qrafik burada görünəcək.'),
                      style: V4.t(13, color: V4.soft2, height: 1.45)),
                ),
                if (onLog != null) ...[
                  const SizedBox(width: 12),
                  Semantics(
                    button: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onLog,
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: V4.primary, borderRadius: BorderRadius.circular(22)),
                        child: Text(trInline('flow_mood_chart.dart', 'Əhval qeyd et'), style: V4.t(13, weight: FontWeight.w700, color: V4.onPrimary, height: 1.2)),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
        ]),
      ),
    );
  }

  LineTooltipItem _tooltip(BuildContext context, MoodPoint p) {
    final s = context.tokens.shadcn;
    final date = storedCalendarDate(p.date);
    final sub = TextStyle(fontSize: 12, color: s.mutedForeground, height: 16 / 12);
    const faces = ['', '😢', '😔', '😐', '😊', '🥰'];
    return LineTooltipItem(
      date != null ? flowFormat(date, 'd MMMM') : '',
      TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: s.foreground, height: 20 / 14),
      textAlign: TextAlign.start,
      children: [
        if (p.mood != null) TextSpan(text: '\n${tr('flowmoodchart_ehval_1ea198', 'Əhval:')} ${faces[p.mood!.toInt().clamp(0, 5)]} (${p.mood}/5)', style: sub),
        if (p.energy != null) TextSpan(text: '\n${tr('common_enerji_label', 'Enerji:')} ${p.energy}/5', style: sub),
        if (p.sleep != null) TextSpan(text: '\n${tr('flowmoodchart_yuxu_label', 'Yuxu:')} ${p.sleep}/5', style: sub),
      ],
    );
  }
}
