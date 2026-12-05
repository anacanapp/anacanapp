// Ported from: src/styles/babycare.css (.bt-stat, .bt-stat-value, .bt-tabs, .bt-periods, .bt-stack, .bt-card,
//              .bt-card-title, .bt-row, .bt-two, .bt-three, .bt-breast, .bt-diaper, .bt-inline, .bt-input, .bt-sleep,
//              .bt-sleep-clock, .bt-bars, .bt-bar, .bt-history, .bt-hrow, .bt-hscroll, .bt-entries, .bt-del),
//              src/styles/anacan-design.css (.a3-chips, .a3-chip-btn(.on), .a3-seg, .a3-ico-sq.sm),
//              src/components/tools/BabyTracker.tsx (StatTile, Row, Card, Bars, History, Entries, BreastButton)
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialType, TextField, InputDecoration, InputBorder;

import '../../../design/design.dart';

const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

/// `.a3-chips` (horizontal scroll, gap 8, bleeding into the 16px gutter) with `.a3-chip-btn` children.
class A3Chips extends StatelessWidget {
  const A3Chips({super.key, required this.children, this.marginTop = 12, this.height = 36});
  final List<Widget> children;
  final double marginTop;

  /// Chip height (`.a3-chip-btn` 36; the row adds its 2px vertical padding).
  final double height;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: marginTop),
        // `margin: 0 -16px; padding: 2px 16px`: the row scrolls into the page gutter, content stays aligned.
        child: LayoutBuilder(
          builder: (context, c) => SizedBox(
            height: height + 4,
            child: OverflowBox(
            alignment: Alignment.center,
            minWidth: c.maxWidth + 32,
            maxWidth: c.maxWidth + 32,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: Row(children: [for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 8), children[i]]]),
            ),
          ),
          ),
        ),
      );
}

/// `.a3-chip-btn` (height 36, padding 0 16, 14/600) / `.on` (ink background, bg text). [small]: `sfg-small`.
class A3ChipButton extends StatelessWidget {
  const A3ChipButton({super.key, required this.label, required this.on, required this.onTap, this.height = 36, this.padding = 16, this.fontSize = 14, this.semanticsRadio = false});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final double height;
  final double padding;
  final double fontSize;
  final bool semanticsRadio;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Semantics(
      button: true,
      selected: on,
      checked: semanticsRadio ? on : null,
      child: PressScale.css(
        scale: 0.96,
        duration: ADurations.press,
        curve: ACurves.ease,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: ACurves.cssEase,
          height: height,
          padding: EdgeInsets.symmetric(horizontal: padding),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? a.ink : a.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? a.ink : a.line),
          ),
          child: Text(label, maxLines: 1, style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600, height: 1.2, color: on ? a.bg : a.inkSoft)),
        ),
      ),
    );
  }
}

/// `.a3-seg` with icon + label buttons (`.bt-tabs button { gap: 6px }`).
class BtSeg<T> extends StatelessWidget {
  const BtSeg({super.key, required this.items, required this.selected, required this.onChanged});
  final List<({T value, String label, AIconData icon})> items;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final x = context.aText;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: a.surfaceSoft, borderRadius: BorderRadius.circular(999)),
      child: Row(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          Expanded(
            child: Semantics(
              selected: items[i].value == selected,
              button: true,
              child: GestureDetector(
                key: ValueKey('bt-tab-${items[i].value}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(items[i].value),
                child: AnimatedContainer(
                  duration: animationsDisabled(context) ? Duration.zero : ADurations.press,
                  curve: ACurves.cssEase,
                  constraints: const BoxConstraints(minHeight: 34),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: items[i].value == selected ? a.surface : const Color(0x00000000),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: items[i].value == selected ? a.cardShadow : const [],
                  ),
                  child: Builder(builder: (context) {
                    final on = items[i].value == selected;
                    final color = on ? a.ink : a.inkSoft;
                    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      AIcon(items[i].icon, size: 15, color: color),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(items[i].label,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: x.a3Seg.copyWith(color: color, fontWeight: on ? FontWeight.w600 : FontWeight.w500)),
                      ),
                    ]);
                  }),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// `StatTile`: `.a3-card.a3-pad.bt-stat` (padding 12, gap 4).
class BtStatTile extends StatelessWidget {
  const BtStatTile({super.key, required this.icon, required this.tint, required this.label, required this.value, this.sub});
  final AIconData icon;
  final ATint tint;
  final String label;
  final String value;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final x = context.aText;
    final (bg, fg) = tint.of(a);
    return ACard(
      variant: ACardVariant.a3,
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        AListIcon(small: true, background: bg, foreground: fg, child: AIcon(icon, size: 16, color: fg)),
        const SizedBox(height: 4),
        Text(label, style: x.a3Meta),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: em(-0.02, 19), color: a.ink, height: 1.5, fontFeatures: _tabular)),
        ),
        if (sub != null) ...[const SizedBox(height: 4), Text(sub!, style: x.a3Meta)],
      ]),
    );
  }
}

/// `Card`: `.a3-card.a3-pad.bt-card` with `.bt-card-title`.
class BtCard extends StatelessWidget {
  const BtCard({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => ACard(
        variant: ACardVariant.a3,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: em(-0.01, 16), color: context.a.ink, height: 1.5)),
          const SizedBox(height: 10),
          child,
        ]),
      );
}

/// `.bt-row` list (border between rows, none after the last).
class BtRows extends StatelessWidget {
  const BtRows({super.key, required this.rows});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < rows.length; i++)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(border: i < rows.length - 1 ? Border(bottom: BorderSide(color: a.line)) : null),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text(rows[i].$1, style: TextStyle(fontSize: 14, color: a.inkSoft, height: 1.5))),
            const SizedBox(width: 12),
            Flexible(
              child: Text(rows[i].$2,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: a.ink, height: 1.5, fontFeatures: _tabular)),
            ),
          ]),
        ),
    ]);
  }
}

/// `.bt-input` (min-height 44, radius 14, surface-soft, inset 1px line; focus 2px coral).
class BtInput extends StatefulWidget {
  const BtInput({super.key, required this.controller, required this.placeholder, this.decimal = false, this.maxLength, this.onSubmitted, this.onChanged});
  final TextEditingController controller;
  final String placeholder;
  final bool decimal;
  final int? maxLength;
  final VoidCallback? onSubmitted;
  final ValueChanged<String>? onChanged;

  @override
  State<BtInput> createState() => _BtInputState();
}

class _BtInputState extends State<BtInput> {
  final _focus = FocusNode();
  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final style = TextStyle(fontSize: 16, color: a.ink, height: 1.5);
    return Semantics(
      label: widget.placeholder,
      textField: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        alignment: AlignmentDirectional.centerStart,
        decoration: BoxDecoration(
          color: a.surfaceSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _focus.hasFocus ? a.coralStrong : a.line, width: _focus.hasFocus ? 2 : 1),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            onChanged: widget.onChanged,
            onSubmitted: (_) => widget.onSubmitted?.call(),
            keyboardType: widget.decimal ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
            inputFormatters: [if (widget.maxLength != null) LengthLimitingTextInputFormatter(widget.maxLength)],
            style: style,
            cursorColor: a.coralStrong,
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              hintText: widget.placeholder,
              hintStyle: style.copyWith(color: a.inkFaint),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.bt-breast` / `.bt-diaper` pressable tile (min-height 64, radius 18, scale 0.97 on press).
class BtTile extends StatelessWidget {
  const BtTile({super.key, required this.children, required this.onTap, required this.background, required this.foreground, this.shadow, this.selected});
  final List<Widget> children;
  final VoidCallback? onTap;
  final Color background;
  final Color foreground;
  final List<BoxShadow>? shadow;
  final bool? selected;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        toggled: selected,
        child: PressScale.css(
          scale: 0.97,
          duration: ADurations.press,
          curve: ACurves.ease,
          enabled: onTap != null,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(18), boxShadow: shadow),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: foreground, height: 1.5),
              textAlign: TextAlign.center,
              child: Opacity(
                opacity: onTap == null ? 0.6 : 1,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 2), children[i]],
                ]),
              ),
            ),
          ),
        ),
      );
}

/// v4 pill button: solid #D93A40 (or [background]) with white 15px w600 text, height 52 (radius 26); [soft] is the
/// #FFE7E1 / #C4262E 13px w600 pill (height 44). Disabled: the same colours at opacity .45.
class ACtaButton extends StatelessWidget {
  const ACtaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.background,
    this.foreground = const Color(0xFFFFFFFF),
    this.height,
    this.soft = false,
    this.block = true,
  });
  final String label;
  final VoidCallback? onPressed;
  final AIconData? icon;
  final Color? background;
  final Color foreground;
  final double? height;

  /// Soft pill (coral tint / coral text) instead of the solid one.
  final bool soft;
  final bool block;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final bg = background ?? (soft ? a.coralSoft : a.coral);
    final fg = soft ? a.coralText : foreground;
    final h = height ?? (soft ? 44.0 : 52.0);
    final body = Container(
      height: h,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(h / 2)),
      child: Row(mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        if (icon != null) ...[AIcon(icon!, size: 17, strokeWidth: 2, color: fg), const SizedBox(width: 8)],
        Flexible(
          child: Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: V4.t(soft ? 13 : 15, weight: FontWeight.w600, color: fg, height: 1.2)),
        ),
      ]),
    );
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onPressed, child: onPressed == null ? Opacity(opacity: 0.45, child: body) : body),
    );
  }
}

/// v4 status pill (height ~24, radius 999, tint bg + tint ink 11.5px w600).
class ARankTag extends StatelessWidget {
  const ARankTag({super.key, required this.text, required this.background, required this.color, this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4)});
  final String text;
  final Color background;
  final Color color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: V4.t(11.5, weight: FontWeight.w600, color: color, height: 1.4)),
      );
}

/// `.a-list-title` / `.a-list-sub` with the CSS margins (`margin: 2px 0 0` on the sub).
TextStyle aListTitle(BuildContext context) => context.aText.aListTitle;
TextStyle aListSub(BuildContext context) => context.aText.aListSub;

/// `Bars`: `.bt-bars` (120 high, equal columns, gap 4); the last bar is `.now`.
class BtBars extends StatelessWidget {
  const BtBars({super.key, required this.values, required this.labels, required this.format, required this.label});
  final List<num> values;
  final List<String> labels;
  final String Function(num v) format;
  final String label;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final max = values.fold<num>(1, (m, v) => v > m ? v : m);
    final last = values.length - 1;
    final small = TextStyle(fontSize: 9.5, color: a.inkSoft, height: 1.2, fontFeatures: _tabular);
    return Semantics(
      label: label,
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        height: 120,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 12),
                  child: Text(values[i] != 0 ? format(values[i]) : '', maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: small),
                ),
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 28),
                  child: Container(
                    height: (values[i] / max * 72).round().clamp(4, 1 << 30).toDouble(),
                    decoration: BoxDecoration(color: i == last ? a.coralStrong : a.surfaceSoft, borderRadius: BorderRadius.circular(6)),
                  ),
                ),
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 12),
                  child: Text(labels[i], maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: small),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}


// ── v4 helpers shared by the baby tools (token colours, so they also read in dark mode) ──

/// v4 text styles in theme colours: card title 17 w600, row title 15 w600, sub 13 soft, body 14, label 12 w600.
abstract final class BtV4Text {
  static TextStyle cardTitle(BuildContext c, {double size = 17}) =>
      V4.t(size, weight: FontWeight.w600, ls: -0.01, color: c.a.ink, height: 1.3);
  static TextStyle title(BuildContext c, {double size = 15}) => V4.t(size, weight: FontWeight.w600, color: c.a.ink, height: 1.3);
  static TextStyle sub(BuildContext c, {double size = 13}) => V4.t(size, color: c.a.inkSoft, height: 1.4);
  static TextStyle body(BuildContext c, {double size = 14}) => V4.t(size, color: c.a.bodyText, height: 1.5);
  static TextStyle label(BuildContext c, {double size = 12, Color? color}) =>
      V4.t(size, weight: FontWeight.w600, color: color ?? c.a.inkSoft, height: 1.3);
  static TextStyle number(BuildContext c, {double size = 24, Color? color}) =>
      V4.t(size, weight: FontWeight.w700, ls: -0.02, color: color ?? c.a.ink, height: 1.15, );
  static TextStyle section(BuildContext c, {double size = 18}) =>
      V4.t(size, weight: FontWeight.w600, ls: -0.01, color: c.a.onBg, height: 1.25);
}

/// v4 segmented tabs: height 52, padding 4, radius 26, translucent white; the active segment is white with
/// #C4262E text, the others transparent with soft text, 14px w600. [keys] go on the tappable segments.
class BtV4Seg extends StatelessWidget {
  const BtV4Seg({super.key, required this.labels, required this.selected, required this.onSelect, this.keys, this.icons, this.height = 52, this.fontSize = 14});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final List<Key?>? keys;
  final List<AIconData?>? icons;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: a.surface.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(height / 2)),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Semantics(
              button: true,
              selected: i == selected,
              child: GestureDetector(
                key: keys != null && i < keys!.length ? keys![i] : null,
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(i),
                child: AnimatedContainer(
                  duration: animationsDisabled(context) ? Duration.zero : const Duration(milliseconds: 180),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: i == selected ? a.surface : a.surface.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular((height - 8) / 2),
                    boxShadow: i == selected ? a.cardShadow : const [],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (icons != null && i < icons!.length && icons![i] != null) ...[
                      AIcon(icons![i]!, size: 16, color: i == selected ? a.coralText : a.inkSoft),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: V4.t(fontSize, weight: FontWeight.w600, color: i == selected ? a.coralText : a.inkSoft, height: 1.2)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// v4 stat tile: radius 22, tint background, 20px icon in the tint ink, 24px w700 number, 12px w600 label.
class BtV4Stat extends StatelessWidget {
  const BtV4Stat({super.key, required this.tint, required this.ink, required this.value, required this.label, this.icon, this.emoji, this.extra, this.valueKey, this.center = false, this.valueSize = 24});
  final Color tint;
  final Color ink;
  final String value;
  final String label;
  final AIconData? icon;
  final String? emoji;
  final Widget? extra;
  final Key? valueKey;
  final bool center;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    final cross = center ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: cross, mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) AIcon(icon!, size: 20, color: ink, strokeWidth: 1.8),
        if (emoji != null) Text(emoji!, style: const TextStyle(fontSize: 20, height: 1.1)),
        if (icon != null || emoji != null) const SizedBox(height: 8),
        Text(value,
            key: valueKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: center ? TextAlign.center : TextAlign.start,
            style: V4.t(valueSize, weight: FontWeight.w700, ls: -0.02, color: context.a.ink, height: 1.15)),
        const SizedBox(height: 2),
        Text(label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: center ? TextAlign.center : TextAlign.start,
            style: V4.t(12, weight: FontWeight.w600, color: ink, height: 1.3)),
        ?extra,
      ]),
    );
  }
}

/// 44px tinted icon tile holding an emoji (radius 14).
class BtV4EmojiTile extends StatelessWidget {
  const BtV4EmojiTile(this.emoji, {super.key, required this.tint, this.size = 44, this.fontSize = 20, this.radius = 14});
  final String emoji;
  final Color tint;
  final double size;
  final double fontSize;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(radius)),
        child: Text(emoji, style: TextStyle(fontSize: fontSize, height: 1.1)),
      );
}
