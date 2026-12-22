// Flutter-only (no React counterpart): keeps the v4 home headlines on their designed lines next to the header
// buttons (search button + mode pill).
import 'package:flutter/widgets.dart';

/// [child] as is when its lines fit; scaled down (at most to [minScale]) instead of wrapping when a line is a little
/// too wide ("Həftə 24 · Gün 2" next to the search button and the mode pill on a 390 pt phone). A line that would
/// need more than that (large text settings, long languages) wraps as before, so text scaling is kept.
class FitHeadline extends StatelessWidget {
  const FitHeadline({super.key, required this.child, this.minScale = 0.8});
  final Text child;
  final double minScale;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final style = DefaultTextStyle.of(context).style.merge(child.style);
      final span = child.textSpan ?? TextSpan(text: child.data);
      final painter = TextPainter(
        text: TextSpan(style: style, children: [span]),
        textDirection: Directionality.of(context),
        textScaler: child.textScaler ?? MediaQuery.textScalerOf(context),
      )..layout();
      final natural = painter.width;
      painter.dispose();
      if (!constraints.hasBoundedWidth || natural <= constraints.maxWidth || natural * minScale > constraints.maxWidth) return child;
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: DefaultTextStyle.merge(softWrap: false, child: child),
      );
    });
  }
}
