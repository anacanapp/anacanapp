// v4 "Yeni Dizayn" building blocks of the Baby tracker (artboards Gundelik.dc.html and QeydElave.dc.html).
// Every size / colour is copied from the artboards' inline styles. Shared kit lives in lib/design/widgets/v4.dart;
// these are the tracker-specific pieces (week strip, summary columns, timeline cards, form fields, bars).
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialType, TextField, InputDecoration, InputBorder;

import '../../../design/design.dart';

/// Colours used only by these artboards.
abstract final class BtV4 {
  static const Color dk = V4Auto(0xFFD93A40);
  static const Color ink2 = V4Auto(0xFF1C1719);
  static const Color body = V4Auto(0xFF4A3F43);
  static const Color soft = V4Auto(0xFF735F65);
  static const Color soft2 = V4Auto(0xFF6B5D61);
  static const Color faint = V4Auto(0xFF9C8D91);
  static const Color divider = V4Auto(0xFFEFE5E6);
  static const Color pastDay = V4Auto(0xFFF6EFEE);
  static const Color white80 = V4Auto(0xCCFFFFFF);
  static const Color white75 = V4Auto(0xBFFFFFFF);
  static const Color placeholder = V4Auto(0xFF8A7B80);

  /// Summary card: `linear-gradient(150deg, #FFFFFF 0%, #FFE6E6 55%, #F9C4C7 100%)`.
  static final LinearGradient summaryGradient =
      V4.linear(150, const [V4.surface, V4Auto(0xFFFFE6E6), V4Auto(0xFFF9C4C7)], const [0, 0.55, 1]);

  /// `0 6px 18px rgba(196,38,46,0.06)`.
  static final List<BoxShadow> entryShadow = [v4Shadow(6, 18, const V4Auto(0x0FC4262E))];

  /// `0 12px 28px rgba(217,58,64,0.35)`.
  static final List<BoxShadow> ctaShadow = [v4Shadow(12, 28, const V4Auto(0x59D93A40))];

  /// Tag colours per log type (`tagStyle`).
  static const Map<String, (Color, Color)> tag = {
    'sleep': (V4Auto(0xFFEDE6FB), V4Auto(0xFF4B3290)),
    'feeding': (V4Auto(0xFFFFE7E1), V4Auto(0xFF9E2B2E)),
    'diaper': (V4Auto(0xFFFFF0DC), V4Auto(0xFF7A4700)),
  };

  static const String icBack = '<path d="M19 12H5M12 19l-7-7 7-7"/>';
  static const String icPlus = '<path d="M12 5v14M5 12h14"/>';
  static const String icDoc = '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6M8 13h8M8 17h5"/>';
  static const String icSpark = '<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z"/>';
  static const String icClose = '<path d="M18 6L6 18M6 6l12 12"/>';
  static const String icCheck = '<path d="M5 12l5 5L20 7"/>';
  static const String icCalendar = '<rect x="3" y="4" width="18" height="18" rx="2"/><path d="M16 2v4M8 2v4M3 10h18"/>';
  static const String icClock = '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>';
  static const String icMoon = '<path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9z"/>';
  static const String icRefresh = '<path d="M21 12a9 9 0 1 1-3-6.7L21 8"/><path d="M21 3v5h-5"/>';
}

/// Pressable with button semantics.
class BtTap extends StatelessWidget {
  const BtTap({super.key, required this.child, this.onTap, this.label, this.selected, this.enabled = true});
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final bool? selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        selected: selected,
        enabled: enabled && onTap != null,
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: enabled ? onTap : null, child: child),
      );
}

/// 48px header circle (`.ic` stroke 1.8, 20px icon).
class BtCircle extends StatelessWidget {
  const BtCircle({super.key, required this.svg, required this.label, this.onTap, this.bg = V4.white, this.fg = BtV4.ink2});
  final String svg;
  final String label;
  final VoidCallback? onTap;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => BtTap(
        label: label,
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: V4Svg(svg, size: 20, color: fg, strokeWidth: 1.8),
        ),
      );
}

/// Day / week toggle: 48 high, padding 4, radius 24, white 80 %.
class BtViewToggle extends StatelessWidget {
  const BtViewToggle({super.key, required this.items, required this.selected, required this.onChanged});
  final List<({String id, String label})> items;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: BtV4.white80, borderRadius: BorderRadius.circular(24)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            BtTap(
              key: ValueKey('bt-view-${items[i].id}'),
              selected: items[i].id == selected,
              onTap: () => onChanged(items[i].id),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: items[i].id == selected ? BtV4.dk : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(items[i].label,
                    style: V4.t(13, weight: FontWeight.w600, color: items[i].id == selected ? V4.onPrimary : BtV4.ink2, height: 1.2)),
              ),
            ),
          ],
        ]),
      );
}

/// One week-strip day (78 high, radius 24, white 75 %; 30px number circle).
class BtWeekDay extends StatelessWidget {
  const BtWeekDay({super.key, required this.weekday, required this.day, required this.selected, required this.future, this.onTap, this.label});
  final String weekday;
  final int day;
  final bool selected;
  final bool future;
  final VoidCallback? onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? BtV4.dk : (future ? const Color(0x00000000) : BtV4.pastDay);
    final fg = selected ? V4.onPrimary : (future ? BtV4.faint : BtV4.ink2);
    return BtTap(
      label: label,
      selected: selected,
      enabled: !future,
      onTap: onTap,
      child: Container(
        height: 78,
        decoration: BoxDecoration(color: BtV4.white75, borderRadius: BorderRadius.circular(24)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(weekday, maxLines: 1, overflow: TextOverflow.clip, softWrap: false, style: V4.t(11, color: BtV4.body, height: 1.26)),
          const SizedBox(height: 6),
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: Text('$day', style: V4.t(12, weight: FontWeight.w600, color: fg, height: 1)),
          ),
        ]),
      ),
    );
  }
}

/// Summary card shell (gradient, radius 28, padding 20, hero shadow, gap 16).
class BtSummaryCard extends StatelessWidget {
  const BtSummaryCard({super.key, required this.title, required this.trailing, required this.columns});
  final String title;
  final String trailing;
  final List<Widget> columns;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(gradient: BtV4.summaryGradient, borderRadius: BorderRadius.circular(28), boxShadow: V4.heroShadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(title, style: V4.t(16, weight: FontWeight.w500, height: 1.26))),
            const SizedBox(width: 8),
            Text(trailing, style: V4.t(12, color: BtV4.soft, height: 1.26)),
          ]),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < columns.length; i++) ...[if (i > 0) const SizedBox(width: 14), Expanded(child: columns[i])],
          ]),
        ]),
      );
}

/// One summary column: label, value, 6px bar, caption (gap 8).
class BtSummaryStat extends StatelessWidget {
  const BtSummaryStat({super.key, required this.label, required this.value, required this.fraction, required this.color, required this.caption});
  final String label;
  final String value;
  final double fraction;
  final Color color;
  final String caption;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: V4.t(12, color: BtV4.soft, height: 1.26)),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(value, maxLines: 1, style: V4.t(22, weight: FontWeight.w600, ls: -0.02, height: 1.26)),
        ),
        const SizedBox(height: 8),
        Container(
          height: 6,
          decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(3)),
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            widthFactor: fraction.clamp(0.0, 1.0),
            child: Container(height: 6, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          ),
        ),
        const SizedBox(height: 8),
        Text(caption, maxLines: 2, overflow: TextOverflow.ellipsis, style: V4.t(11, color: BtV4.soft, height: 1.26)),
      ]);
}

/// Weekly average column (label, 24px value, coloured delta; gap 4).
class BtWeekStat extends StatelessWidget {
  const BtWeekStat({super.key, required this.label, required this.value, required this.delta, required this.deltaColor});
  final String label;
  final String value;
  final String delta;
  final Color deltaColor;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: V4.t(12, color: BtV4.soft, height: 1.26)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(value, maxLines: 1, style: V4.t(24, weight: FontWeight.w600, height: 1.26)),
        ),
        const SizedBox(height: 4),
        Text(delta, style: V4.t(11, color: deltaColor, height: 1.26)),
      ]);
}

/// Filter / metric chip: 44 high, padding 0 18, radius 22, 14px w500.
class BtFilterChip extends StatelessWidget {
  const BtFilterChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => BtTap(
        selected: selected,
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: selected ? BtV4.dk : V4.white, borderRadius: BorderRadius.circular(22)),
          child: Text(label, style: V4.t(14, weight: FontWeight.w500, color: selected ? V4.onPrimary : BtV4.ink2, height: 1.2)),
        ),
      );
}

/// Timeline row (white, radius 24, padding 14 16, gap 14). [trailing] is the tag (or the armed delete pill).
class BtEntryCard extends StatelessWidget {
  const BtEntryCard({super.key, required this.time, required this.part, required this.title, required this.detail, required this.trailing, this.onTap});
  final String time;
  final String part;
  final String title;
  final String detail;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: BtV4.entryShadow),
          child: IntrinsicHeight(
            child: Row(children: [
              SizedBox(
                width: 46,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(time,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: V4.t(16, weight: FontWeight.w600, height: 1.26).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                  Text(part, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: V4.t(11, color: BtV4.soft2, height: 1.26)),
                ]),
              ),
              const SizedBox(width: 14),
              Container(width: 1, color: BtV4.divider),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(14, weight: FontWeight.w600, height: 1.26)),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: V4.t(12, color: BtV4.soft2, height: 1.26)),
                  ],
                ]),
              ),
              const SizedBox(width: 14),
              Center(child: trailing),
            ]),
          ),
        ),
      );
}

/// Small pill (tag 28 high / badge 24 high), 11px w600.
class BtPill extends StatelessWidget {
  const BtPill({super.key, required this.label, required this.bg, required this.fg, this.height = 28, this.leading});
  final String label;
  final Color bg;
  final Color fg;
  final double height;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(height / 2)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (leading != null) ...[leading!, const SizedBox(width: 4)],
          Text(label, style: V4.t(11, weight: FontWeight.w600, color: fg, height: 1.2)),
        ]),
      );
}

/// Section header row inside the 20px gutter: 15px w600 + optional 13px soft count.
class BtHeaderRow extends StatelessWidget {
  const BtHeaderRow({super.key, required this.title, this.trailing, this.margin = const EdgeInsets.fromLTRB(20, 18, 20, 0)});
  final String title;
  final String? trailing;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: margin,
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(title, style: V4.t(15, weight: FontWeight.w600, height: 1.26)))),
          if (trailing != null) Text(trailing!, style: V4.t(13, color: BtV4.soft2, height: 1.26)),
        ]),
      );
}

/// Primary 60px pill (`Ətraflı qeyd əlavə et`, `Yadda saxla`).
class BtPrimaryButton extends StatelessWidget {
  const BtPrimaryButton({super.key, required this.label, this.onTap, this.icon, this.busy = false});
  final String label;
  final VoidCallback? onTap;
  final String? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) => BtTap(
        onTap: busy ? null : onTap,
        child: Opacity(
          opacity: busy ? 0.7 : 1,
          child: Container(
            height: 60,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: BtV4.dk, borderRadius: BorderRadius.circular(30), boxShadow: BtV4.ctaShadow),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[V4Svg(icon!, size: 18, color: V4.onPrimary, strokeWidth: 1.8), const SizedBox(width: 8)],
              Flexible(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(16, weight: FontWeight.w600, color: V4.onPrimary, height: 1.2)),
              ),
            ]),
          ),
        ),
      );
}

/// Bars of a week / period chart: value labels over bars of [maxHeight], day labels in a separate row.
class BtV4Bars extends StatelessWidget {
  const BtV4Bars({
    super.key,
    required this.values,
    required this.labels,
    required this.format,
    required this.colors,
    required this.labelColors,
    required this.semanticLabel,
    this.height = 200,
    this.maxHeight = 160,
    this.gap = 10,
    this.radius = 12,
  });
  final List<num> values;
  final List<String> labels;
  final String Function(num v) format;
  final List<Color> colors;
  final List<Color> labelColors;
  final String semanticLabel;
  final double height;
  final double maxHeight;
  final double gap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final max = values.fold<num>(0, (m, v) => v > m ? v : m);
    final dense = values.length > 10;
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Container(
          height: height,
          padding: const EdgeInsets.only(bottom: 2),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: BtV4.divider))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < values.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (!dense || values[i] != 0)
                    Text(format(values[i]),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        style: V4.t(dense ? 9 : 11, weight: FontWeight.w600, color: labelColors[i], height: 1.26)),
                  const SizedBox(height: 6),
                  Container(
                    height: max <= 0 ? 0 : (values[i] / max * maxHeight).roundToDouble(),
                    decoration: BoxDecoration(color: colors[i], borderRadius: BorderRadius.circular(radius)),
                  ),
                ]),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 14),
        Row(children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(
              child: Text(labels[i],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: V4.t(dense ? 9 : 11, color: BtV4.soft2, height: 1.26)),
            ),
          ],
        ]),
      ]),
    );
  }
}

/// Label/value rows on a white card (period totals).
class BtV4Rows extends StatelessWidget {
  const BtV4Rows({super.key, required this.rows});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < rows.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(border: i < rows.length - 1 ? const Border(bottom: BorderSide(color: BtV4.divider)) : null),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(rows[i].$1, style: V4.t(13, color: BtV4.soft2, height: 1.4))),
              const SizedBox(width: 12),
              Flexible(
                child: Text(rows[i].$2,
                    textAlign: TextAlign.end,
                    style: V4.t(13, weight: FontWeight.w600, height: 1.4).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ]),
          ),
      ]);
}

// ── QeydElave form fields ──

/// Field label (14px w500).
class BtFieldLabel extends StatelessWidget {
  const BtFieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: V4.t(14, weight: FontWeight.w500, color: BtV4.ink2, height: 1.26));
}

/// Category button (grid of 3, 48 high, radius 24, 14px w600; selected dk/white, else white/dk).
class BtCategoryButton extends StatelessWidget {
  const BtCategoryButton({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => BtTap(
        selected: selected,
        onTap: onTap,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: selected ? BtV4.dk : V4.white, borderRadius: BorderRadius.circular(24)),
          child: Text(label, style: V4.t(14, weight: FontWeight.w600, color: selected ? V4.onPrimary : BtV4.dk, height: 1.2)),
        ),
      );
}

/// Option chip (44 high, padding 0 16, radius 22, 1.5px border, 13px w600).
class BtOptionChip extends StatelessWidget {
  const BtOptionChip({super.key, required this.label, required this.selected, required this.onTap, required this.bg, required this.fg, required this.border});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color bg;
  final Color fg;
  final Color border;

  /// Feed-type style: selected #FFE7E1 / #9E2B2E / #FF5A5F, else white / dk / white.
  factory BtOptionChip.feed({Key? key, required String label, required bool selected, required VoidCallback onTap}) => BtOptionChip(
        key: key,
        label: label,
        selected: selected,
        onTap: onTap,
        bg: selected ? V4.coralTint : V4.white,
        fg: selected ? V4.deep : BtV4.dk,
        border: selected ? V4.heart : V4.white,
      );

  /// Sleep-type style: selected dk / white, else white / ink.
  factory BtOptionChip.solid({Key? key, required String label, required bool selected, required VoidCallback onTap}) => BtOptionChip(
        key: key,
        label: label,
        selected: selected,
        onTap: onTap,
        bg: selected ? BtV4.dk : V4.white,
        fg: selected ? V4.onPrimary : BtV4.ink2,
        border: selected ? BtV4.dk : V4.white,
      );

  @override
  Widget build(BuildContext context) => BtTap(
        selected: selected,
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22), border: Border.all(color: border, width: 1.5)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [Text(label, style: V4.t(13, weight: FontWeight.w600, color: fg, height: 1.2))]),
        ),
      );
}

/// White pill text field (56 high / radius 28 / padding 0 20 / 15px) or a multi-line box (radius 24, padding 16 20, 14px).
class BtTextField extends StatelessWidget {
  const BtTextField({
    super.key,
    required this.controller,
    required this.placeholder,
    required this.label,
    this.multiline = false,
    this.decimal = false,
    this.maxLength,
    this.onSubmitted,
  });
  final TextEditingController controller;
  final String placeholder;
  final String label;
  final bool multiline;
  final bool decimal;
  final int? maxLength;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final style = V4.t(multiline ? 14 : 15, color: BtV4.ink2, height: multiline ? 1.26 : 1.4);
    return Semantics(
      label: label,
      textField: true,
      child: Container(
        height: multiline ? null : 56,
        constraints: multiline ? const BoxConstraints(minHeight: 86) : null,
        padding: multiline ? const EdgeInsets.symmetric(horizontal: 20, vertical: 16) : const EdgeInsets.symmetric(horizontal: 20),
        alignment: multiline ? AlignmentDirectional.topStart : AlignmentDirectional.centerStart,
        decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(multiline ? 24 : 28)),
        child: Material(
          type: MaterialType.transparency,
          child: TextField(
            controller: controller,
            minLines: multiline ? 3 : 1,
            maxLines: multiline ? 5 : 1,
            onSubmitted: (_) => onSubmitted?.call(),
            textInputAction: multiline ? TextInputAction.newline : TextInputAction.done,
            keyboardType: multiline
                ? TextInputType.multiline
                : decimal
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : TextInputType.text,
            inputFormatters: [if (maxLength != null) LengthLimitingTextInputFormatter(maxLength)],
            style: style,
            cursorColor: BtV4.dk,
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              hintText: placeholder,
              hintMaxLines: multiline ? 3 : 1,
              hintStyle: style.copyWith(color: BtV4.placeholder),
            ),
          ),
        ),
      ),
    );
  }
}

/// Date / time pill (56 high, radius 28, padding 0 18, icon + 14px #4A3F43).
class BtPickerPill extends StatelessWidget {
  const BtPickerPill({super.key, required this.svg, required this.text, required this.onTap, required this.label});
  final String svg;
  final String text;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) => BtTap(
        label: label,
        onTap: onTap,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(28)),
          child: Row(children: [
            V4Svg(svg, size: 18, color: BtV4.body, strokeWidth: 1.8),
            const SizedBox(width: 10),
            Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(14, color: BtV4.body, height: 1.2))),
          ]),
        ),
      );
}
