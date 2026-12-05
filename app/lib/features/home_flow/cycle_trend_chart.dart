// Ported from: src/components/flow/CycleTrendChart.tsx (recharts LineChart → fl_chart; deviations in README)
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import 'data/flow_hooks.dart';
import 'widgets/flow_ui.dart';

/// `{ cycle: '#n', length }` points, oldest first (last 12 with a length).
List<({String cycle, int length})> cycleTrendData(List<Map<String, dynamic>> cycles) => [
      for (final c in cycles.where((c) => (c['cycle_length'] as num? ?? 0) > 0).take(12).toList().reversed)
        (cycle: '#${c['cycle_number']}', length: (c['cycle_length'] as num).toInt()),
    ];

class CycleTrendChart extends ConsumerWidget {
  const CycleTrendChart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = ref.watch(cycleHistoryQuery);
    final stats = ref.watch(cycleStatsProvider);
    final data = cycleTrendData(q.data ?? const []);
    if (q.isLoading) return const FlowSkeletonCard(titleWidthFactor: 0.5, bars: [(height: 150, radius: 16)]);
    if (data.length < 2) return const SizedBox.shrink();
    final day = tr('common_gun', 'gün');
    final label = trInline('cycle_trend_chart.dart', 'Tsikl uzunluğu: {points}. Normal diapazon 21–35 gün.')
        .replaceFirst('{points}', [for (final d in data) '${d.cycle} – ${d.length} $day'].join(', '));

    return AFadeIn(
      child: V4Card(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(tr('cycletrendchart_tsikl_uzunlugu_trendi_13a67d', 'Tsikl Uzunluğu Trendi'), style: V4.t(17, weight: FontWeight.w700, height: 1.25)),
              ),
            ),
            Text(tr('cycletrendchart_tsikl_count', '{count} tsikl').replaceFirst('{count}', '${data.length}'),
                style: V4.t(13, weight: FontWeight.w600, color: V4.soft2, height: 1.25)),
          ]),
          const SizedBox(height: 8),
          Semantics(
            label: label,
            image: true,
            excludeSemantics: true,
            child: LayoutBuilder(builder: (context, c) {
              final w = c.maxWidth;
              final k = w / 320;
              return SizedBox(
                width: w,
                height: 190 * k,
                child: CustomPaint(
                  painter: _TrendPainter(
                    data: data,
                    average: stats.averageCycleLength,
                    dayUnit: day,
                    averageLabel: tr('common_orta', 'Orta'),
                    normalLabel: trInline('cycle_trend_chart.dart', 'Normal 21–35'),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          Text(tr('cycletrendchart_normal_diapazon_21_35_gun_acog_48b2bf', 'Normal diapazon: 21–35 gün (ACOG)'),
              textAlign: TextAlign.center, style: V4.t(12, color: V4.soft2, height: 1.4)),
        ]),
      ),
    );
  }
}

/// The artboard's SVG chart (viewBox 320x190, scaled to the card width): normal band 21–35, average line, grid,
/// smooth line with white-ringed dots and value labels, `#n` cycle labels.
class _TrendPainter extends CustomPainter {
  _TrendPainter({required this.data, required this.average, required this.dayUnit, required this.averageLabel, required this.normalLabel});
  final List<({String cycle, int length})> data;
  final int average;
  final String dayUnit;
  final String averageLabel;
  final String normalLabel;

  static const double _left = 34, _right = 310, _top = 32, _bottom = 160, _x0 = 50, _x1 = 294;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 320;
    canvas.save();
    canvas.scale(k);
    final maxLen = data.map((d) => d.length).fold<int>(0, (a, b) => a > b ? a : b);
    final top = maxLen > 35 ? maxLen.toDouble() : 45.0;
    const bottomV = 15.0;
    double y(num v) => _bottom - (v - bottomV) / (top - bottomV) * (_bottom - _top);
    double x(int i) => data.length == 1 ? (_x0 + _x1) / 2 : _x0 + i * (_x1 - _x0) / (data.length - 1);

    // normal band 21–35
    canvas.drawRect(Rect.fromLTRB(_left, y(35), _right, y(21)), Paint()..color = const V4Auto(0xFFE6F5EA));
    // grid
    final mid = ((top + bottomV) / 2).roundToDouble();
    final grid = Paint()
      ..color = const V4Auto(0xFFF1E7E8)
      ..strokeWidth = 1;
    for (final v in [top, if ((mid - 35).abs() > 8 && (mid - bottomV).abs() > 8) mid, bottomV]) {
      _dashed(canvas, Offset(_left, y(v)), Offset(_right, y(v)), grid, 3, 4);
    }
    // average line
    if (average > 0) {
      _dashed(
          canvas,
          Offset(_left, y(average)),
          Offset(_right, y(average)),
          Paint()
            ..color = const V4Auto(0xFFFF8D89)
            ..strokeWidth = 1.4,
          6,
          4);
      _text(canvas, '$averageLabel $average', Offset(306, y(average) - 4), V4.t(10, weight: FontWeight.w600, color: V4.primaryText), align: 1);
    }
    _text(canvas, normalLabel, Offset(306, y(35) - 4), V4.t(10, weight: FontWeight.w600, color: V4.greenInk), align: 1);
    // y tick labels
    final tick = V4.t(10, weight: FontWeight.w500, color: V4.soft2);
    for (final v in {top, if ((mid - 35).abs() > 8 && (mid - bottomV).abs() > 8) mid, 35.0, bottomV}) {
      _text(canvas, '${v.round()}', Offset(26, y(v) + 3), tick, align: 1);
    }
    // line
    final pts = [for (var i = 0; i < data.length; i++) Offset(x(i), y(data[i].length))];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final p0 = pts[i - 1], p1 = pts[i];
      final dx = (p1.dx - p0.dx) / 2;
      path.cubicTo(p0.dx + dx, p0.dy, p1.dx - dx, p1.dy, p1.dx, p1.dy);
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..color = V4.primary);
    final valueStyle = V4.t(11, weight: FontWeight.w700);
    final cycleStyle = V4.t(11, weight: FontWeight.w600, color: V4.soft2);
    for (var i = 0; i < pts.length; i++) {
      canvas.drawCircle(pts[i], 5, Paint()..color = V4.primary);
      canvas.drawCircle(
          pts[i],
          5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = V4.white);
      if (i == 0) {
        _text(canvas, '${data[i].length} $dayUnit', Offset(pts[i].dx + 12, pts[i].dy - 2), valueStyle);
      } else {
        _text(canvas, '${data[i].length}', Offset(pts[i].dx, pts[i].dy - 7), valueStyle, align: 0.5);
      }
      _text(canvas, data[i].cycle, Offset(pts[i].dx, 180), cycleStyle, align: 0.5);
    }
    canvas.restore();
  }

  /// SVG `<text>` at baseline [at]; [align] 0 = start, 0.5 = middle, 1 = end.
  void _text(Canvas canvas, String text, Offset at, TextStyle style, {double align = 0}) {
    final tp = TextPainter(text: TextSpan(text: text, style: style.copyWith(height: 1)), textDirection: TextDirection.ltr)..layout();
    final baseline = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    tp.paint(canvas, Offset(at.dx - tp.width * align, at.dy - baseline));
  }

  void _dashed(Canvas canvas, Offset a, Offset b, Paint p, double dash, double gap) {
    for (var x = a.dx; x < b.dx; x += dash + gap) {
      canvas.drawLine(Offset(x, a.dy), Offset((x + dash).clamp(a.dx, b.dx), b.dy), p);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.data != data || old.average != average;
}
