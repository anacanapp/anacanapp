import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/voice.dart';
import '../theme.dart';

/// Rova's arch mark.
class RovaMark extends StatelessWidget {
  const RovaMark({super.key, this.size = 20, this.color = RC.ink});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _ArchPainter(color));
}

class _ArchPainter extends CustomPainter {
  _ArchPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(4 * s, 21 * s)
      ..lineTo(4 * s, 11 * s)
      ..arcToPoint(Offset(20 * s, 11 * s), radius: Radius.circular(8 * s))
      ..lineTo(20 * s, 21 * s)
      ..moveTo(9 * s, 21 * s)
      ..lineTo(9 * s, 15 * s)
      ..arcToPoint(Offset(15 * s, 15 * s), radius: Radius.circular(3 * s))
      ..lineTo(15 * s, 21 * s)
      ..moveTo(3 * s, 21 * s)
      ..lineTo(21 * s, 21 * s);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_ArchPainter old) => old.color != color;
}

class RCard extends StatelessWidget {
  const RCard({super.key, required this.child, this.color, this.padding = const EdgeInsets.all(16), this.onTap, this.gradient, this.margin});
  final Widget child;
  final Color? color;
  final Gradient? gradient;
  final EdgeInsets padding;
  final EdgeInsets? margin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      margin: margin ?? const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? RC.card) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    return box;
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          if (trailing != null) DefaultTextStyle.merge(style: const TextStyle(color: RC.muted, fontSize: 13), child: trailing!),
        ]),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.selected = false, this.onTap, this.color, this.dense = false, this.icon});
  final String text;
  final bool selected;
  final VoidCallback? onTap;
  final Color? color;
  final bool dense;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final bg = selected ? RC.ink : (color ?? Colors.white);
    final fg = selected ? Colors.white : RC.ink;
    return Material(
      color: bg,
      shape: StadiumBorder(side: BorderSide(color: selected || color != null ? Colors.transparent : RC.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: dense ? 10 : 14, vertical: dense ? 5 : 9),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 15, color: fg), const SizedBox(width: 5)],
            Flexible(
              child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontSize: dense ? 12 : 14, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Horizontal single-choice chips.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({super.key, required this.options, required this.value, required this.onChanged});
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final e in options.entries) ...[
            Pill(e.value, selected: e.key == value, onTap: () => onChanged(e.key)),
            const SizedBox(width: 8),
          ],
        ]),
      );
}

class Bar extends StatelessWidget {
  const Bar({super.key, required this.value, this.color = RC.ink, this.height = 6, this.track = const Color(0x14000000)});
  final double value;
  final Color color;
  final Color track;
  final double height;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: SizedBox(
          height: height,
          child: Stack(children: [
            Container(color: track),
            FractionallySizedBox(widthFactor: value.clamp(0, 1).toDouble(), child: Container(color: color)),
          ]),
        ),
      );
}

class Dot extends StatelessWidget {
  const Dot(this.color, {super.key, this.size = 8});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.color = RC.parla, this.size = 40});
  final String name;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: RC.tint(color, .35), shape: BoxShape.circle),
      child: Text(letter, style: TextStyle(fontWeight: FontWeight.w700, fontSize: size * .4)),
    );
  }
}

Color bizColor(Item? b) => RC.parse(str(b?['color']), RC.muted);

class BizTag extends StatelessWidget {
  const BizTag(this.biz, {super.key});
  final Item? biz;
  @override
  Widget build(BuildContext context) {
    if (biz == null) return const SizedBox.shrink();
    final c = bizColor(biz);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: RC.tint(c, .3), borderRadius: BorderRadius.circular(10)),
      child: Text(str(biz!['name']), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
    );
  }
}

class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: const TextStyle(color: RC.muted, height: 1.4)),
          if (action != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: onAction, icon: const Icon(Icons.add, size: 18), label: Text(action!)),
          ],
        ]),
      );
}

/// Page with a big title, used by every screen.
class RPage extends StatelessWidget {
  const RPage({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    this.actions = const [],
    this.back = false,
    this.fab,
    this.onRefresh,
  });
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final List<Widget> actions;
  final bool back;
  final Widget? fab;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (back)
            Padding(
              padding: const EdgeInsets.only(right: 10, top: 2),
              child: CircleIconButton(icon: Icons.arrow_back_ios_new, onTap: () => Navigator.of(context).maybePop(), tooltip: 'Geri'),
            ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: back ? 26 : 32, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.15)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: const TextStyle(color: RC.muted, fontSize: 13.5)),
              ],
            ]),
          ),
          ...actions,
        ]),
        const SizedBox(height: 18),
        ...children,
      ],
    );
    return Scaffold(
      backgroundColor: RC.sheet,
      floatingActionButton: fab,
      body: SafeArea(bottom: false, child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list)),
    );
  }
}

class CircleIconButton extends StatelessWidget {
  const CircleIconButton({super.key, required this.icon, required this.onTap, this.tooltip, this.badge, this.dark = false});
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final int? badge;
  final bool dark;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip ?? '',
        child: Stack(clipBehavior: Clip.none, children: [
          Material(
            color: dark ? RC.ink : Colors.white,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 19, color: dark ? Colors.white : RC.ink)),
            ),
          ),
          if (badge != null && badge! > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: RC.danger, borderRadius: BorderRadius.circular(9)),
                child: Text('${badge!}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ),
        ]),
      );
}

/// Dark card with a play button that reads [text] aloud.
class VoiceCard extends StatelessWidget {
  const VoiceCard({super.key, required this.id, required this.label, required this.text, this.trailing});
  final String id;
  final String label;
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final voice = context.watch<Voice>();
    final playing = voice.speakingKey == id;
    return RCard(
      color: RC.ink,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const Spacer(),
          if (trailing != null) Text(trailing!, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Material(
            color: Colors.white,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => voice.toggleSpeak(id, text),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(playing ? Icons.stop_rounded : Icons.play_arrow_rounded, color: RC.ink, semanticLabel: playing ? 'Dayandır' : 'Dinlə'),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Waveform(active: playing, seed: id.hashCode)),
        ]),
        const SizedBox(height: 12),
        Text(text, style: const TextStyle(color: Colors.white, height: 1.45, fontSize: 14.5)),
      ]),
    );
  }
}

class Waveform extends StatefulWidget {
  const Waveform({super.key, required this.active, required this.seed, this.color = Colors.white});
  final bool active;
  final int seed;
  final Color color;
  @override
  State<Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<Waveform> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final List<double> _h = List.generate(28, (i) => .25 + math.Random(widget.seed + i).nextDouble() * .75);

  @override
  void didUpdateWidget(Waveform old) {
    super.didUpdateWidget(old);
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (widget.active && !reduce) {
      _c.repeat(reverse: true);
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 30,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < _h.length; i++)
                Container(
                  width: 3,
                  height: 30 * (_h[i] * (widget.active ? (.55 + .45 * math.sin(_c.value * math.pi + i)).abs() : 1)).clamp(.15, 1),
                  decoration: BoxDecoration(color: widget.color.withValues(alpha: .85), borderRadius: BorderRadius.circular(2)),
                ),
            ],
          ),
        ),
      );
}

/// Simple vertical bars, e.g. daily spending.
class MiniBars extends StatelessWidget {
  const MiniBars({super.key, required this.values, this.labels, this.color = RC.parla, this.highlight, this.height = 90, this.negativeColor = RC.danger});
  final List<double> values;
  final List<String>? labels;
  final Color color;
  final Color negativeColor;
  final int? highlight;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    final maxV = values.map((v) => v.abs()).fold<double>(0, math.max);
    return SizedBox(
      height: height + (labels == null ? 0 : 18),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Container(
                  height: maxV == 0 ? 2 : math.max(2, height * values[i].abs() / maxV),
                  decoration: BoxDecoration(
                    color: values[i] < 0 ? negativeColor : (highlight == i ? RC.ink : color),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                if (labels != null)
                  SizedBox(
                    height: 18,
                    child: FittedBox(child: Text(labels![i], style: const TextStyle(fontSize: 10, color: RC.muted))),
                  ),
              ]),
            ),
          ),
      ]),
    );
  }
}

void toast(BuildContext context, String text, {String? undoLabel, VoidCallback? onUndo}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      action: onUndo == null ? null : SnackBarAction(label: undoLabel ?? 'Geri al', onPressed: onUndo, textColor: Colors.white),
    ));
}

Future<bool> confirm(BuildContext context, String title, String body, {String ok = 'Bəli', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Ləğv et')),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok, style: TextStyle(color: danger ? RC.danger : RC.ink, fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
  return r == true;
}

/// Sync status line for cloud mode.
class SyncNote extends StatelessWidget {
  const SyncNote({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (s.lastSyncError == null && s.pendingWrites == 0) return const SizedBox.shrink();
    return RCard(
      color: RC.tint(RC.event, .35),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        const Icon(Icons.cloud_off_outlined, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            s.lastSyncError ?? '${s.pendingWrites} dəyişiklik göndərilməyi gözləyir',
            style: const TextStyle(fontSize: 13),
          ),
        ),
        TextButton(onPressed: s.sync, child: const Text('Yenilə')),
      ]),
    );
  }
}
