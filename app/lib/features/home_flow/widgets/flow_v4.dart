// v4 "Yeni Dizayn" building blocks of the cycle home (PeriodMain) and the cycle calendar / statistics screen
// (PeriodStat). Values are copied from the artboards' inline styles (390x844, Plus Jakarta Sans).
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../design/design.dart';

/// Inline icon paths of the artboards (`.ic` stroke icons, viewBox 24).
abstract final class FlowIcons {
  static const drop = '<path d="M12 22a7 7 0 0 0 7-7c0-2-1-3.9-3-5.5s-3.5-4-4-6.5c-.5 2.5-2 4.9-4 6.5C6 11.1 5 13 5 15a7 7 0 0 0 7 7z"/>';
  static const heart =
      '<path d="M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7z"/>';
  static const sparkle = '<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z"/>';
  static const chevronDown = '<path d="M6 9l6 6 6-6"/>';
  static const chevronRight = '<path d="M9 6l6 6-6 6"/>';
  static const chevronLeft = '<path d="M15 6l-6 6 6 6"/>';
  static const check = '<path d="M5 12l5 5L20 7"/>';
  static const plus = '<path d="M12 5v14M5 12h14"/>';
  static const trend = '<path d="M22 7l-8.5 8.5-5-5L2 17M16 7h6v6"/>';
  static const smile = '<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM8.5 14.5a4.5 4.5 0 0 0 7 0M9 9.5h.01M15 9.5h.01"/>';
  static const smileStat = '<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM8.5 14a4 4 0 0 0 7 0M9 9.5h.01M15 9.5h.01"/>';
  static const pulse = '<path d="M22 12h-4l-3 9L9 3l-3 9H2"/>';
  static const pill = '<path d="M10.5 20.5l10-10a4.95 4.95 0 1 0-7-7l-10 10a4.95 4.95 0 1 0 7 7zM8.5 8.5l7 7"/>';
  static const bolt = '<path d="M13 2L3 14h9l-1 8 10-12h-9z"/>';
  static const boltStat = '<path d="M13 2L4 14h7l-1 8 9-12h-7z"/>';
  static const food = '<path d="M12 21a9 9 0 0 0 9-9H3a9 9 0 0 0 9 9zM7 21h10M19.5 12L22 6"/>';
  static const people = '<path d="M9 8a4 4 0 1 1 0 .01M2 21a7 7 0 0 1 14 0M16 3.5a4 4 0 0 1 0 7.5M22 21a7 7 0 0 0-4-6.3"/>';
  static const calendar = '<path d="M5 4h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM16 2v4M8 2v4M3 10h18"/>';
  static const clock = '<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM12 7v5l3 2"/>';
  static const warn = '<path d="M10.3 3.9L1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0zM12 9v4M12 17h.01"/>';
  static const info = '<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM12 16v-4M12 8h.01"/>';
  static const pencil = '<path d="M12 20h9M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z"/>';
  static const bell = '<path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.94 1.94 0 0 0 3.4 0"/>';
  static const arrowLeft = '<path d="M19 12H5M12 19l-7-7 7-7"/>';
}

/// Extra artboard colours not in [V4].
abstract final class FlowColors {
  static const coral = V4Auto(0xFFFF8D89);
  static const green = V4Auto(0xFF9FD4AE);
  static const lav = V4Auto(0xFFB9A6F2);
  static const amber = V4Auto(0xFFF7C98B);
  static const lavTint = V4Auto(0xFFEFE9FD);
  static const amberTint = V4Auto(0xFFFFF1DE);
  static const greenTint = V4Auto(0xFFE6F5EA);
  static const divider = V4Auto(0xFFF4ECEC);
  static const switchOff = V4Auto(0xFFD9C9CC);
  static const chipBorder = V4Auto(0xFFEFE5E6);
  static const ovu = V4Auto(0xFFAB84EE);
}

/// Card shadow `0 6px 18px rgba(196,38,46,.07)`.
List<BoxShadow> get flowCardShadow => V4.cardShadow;

/// Small pill tag (`height 26; padding 0 10; radius 13; 11px w600`).
class FlowTag extends StatelessWidget {
  const FlowTag(this.text, {super.key, required this.bg, required this.fg, this.height = 26, this.fontSize = 11, this.weight = FontWeight.w600, this.padding = 10});
  final String text;
  final Color bg;
  final Color fg;
  final double height;
  final double fontSize;
  final FontWeight weight;
  final double padding;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: padding),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(height / 2)),
        child: Center(widthFactor: 1, child: Text(text, maxLines: 1, softWrap: false, style: V4.t(fontSize, weight: weight, color: fg, height: 1.2))),
      );
}

/// Section title row of the home: 20px w600 (-0.01em) + optional link (14px w600 #C4262E + chevron 16).
class FlowSectionTitle extends StatelessWidget {
  const FlowSectionTitle(this.title, {super.key, this.top = 26, this.action, this.onAction, this.trailing, this.size = 20, this.weight = FontWeight.w600});
  final String title;
  final double top;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;
  final double size;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: action != null ? 44 : 0),
          child: Row(children: [
            Expanded(child: Semantics(header: true, child: Text(title, style: V4.t(size, weight: weight, ls: -0.01, height: 1.25)))),
            ?trailing,
            if (action != null) FlowLink(action!, onTap: onAction, fontSize: 14, iconSize: 16, minHeight: 44),
          ]),
        ),
      );
}

/// Text link with a trailing chevron (`#C4262E`, w600).
class FlowLink extends StatelessWidget {
  const FlowLink(this.label, {super.key, this.onTap, this.fontSize = 13, this.iconSize = 14, this.minHeight = 32, this.weight = FontWeight.w600, this.gap = 2});
  final String label;
  final VoidCallback? onTap;
  final double fontSize;
  final double iconSize;
  final double minHeight;
  final FontWeight weight;
  final double gap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(label, style: V4.t(fontSize, weight: weight, color: V4.primaryText, height: 1.2)),
              SizedBox(width: gap),
              V4Svg(FlowIcons.chevronRight, size: iconSize, color: V4.primaryText, strokeWidth: 1.8),
            ]),
          ),
        ),
      );
}

/// Segmented control (`height 52; padding 4; radius 26; white .7`), selected item [selBg]/[selFg].
class FlowSegmented<T> extends StatelessWidget {
  const FlowSegmented({
    super.key,
    required this.items,
    required this.selected,
    required this.onTap,
    this.background = const V4Auto(0xB3FFFFFF),
    this.selBg = V4.white,
    this.selFg = V4.primaryText,
    this.fg = V4.soft3,
    this.fontSize = 14,
    this.label,
  });
  final List<(T, String)> items;
  final T selected;
  final ValueChanged<T> onTap;
  final Color background;
  final Color selBg;
  final Color selFg;
  final Color fg;
  final double fontSize;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      container: label != null,
      child: Container(
        height: 52,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(26)),
        child: Row(children: [
          for (final (i, it) in items.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                button: true,
                selected: selected == it.$1,
                toggled: selected == it.$1,
                label: it.$2,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(it.$1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: selected == it.$1 ? selBg : const Color(0x00FFFFFF), borderRadius: BorderRadius.circular(22)),
                    child: Text(it.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: V4.t(fontSize, weight: FontWeight.w600, color: selected == it.$1 ? selFg : fg, height: 1.2)),
                  ),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Pill switch of the artboards (`52x32; radius 16; padding 3; knob 26`), on #D93A40 / off #D9C9CC.
class FlowSwitch extends StatelessWidget {
  const FlowSwitch({super.key, required this.checked, this.onChanged, this.semanticLabel});
  final bool checked;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Semantics(
      toggled: checked,
      enabled: enabled,
      label: semanticLabel,
      button: true,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!checked) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 52,
          height: 32,
          padding: const EdgeInsets.all(3),
          alignment: checked ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
          decoration: BoxDecoration(color: checked ? V4.primary : FlowColors.switchOff, borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: V4.white,
              shape: BoxShape.circle,
              boxShadow: [v4Shadow(1, 3, const Color(0x33000000))],
            ),
          ),
        ),
      ),
    );
  }
}

/// Uppercase eyebrow (`11px w600/700, .06em, #735F65`).
Widget flowEyebrow(String text, {FontWeight weight = FontWeight.w600}) =>
    Text(_upper(text), style: V4.t(11, weight: weight, color: V4.soft, ls: 0.06, height: 1.3));

String _upper(String text) => text.replaceAll('i', 'İ').toUpperCase();

/// Sentence case for Azerbaijani UI labels whose shared copy is Title Cased (`Follikulyar Faza` → `Follikulyar faza`),
/// as the v4 artboards write them. Only words written `Xxxx` are lowered (acronyms such as `PMS`, `LH` stay);
/// other languages are returned unchanged.
String flowSentence(String text) {
  if (currentLanguage() != 'az') return text;
  final words = text.split(' ');
  for (var i = 1; i < words.length; i++) {
    final w = words[i];
    if (w.length < 2) continue;
    final first = w[0], second = w[1];
    final isCap = first != first.toLowerCase() || first == 'İ';
    final restLower = second == second.toLowerCase() && second != second.toUpperCase();
    if (!isCap || !restLower) continue;
    final lowered = first == 'I' ? 'ı' : (first == 'İ' ? 'i' : first.toLowerCase());
    words[i] = lowered + w.substring(1);
  }
  return words.join(' ');
}

/// The cycle ring of the hero card (viewBox 120 → [size]): white .7 disc, four phase arcs (stroke 10, round caps,
/// painted in order so a later cap overlaps the previous arc like the SVG) and the today marker.
class FlowCycleRing extends StatelessWidget {
  const FlowCycleRing({
    super.key,
    required this.cycleLength,
    required this.periodLength,
    required this.day,
    this.size = 132,
    this.fertileStroke = 10,
    required this.center,
  });
  final int cycleLength;
  final int periodLength;
  final int day;
  final double size;
  final double fertileStroke;
  final Widget center;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(cycleLength, periodLength, day, fertileStroke),
          child: Center(child: center),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.length, this.period, this.day, this.fertileStroke);
  final int length;
  final int period;
  final int day;
  final double fertileStroke;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 120;
    canvas.save();
    canvas.scale(k);
    const c = Offset(60, 60);
    const r = 50.0;
    canvas.drawCircle(c, r, Paint()..color = const V4Auto(0xB3FFFFFF));
    final l = length <= 0 ? 28 : length;
    final p = period.clamp(1, l - 1);
    final ovulation = l - 14;
    final fertileStart = (ovulation - 5).clamp(p, l);
    final fertileEnd = (ovulation + 2).clamp(fertileStart, l);
    const circ = 2 * math.pi * r;
    final perDay = circ / l;
    final rect = Rect.fromCircle(center: c, radius: r);
    void arc(int from, int to, Color color, double stroke) {
      if (to <= from) return;
      // dasharray: length (to-from)*perDay - 4, offset from*perDay + 1.5 (the artboard's 28-day values).
      final start = from * perDay + 1.5;
      final len = (to - from) * perDay - 4;
      if (len <= 0) return;
      canvas.drawArc(
        rect,
        -math.pi / 2 + start / r,
        len / r,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }

    arc(0, p, FlowColors.coral, 10);
    arc(p, fertileStart, FlowColors.green, 10);
    arc(fertileStart, fertileEnd, FlowColors.lav, fertileStroke);
    arc(fertileEnd, l, FlowColors.amber, 10);
    final d = day.clamp(1, l);
    final angle = -math.pi / 2 + (d - 0.5) / l * 2 * math.pi;
    final m = c + Offset(math.cos(angle), math.sin(angle)) * r;
    canvas.drawCircle(m, 8, Paint()..color = V4.white);
    canvas.drawCircle(
        m,
        8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = V4.primary);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.length != length || old.period != period || old.day != day || old.fertileStroke != fertileStroke;
}
