// Ported from: (v4 "Yeni Dizayn" tool chrome, no React counterpart; values from the design artboards
//              TehlukeElametleri / SuddenAyirma / Fotosessiya / HavaGeyim / Preemie / Masqlar / ElaveQida /
//              MentalSaglamliq .dc.html)
//
// Shared chrome of the v4 tool screens: a transparent page (the shell paints the gradient and the floating nav),
// the 46px back circle + eyebrow + 22px title header, the merged-tool section bar, segmented tabs and small cards.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../shell/nav/shell_controller.dart' show scrollMemoryProvider;
import '../../settings/ui/settings_ui.dart' show cssUpper;
import '../kit/kit.dart' show ToolSections;

/// The design's back arrow (`M19 12H5M12 19l-7-7 7-7`).
const String kV4BackArrow = '<path d="M19 12H5M12 19l-7-7 7-7"/>';

/// A v4 tool page inside the Tools tab: transparent (the shell's viewport-fixed gradient shows through), a plain
/// Column (the tab is a box inside the shell's single scroll view) and the scroll-to-top of [ToolPage].
class V4ToolPage extends ConsumerStatefulWidget {
  const V4ToolPage({super.key, required this.children, this.bottom = 34});
  final List<Widget> children;

  /// Space after the last section (the shell adds the nav clearance itself).
  final double bottom;

  @override
  ConsumerState<V4ToolPage> createState() => _V4ToolPageState();
}

class _V4ToolPageState extends ConsumerState<V4ToolPage> {
  @override
  void initState() {
    super.initState();
    ref.read(scrollMemoryProvider).scrollToTop();
  }

  @override
  Widget build(BuildContext context) {
    return AScope(
      child: DefaultTextStyle(
        style: V4.t(14),
        child: Padding(
          padding: EdgeInsets.only(bottom: widget.bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: widget.children),
        ),
      ),
    );
  }
}

/// Header of every v4 tool artboard: `padding: 58px 20px 0` (58 = 47 status bar + 11 inside the shell), 46px white
/// back circle, `gap` 12–14, eyebrow 11px w600 uppercase `.06em` #735F65, title 22px w600 `-.01em`. The merged-tool
/// section tabs ([ToolSectionsBar]) follow below it.
class V4ToolTop extends StatelessWidget {
  const V4ToolTop({
    super.key,
    required this.title,
    this.eyebrow,
    this.onBack,
    this.trailing,
    this.gap = 14,
    this.top = 11,
    this.eyebrowGap = 2,
  });
  final String title;
  final String? eyebrow;
  final VoidCallback? onBack;
  final Widget? trailing;
  final double gap;
  final double top;
  final double eyebrowGap;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(20, top, 20, 0),
        child: Row(children: [
          V4RoundButton(
            onTap: onBack ?? () => Navigator.of(context).maybePop(),
            semanticLabel: tr('common_back', 'Geri'),
            child: const V4Svg(kV4BackArrow, size: 20),
          ),
          SizedBox(width: gap),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (eyebrow != null && eyebrow!.isNotEmpty) ...[
                Text(cssUpper(eyebrow!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V4.t(11, weight: FontWeight.w600, color: V4.soft, ls: 0.06, height: 1.27)),
                SizedBox(height: eyebrowGap),
              ],
              Semantics(
                header: true,
                child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: V4.t(22, weight: FontWeight.w600, ls: -0.01, height: 1.25)),
              ),
            ]),
          ),
          if (trailing != null) ...[SizedBox(width: gap), trailing!],
        ]),
      ),
      if (_hasSections(context)) const Padding(padding: EdgeInsets.fromLTRB(20, 20, 20, 0), child: V4SectionsBar()),
    ]);
  }
}

/// v4 look of the hub's merged-tool section tabs (the kit's `ToolSectionsBar`, same `tool-tab-<id>` keys and
/// semantics): MentalSaglamliq `role=tablist`, `height 52; padding 4; radius 26; rgba(255,255,255,.7)`, equal columns,
/// the active tab white with #C4262E text, the others transparent with #6B5A56, 14px w600. The companion intro/link
/// line follows as a translucent white row.
class V4SectionsBar extends StatelessWidget {
  const V4SectionsBar({super.key});

  @override
  Widget build(BuildContext context) {
    final ctx = ToolSections.maybeOf(context);
    if (ctx == null) return const SizedBox.shrink();
    final tabs = ctx.sections != null && ctx.sections!.length > 1 ? ctx.sections! : null;
    final hasIntro = (ctx.intro != null && ctx.intro!.isNotEmpty) || ctx.link != null;
    if (tabs == null && !hasIntro) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (tabs != null)
        Container(
          height: 52,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: const V4Auto(0xB3FFFFFF), borderRadius: BorderRadius.circular(26)),
          child: Row(children: [
            for (var i = 0; i < tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Semantics(
                  selected: ctx.active == tabs[i].id,
                  button: true,
                  label: tabs[i].label,
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: ctx.onSelect == null ? null : () => ctx.onSelect!(tabs[i].id),
                    child: Container(
                      key: ValueKey('tool-tab-${tabs[i].id}'),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: ctx.active == tabs[i].id ? V4.white : const Color(0x00FFFFFF),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(
                          child: Text(tabs[i].label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: V4.t(14, weight: FontWeight.w600, color: ctx.active == tabs[i].id ? V4.primaryText : V4.soft2, height: 1.2)),
                        ),
                        if (tabs[i].locked)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(start: 4),
                            child: AIcon(AIcons.lock, size: 11, strokeWidth: 2.4, color: ctx.active == tabs[i].id ? V4.primaryText : V4.soft2),
                          ),
                      ]),
                    ),
                  ),
                ),
              ),
            ],
          ]),
        ),
      if (tabs != null && hasIntro) const SizedBox(height: 10),
      if (hasIntro)
        Container(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          constraints: const BoxConstraints(minHeight: 44),
          decoration: BoxDecoration(color: const V4Auto(0xBFFFFFFF), borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Expanded(
              child: Text(ctx.intro ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: V4.t(12, color: V4.soft2, height: 1.4)),
            ),
            if (ctx.link != null)
              Semantics(
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: ctx.link!.onOpen,
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    child: Text(ctx.link!.label, style: V4.t(12, weight: FontWeight.w600, color: V4.primaryText, height: 1.2)),
                  ),
                ),
              ),
          ]),
        ),
    ]);
  }
}

/// True when the hub shows merged-tool section tabs or a companion intro under the header.
bool _hasSections(BuildContext context) {
  final ctx = ToolSections.maybeOf(context);
  if (ctx == null) return false;
  return (ctx.sections != null && ctx.sections!.length > 1) || (ctx.intro != null && ctx.intro!.isNotEmpty) || ctx.link != null;
}

/// Segmented control: `height 50; padding 4; border-radius 25; background rgba(255,255,255,.7)`, equal columns, the
/// selected one #D93A40 / white, others transparent / #5E474D, 14px w600.
class V4Segmented extends StatelessWidget {
  const V4Segmented({super.key, required this.labels, required this.selected, required this.onSelect, this.height = 50, this.counts, this.keys});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final double height;
  final List<int>? counts;
  final List<Key?>? keys;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const V4Auto(0xB3FFFFFF), borderRadius: BorderRadius.circular(height / 2)),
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
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected ? V4.primary : const Color(0x00FFFFFF),
                    borderRadius: BorderRadius.circular((height - 8) / 2),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                      child: Text(labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: V4.t(14, weight: FontWeight.w600, color: i == selected ? V4.onPrimary : V4.soft3, height: 1.2)),
                    ),
                    if (counts != null && i < counts!.length) ...[
                      const SizedBox(width: 6),
                      Container(
                        height: 20,
                        constraints: const BoxConstraints(minWidth: 20),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: i == selected ? const V4Auto(0x40FFFFFF) : V4.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text('${counts![i]}',
                            style: V4.t(11, weight: FontWeight.w700, color: i == selected ? V4.onPrimary : V4.soft3, height: 1)),
                      ),
                    ],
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

/// Small uppercase pill (`height 22; padding 0 8; radius 11; 10px w700 .04em`).
class V4Tag extends StatelessWidget {
  const V4Tag(this.label, {super.key, required this.bg, required this.fg, this.height = 22, this.fontSize = 10});
  final String label;
  final Color bg;
  final Color fg;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(height / 2)),
      child: Align(widthFactor: 1, child: Text(label, style: V4.t(fontSize, weight: FontWeight.w700, color: fg, ls: 0.04, height: 1))),
    );
  }
}

/// Translucent note row (`border-radius 20; background rgba(255,255,255,.7); padding 12px 14px`), icon + 13px text.
class V4Note extends StatelessWidget {
  const V4Note({super.key, required this.text, this.icon = '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10zM12 8v4M12 16h.01"/>', this.iconColor = V4.primaryText, this.color = const V4Auto(0xB3FFFFFF)});
  final String text;
  final String icon;
  final Color iconColor;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: V4Svg(icon, size: 18, color: iconColor)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: V4.t(13, color: V4.soft3, height: 1.5))),
      ]),
    );
  }
}

/// Edge-inset helper: the artboards' `margin: <top>px 20px 0`.
class V4Gap extends StatelessWidget {
  const V4Gap({super.key, required this.child, this.top = 0, this.h = 20, this.bottom = 0});
  final Widget child;
  final double top;
  final double h;
  final double bottom;

  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.fromLTRB(h, top, h, bottom), child: child);
}

/// CSS `border: <width>px dashed <color>` on a rounded box (dash 6, gap 5 like Chrome's dashes at 2px).
class V4DashedBorder extends StatelessWidget {
  const V4DashedBorder({super.key, required this.child, required this.color, this.radius = 22, this.width = 2, this.dash = 6, this.gap = 5});
  final Widget child;
  final Color color;
  final double radius;
  final double width;
  final double dash;
  final double gap;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(foregroundPainter: _DashedRRectPainter(color: color, radius: radius, width: width, dash: dash, gap: gap), child: child);
}

class _DashedRRectPainter extends CustomPainter {
  _DashedRRectPainter({required this.color, required this.radius, required this.width, required this.dash, required this.gap});
  final Color color;
  final double radius;
  final double width;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius - width / 2)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRectPainter old) =>
      old.color != color || old.radius != radius || old.width != width || old.dash != dash || old.gap != gap;
}

/// Bottom offset of a CTA bar floating 8px above the v4 nav (`bottom: 104px` on the artboards: nav 72 + 24 + 8).
double v4AboveNav(BuildContext context) {
  final b = MediaQuery.paddingOf(context).bottom;
  return (b > 24 ? b : 24) + 72 + 8;
}

/// [V4Button] for narrow slots: 12px side padding and an ellipsised label (V4Button's own Row cannot shrink).
class V4PillButton extends StatelessWidget {
  const V4PillButton({super.key, required this.label, this.onTap, this.height = 52, this.bg = V4.primary, this.fg = V4.onPrimary, this.leading, this.fontSize = 15, this.shadow, this.expand = true});

  /// False: content width (for rows), true: fills the slot with an ellipsised label.
  final bool expand;
  final String label;
  final VoidCallback? onTap;
  final double height;
  final Color bg;
  final Color fg;
  final Widget? leading;
  final double fontSize;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(height / 2), boxShadow: shadow),
          child: Row(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            if (expand)
              Flexible(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(fontSize, weight: FontWeight.w600, color: fg, height: 1.2)),
              )
            else
              Text(label, maxLines: 1, style: V4.t(fontSize, weight: FontWeight.w600, color: fg, height: 1.2)),
          ]),
        ),
      ),
    );
  }
}
