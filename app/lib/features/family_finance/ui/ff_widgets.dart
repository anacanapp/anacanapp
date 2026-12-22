// Ported from: the "Ailə maliyyəsi" v4 prototype (index.v4.html styles: .card .hero .big .h .sec .bar .spon .mod
//              .chip .field .cta .ghost .disc .kpi .result .rl .stack .leg .tx .alert .note .tl ...)
//
// The prototype's building blocks on the app's v4 tokens (V4.*): its CSS variables are the same palette
// (--coral #D93A40 = V4.primary, --soft #F6EFEE = V4.surfaceSoft, --ink2 #735F65 = V4.soft, ...).
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../settings/ui/settings_ui.dart' show cssUpper;
import '../ff_copy.dart';

/// `--ink3`.
const Color kFfInk3 = V4Color(0xFFC9B9BD, Color(0xFF8E7D82));

/// `--lift`.
final List<BoxShadow> kFfLift = [v4Shadow(10, 23, const V4Color(0x1FD93A40, Color(0x59000000)))];

/// `--shadow`.
final List<BoxShadow> kFfShadow = [v4Shadow(6, 15, const V4Color(0x12C4262E, Color(0x40000000)))];

/// The prototype's icon set (`I`), inner SVG markup.
const Map<String, String> kFfIcons = {
  'back': '<path d="M19 12H5M12 19l-7-7 7-7"/>',
  'next': '<path d="M5 12h14M12 5l7 7-7 7"/>',
  'wallet': '<path d="M20 7H5a2 2 0 0 1 0-4h13v4"/><path d="M3 5v14a2 2 0 0 0 2 2h15V7"/><circle cx="16" cy="14" r="1.5"/>',
  'piggy': '<path d="M19 9c1 .6 2 1.6 2 3v2h-2l-1 3h-3v-2H9v2H6l-1-3a6 6 0 0 1 5-9h4a6 6 0 0 1 5 4z"/><path d="M15 9h.01"/>',
  'shield': '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="m9 12 2 2 4-4"/>',
  'store': '<path d="M3 9l1.5-5h15L21 9"/><path d="M4 9v11h16V9"/><path d="M3 9a3 3 0 0 0 6 0 3 3 0 0 0 6 0 3 3 0 0 0 6 0"/><path d="M10 20v-5h4v5"/>',
  'chat': '<path d="M21 12a8 8 0 0 1-11.6 7.1L4 20l1-4.6A8 8 0 1 1 21 12z"/>',
  'card': '<rect x="2" y="5" width="20" height="14" rx="2"/><path d="M2 10h20M6 15h4"/>',
  'check': '<path d="M5 12l5 5 9-10"/>',
  'star': '<path d="M12 3l2.6 5.6 6 .7-4.5 4.1 1.2 6L12 16.5 6.7 19.4l1.2-6L3.4 9.3l6-.7z"/>',
  'clock': '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  'tag': '<path d="M20.6 13.4 13.4 20.6a2 2 0 0 1-2.8 0L3 13V3h10l7.6 7.6a2 2 0 0 1 0 2.8z"/><circle cx="7.5" cy="7.5" r="1"/>',
  'lock': '<rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
  'chart': '<path d="M3 3v18h18"/><path d="M7 15l4-4 3 3 5-6"/>',
  'target': '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1"/>',
  'umbrella': '<path d="M3 12a9 9 0 0 1 18 0z"/><path d="M12 12v7a2 2 0 0 1-4 0"/>',
  'baby': '<circle cx="12" cy="8" r="4"/><path d="M6 21a6 6 0 0 1 12 0"/><path d="M10 8h.01M14 8h.01"/>',
  'calc': '<rect x="5" y="2" width="14" height="20" rx="2"/><path d="M8 6h8M8 11h.01M12 11h.01M16 11h.01M8 15h.01M12 15h.01M16 15h.01M8 19h8"/>',
  'book': '<path d="M4 4h6a3 3 0 0 1 3 3v13a2 2 0 0 0-2-2H4z"/><path d="M20 4h-6a3 3 0 0 0-3 3v13a2 2 0 0 1 2-2h7z"/>',
  'bulb': '<path d="M9 18h6M10 22h4"/><path d="M12 2a7 7 0 0 0-4 12.7V16h8v-1.3A7 7 0 0 0 12 2z"/>',
  'search': '<circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/>',
  'award': '<circle cx="12" cy="9" r="6"/><path d="M8.5 14 7 22l5-3 5 3-1.5-8"/>',
  'info': '<circle cx="12" cy="12" r="9"/><path d="M12 16v-4M12 8h.01"/>',
};

class FfIcon extends StatelessWidget {
  const FfIcon(this.name, {super.key, this.size = 22, this.color = V4.ink, this.stroke = 2});
  final String name;
  final double size;
  final Color color;
  final double stroke;

  @override
  Widget build(BuildContext context) => V4Svg(kFfIcons[name] ?? kFfIcons['info']!, size: size, color: color, strokeWidth: stroke);
}

/// `.ico`: tinted rounded icon box.
class FfIconBox extends StatelessWidget {
  const FfIconBox({super.key, required this.icon, required this.tint, required this.ink, this.size = 48, this.radius = 16, this.iconSize = 22});
  final String icon;
  final Color tint;
  final Color ink;
  final double size;
  final double radius;
  final double iconSize;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(radius)),
        child: FfIcon(icon, size: iconSize, color: ink),
      );
}

/// Text with `**bold**` parts (the prototype's `<b>`).
class FfRich extends StatelessWidget {
  const FfRich(this.text, {super.key, required this.style, this.boldColor, this.textAlign});
  final String text;
  final TextStyle style;
  final Color? boldColor;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final parts = text.split('**');
    return Text.rich(
      TextSpan(children: [
        for (var i = 0; i < parts.length; i++)
          if (parts[i].isNotEmpty)
            TextSpan(text: parts[i], style: i.isOdd ? style.copyWith(fontWeight: FontWeight.w700, color: boldColor ?? style.color) : style),
      ]),
      style: style,
      textAlign: textAlign,
    );
  }
}

/// `.card` (and `.card.hero`).
class FfCard extends StatelessWidget {
  const FfCard({super.key, required this.child, this.hero = false, this.padding = const EdgeInsets.all(20), this.color, this.gradient, this.margin = 16, this.radius = 28});
  final Widget child;
  final bool hero;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Gradient? gradient;
  final double margin;
  final double radius;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: margin),
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            color: gradient == null && !hero ? (color ?? V4.surface) : null,
            gradient: gradient ?? (hero ? V4.linear(135, const [V4.surface, V4.surface, V4.coralTint], const [0, 0.4, 1]) : null),
            borderRadius: BorderRadius.circular(radius),
            boxShadow: hero ? kFfLift : kFfShadow,
          ),
          child: child,
        ),
      );
}

/// `.h`: 34px heading, the second line bold.
class FfHeading extends StatelessWidget {
  const FfHeading(this.light, this.bold, {super.key, this.bottom = 18, this.center = false});
  final String light;
  final String bold;
  final double bottom;
  final bool center;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Semantics(
          header: true,
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '$light\n'),
              TextSpan(text: bold, style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
            textAlign: center ? TextAlign.center : TextAlign.start,
            style: V4.t(34, weight: FontWeight.w500, ls: -0.02, height: 1.05),
          ),
        ),
      );
}

/// `.big`.
TextStyle ffBig({double size = 34, Color? color}) => V4.t(size, weight: FontWeight.w800, ls: -0.02, height: 1.1, color: color);

/// `.muted` / `.small`.
TextStyle ffMuted() => V4.t(14, color: V4.soft, height: 1.45);
TextStyle ffSmall({Color? color, FontWeight weight = FontWeight.w400}) => V4.t(12, color: color ?? V4.soft, weight: weight, height: 1.45);

/// `.sec`: section title + optional link.
class FfSection extends StatelessWidget {
  const FfSection(this.title, {super.key, this.action, this.onAction, this.note, this.top = 22});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final String? note;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Semantics(header: true, child: Text(title, style: V4.t(19, weight: FontWeight.w700, height: 1.25)))),
          if (action != null)
            FfTap(onTap: onAction, child: Text(action!, style: V4.t(13, weight: FontWeight.w700, color: V4.primaryText))),
          if (note != null) Text(note!, style: ffSmall()),
        ]),
      );
}

/// A tappable area with button semantics.
class FfTap extends StatelessWidget {
  const FfTap({super.key, required this.child, this.onTap, this.label});
  final Widget child;
  final VoidCallback? onTap;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: child),
      );
}

/// `.bar` / `.mbar`.
class FfBar extends StatelessWidget {
  const FfBar(this.value, {super.key, this.height = 8, this.color = V4.primary, this.margin = const EdgeInsets.only(top: 12, bottom: 8)});
  final double value;
  final double height;
  final Color color;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: margin,
        child: V4Progress(value: value.isFinite ? value : 0, height: height, track: V4.surfaceSoft, fill: LinearGradient(colors: [color, color])),
      );
}

/// `.spon`: the "Sponsorluq" label (shown only with the sponsor slots on).
class FfSponsorTag extends StatelessWidget {
  const FfSponsorTag({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: V4.amberTint, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const FfIcon('tag', size: 12, color: V4.amberInk, stroke: 2.5),
          const SizedBox(width: 5),
          Text(cssUpper(ffText('ff_sponsor', 'Sponsorluq')), style: V4.t(11, weight: FontWeight.w700, color: V4.amberInk, ls: 0.02, height: 1.2)),
        ]),
      );
}

/// `.chip`.
class FfChip extends StatelessWidget {
  const FfChip({super.key, required this.label, this.selected = false, this.onTap});
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(color: selected ? V4.primary : V4.surfaceSoft, borderRadius: BorderRadius.circular(99)),
            child: Text(label, style: V4.t(13, weight: FontWeight.w600, color: selected ? V4.onPrimary : V4.ink, height: 1.3)),
          ),
        ),
      );
}

/// `.chips`.
class FfChips extends StatelessWidget {
  const FfChips({super.key, required this.children, this.bottom = 12});
  final List<Widget> children;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Wrap(spacing: 8, runSpacing: 8, children: children),
      );
}

/// `.field`: label, soft box with the input and a unit.
class FfField extends StatelessWidget {
  const FfField({
    super.key,
    required this.label,
    required this.controller,
    this.unit,
    this.onChanged,
    this.numeric = true,
    this.hint,
    this.labelWidget,
    this.fieldKey,
    this.integer = false,
  });
  final String label;
  final Widget? labelWidget;
  final TextEditingController controller;
  final String? unit;
  final ValueChanged<String>? onChanged;
  final bool numeric;
  final bool integer;
  final String? hint;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final style = numeric ? V4.t(19, weight: FontWeight.w700, height: 1.3) : V4.t(16, weight: FontWeight.w600, height: 1.3);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        DefaultTextStyle.merge(style: V4.t(13, weight: FontWeight.w600, color: V4.soft, height: 1.3), child: labelWidget ?? Text(label)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: V4.surfaceSoft, borderRadius: BorderRadius.circular(16)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: TextField(
                key: fieldKey,
                controller: controller,
                onChanged: onChanged,
                keyboardType: numeric ? TextInputType.numberWithOptions(decimal: !integer) : TextInputType.text,
                inputFormatters: numeric ? [FilteringTextInputFormatter.allow(RegExp(integer ? r'[0-9]' : r'[0-9.,]'))] : null,
                style: style,
                cursorColor: V4.primary,
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: hint ?? (numeric ? '0' : null),
                  hintStyle: style.copyWith(color: kFfInk3),
                  semanticCounterText: '',
                ),
              ),
            ),
            if (unit != null) ...[const SizedBox(width: 6), Text(unit!, style: V4.t(15, weight: FontWeight.w700, color: V4.soft))],
          ]),
        ),
      ]),
    );
  }
}

/// `.two`: two equal columns.
class FfTwo extends StatelessWidget {
  const FfTwo({super.key, required this.children, this.gap = 10});
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < children.length; i += 2)
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: children[i]),
            SizedBox(width: gap),
            Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox.shrink()),
          ]),
      ]);
}

/// `.cta`.
class FfCta extends StatelessWidget {
  const FfCta({super.key, required this.label, this.onTap, this.buttonKey});
  final String label;
  final VoidCallback? onTap;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: GestureDetector(
          key: buttonKey,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: V4.primary,
              borderRadius: BorderRadius.circular(99),
              boxShadow: [v4Shadow(10, 20, const V4Color(0x66D93A40, Color(0x4DE8484E)))],
            ),
            child: Text(label, textAlign: TextAlign.center, style: V4.t(16, weight: FontWeight.w700, color: V4.onPrimary, height: 1.3)),
          ),
        ),
      );
}

/// `.ghost`.
class FfGhost extends StatelessWidget {
  const FfGhost({super.key, required this.label, this.onTap, this.icon, this.top = 10, this.buttonKey});
  final String label;
  final VoidCallback? onTap;
  final String? icon;
  final double top;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top),
        child: Semantics(
          button: true,
          child: GestureDetector(
            key: buttonKey,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: V4.surface, borderRadius: BorderRadius.circular(99), boxShadow: kFfShadow),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[FfIcon(icon!, size: 18), const SizedBox(width: 6)],
                Flexible(child: Text(label, textAlign: TextAlign.center, style: V4.t(15, weight: FontWeight.w600, height: 1.3))),
              ]),
            ),
          ),
        ),
      );
}

/// `.disc`: the small disclaimer box.
class FfDisclaimer extends StatelessWidget {
  const FfDisclaimer(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: const V4Color(0x8CFFFFFF, Color(0x992A2023)), borderRadius: BorderRadius.circular(16)),
        child: Text(text, style: ffSmall()),
      );
}

/// `.kpi`: 2-column stat boxes.
class FfKpis extends StatelessWidget {
  const FfKpis(this.items, {super.key});
  final List<(String label, Widget value)> items;

  @override
  Widget build(BuildContext context) => FfTwo(children: [
        for (final (label, value) in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: V4.surfaceSoft, borderRadius: BorderRadius.circular(18)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(label, style: ffSmall()),
                DefaultTextStyle.merge(style: V4.t(21, weight: FontWeight.w700, height: 1.3), child: value),
              ]),
            ),
          ),
      ]);
}

/// A plain KPI value.
Widget ffKpiText(String s, {Color? color}) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: color == null ? null : TextStyle(color: color));

/// `.result`.
class FfResult extends StatelessWidget {
  const FfResult({super.key, required this.child, this.resultKey});
  final Widget child;
  final Key? resultKey;

  @override
  Widget build(BuildContext context) => Container(
        key: resultKey,
        width: double.infinity,
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: V4.coralTint, borderRadius: BorderRadius.circular(20)),
        child: child,
      );
}

/// `.rl`: label / value row of a result box.
class FfResultRow extends StatelessWidget {
  const FfResultRow(this.label, this.value, {super.key, this.valueColor, this.last = false});
  final String label;
  final String value;
  final Color? valueColor;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
            border: last ? null : const Border(bottom: BorderSide(color: V4Color(0x1FC4262E, Color(0x14FFFFFF))))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(label, style: V4.t(14, height: 1.45))),
          const SizedBox(width: 10),
          Text(value, style: V4.t(14, weight: FontWeight.w700, color: valueColor, height: 1.45)),
        ]),
      );
}

/// A list of [FfResultRow]s (the last one without a rule).
Widget ffResultRows(List<(String, String, Color?)> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      for (final (i, r) in rows.indexed) FfResultRow(r.$1, r.$2, valueColor: r.$3, last: i == rows.length - 1),
    ]);

/// `.stack`: a 14px stacked bar of shares (0..1).
class FfStackBar extends StatelessWidget {
  const FfStackBar(this.parts, {super.key});
  final List<(double share, Color color)> parts;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Container(
            height: 14,
            color: V4.surface,
            child: LayoutBuilder(builder: (context, c) {
              var left = c.maxWidth;
              return Row(children: [
                for (final (share, color) in parts)
                  () {
                    final w = (c.maxWidth * (share.isFinite ? share.clamp(0.0, 1.0) : 0)).clamp(0.0, left);
                    left -= w;
                    return Container(width: w, color: color);
                  }(),
              ]);
            }),
          ),
        ),
      );
}

/// `.leg`: two-column legend.
class FfLegend extends StatelessWidget {
  const FfLegend(this.items, {super.key});
  final List<(Color, String)> items;

  @override
  Widget build(BuildContext context) => Wrap(runSpacing: 6, children: [
        for (final (color, label) in items)
          FractionallySizedBox(
            widthFactor: 0.5,
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 6),
              Expanded(child: Text(label, style: ffSmall())),
            ]),
          ),
      ]);
}

/// The 10px colour square of a category.
class FfDot extends StatelessWidget {
  const FfDot(this.color, {super.key});
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)));
}

/// `.alert` (amber; `ok` = green).
class FfAlert extends StatelessWidget {
  const FfAlert({super.key, required this.text, this.icon = 'info', this.ok = false});
  final String text;
  final String icon;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final fg = ok ? V4.greenInk : V4.amberInk;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: ok ? V4.greenTint : V4.amberTint, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: FfIcon(icon, size: 16, color: fg)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: V4.t(12.5, weight: FontWeight.w600, color: fg, height: 1.45))),
      ]),
    );
  }
}

/// `.tl`: a calculator tile.
class FfTile extends StatelessWidget {
  const FfTile({super.key, required this.icon, required this.tint, required this.ink, required this.label, this.onTap, this.width});
  final String icon;
  final Color tint;
  final Color ink;
  final String label;
  final VoidCallback? onTap;
  final double? width;

  @override
  Widget build(BuildContext context) => FfTap(
        onTap: onTap,
        child: Container(
          width: width,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: V4.surface, borderRadius: BorderRadius.circular(22), boxShadow: kFfShadow),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            FfIconBox(icon: icon, tint: tint, ink: ink, size: 40, radius: 13, iconSize: 20),
            const SizedBox(height: 10),
            Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: V4.t(14, weight: FontWeight.w700, height: 1.2)),
          ]),
        ),
      );
}

/// `.tgrid`: two-column grid.
class FfGrid extends StatelessWidget {
  const FfGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < children.length; i += 2)
          Padding(
            padding: EdgeInsets.only(bottom: i + 2 < children.length ? 10 : 0),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: children[i]),
                const SizedBox(width: 10),
                Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox.shrink()),
              ]),
            ),
          ),
      ]);
}

/// `.badge`.
class FfBadge extends StatelessWidget {
  const FfBadge({super.key, required this.icon, required this.label, this.bg = V4.amberTint, this.fg = V4.amberInk});
  final String icon;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          FfIcon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(label, style: V4.t(13, weight: FontWeight.w700, color: fg, height: 1.2)),
        ]),
      );
}

/// Row with a bottom rule (`.tx`, `.lesson`, `.gl`, `.yn`, `.ck`).
class FfRuled extends StatelessWidget {
  const FfRuled({super.key, required this.child, this.last = false, this.padding = const EdgeInsets.symmetric(vertical: 12)});
  final Widget child;
  final bool last;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: V4.line))),
        child: child,
      );
}

/// Rows with rules between them (none after the last).
List<Widget> ffRuledRows(List<Widget> rows, {EdgeInsetsGeometry padding = const EdgeInsets.symmetric(vertical: 12)}) => [
      for (final (i, r) in rows.indexed) FfRuled(last: i == rows.length - 1, padding: padding, child: r),
    ];

/// `.del`: the small round × button.
class FfDeleteButton extends StatelessWidget {
  const FfDeleteButton({super.key, required this.onTap, required this.label});
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) => FfTap(
        onTap: onTap,
        label: label,
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: V4.surfaceSoft, shape: BoxShape.circle),
          child: ExcludeSemantics(child: Text('×', style: V4.t(17, color: V4.soft, height: 1))),
        ),
      );
}
