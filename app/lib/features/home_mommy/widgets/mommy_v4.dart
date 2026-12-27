// Ported from: design canvas artboard `Main` (v4 "Yeni Dizayn", 2026-12): the mommy home header, baby hero card,
//              "Körpənin inkişafı" reading tabs, section heads and the milestone strip. Values are copied from the
//              artboard's inline styles (390x844).
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';

const _file = 'mommy_v4.dart';

/// Design icons (lucide-style inner markup, `.ic` stroke 1.8).
abstract final class MommyIcons {
  static const chevronDown = '<path d="M6 9l6 6 6-6"/>';
  static const chevronRight = '<path d="M9 6l6 6-6 6"/>';
  static const moon = '<path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9z"/>';
  static const bottle = '<path d="M10 2h4M11 2v3M13 2v3"/><path d="M9 5h6l1 4v10a3 3 0 0 1-3 3h-2a3 3 0 0 1-3-3V9z"/><path d="M8.5 12h7"/>';
  static const diaper = '<path d="M3 6h18v4a9 9 0 0 1-9 9 9 9 0 0 1-9-9z"/><path d="M3 10c3 0 5 2 6 5M21 10c-3 0-5 2-6 5"/>';
  static const check = '<path d="M5 12l5 5L20 7"/>';
}

/// Lets a horizontal rail run edge to edge although the home body sits inside the shell's 20px side padding
/// (the design rails scroll under the screen edges with `padding: 0 20px`).
class MommyBleed extends StatelessWidget {
  const MommyBleed({super.key, required this.height, required this.child, this.bleed = 20});
  final double height;
  final double bleed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth + bleed * 2;
      return SizedBox(
        height: height,
        child: OverflowBox(minWidth: w, maxWidth: w, minHeight: height, maxHeight: height, child: child),
      );
    });
  }
}

/// Section head: 20px w600 title (+ optional 12–13px subtitle) and an optional coral link with a chevron.
class MommySectionHead extends StatelessWidget {
  const MommySectionHead({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleSize = 13,
    this.subtitleColor = V4.soft,
    this.trailing,
    this.link,
    this.onLink,
    this.linkKey,
  });
  final String title;
  final String? subtitle;
  final double subtitleSize;
  final Color subtitleColor;

  /// Right-hand text (e.g. "Gün 412", 13px soft).
  final String? trailing;
  final String? link;
  final VoidCallback? onLink;
  final Key? linkKey;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: link != null ? 44 : 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Semantics(header: true, child: Text(title, style: V4.t(20, weight: FontWeight.w600, ls: -0.01, height: 1.2))),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: V4.t(subtitleSize, color: subtitleColor)),
            ],
          ]),
        ),
        if (trailing != null) Text(trailing!, style: V4.t(13, color: V4.soft)),
        if (link != null)
          Semantics(
            button: true,
            child: GestureDetector(
              key: linkKey,
              behavior: HitTestBehavior.opaque,
              onTap: onLink,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(link!, style: V4.t(14, weight: FontWeight.w600, color: V4.primaryText)),
                  const SizedBox(width: 2),
                  const ExcludeSemantics(child: V4Svg(MommyIcons.chevronRight, size: 16, color: V4.primaryText, strokeWidth: 1.8)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Headline "412 gündür / həyatınızdadır" with the child switcher on the right.
class MommyHomeHeader extends StatelessWidget {
  const MommyHomeHeader({super.key, required this.days, this.switcher, this.below});
  final int days;
  final Widget? switcher;

  /// Small line under the headline (corrected age of a premature child).
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final style = V4.t(24, height: 1.2, ls: -0.02);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text.rich(
              key: const ValueKey('mommy-hero-headline'),
              TextSpan(children: [
                TextSpan(text: trInline(_file, '{days} gündür').replaceFirst('{days}', '$days')),
                const TextSpan(text: '\n'),
                TextSpan(text: trInline(_file, 'həyatınızdadır'), style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
              style: style,
            ),
          ),
        ),
        if (switcher != null) ...[
          const SizedBox(width: 12),
          Padding(padding: const EdgeInsets.only(top: 2), child: switcher),
        ],
      ]),
      ?below,
    ]);
  }
}

/// One value tile of the hero card (`Çəki 9.1 kq`).
class MommyHeroStat {
  const MommyHeroStat(this.label, this.value, {this.key});
  final String label;
  final String value;
  final Key? key;
}

/// The baby hero card: month/day badge, development headline + text, the toddler illustration and three stats.
class MommyHeroCard extends StatelessWidget {
  const MommyHeroCard({
    super.key,
    required this.badge,
    required this.title,
    this.body,
    required this.initial,
    this.boy = false,
    required this.stats,
    this.onTap,
  });
  final String badge;
  final String title;
  final String? body;

  /// Letter on the toy block of the illustration (child's initial).
  final String initial;

  /// Boy illustration (blue romper, short hair) instead of the artboard's girl.
  final bool boy;
  final List<MommyHeroStat> stats;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('mommy-hero-card'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(gradient: V4.heroGradient, borderRadius: BorderRadius.circular(30), boxShadow: V4.heroShadow),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(13)),
                  child: Center(
                    widthFactor: 1,
                    child: Text(badge, maxLines: 1, style: V4.t(12, weight: FontWeight.w600, color: V4.primaryText, height: 1)),
                  ),
                ),
                const SizedBox(height: 10),
                Text(title, style: V4.t(22, weight: FontWeight.w600, height: 1.2, ls: -0.01)),
                if (body != null && body!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(body!, maxLines: 4, overflow: TextOverflow.ellipsis, style: V4.t(13, height: 1.45, color: V4.soft3)),
                ],
              ]),
            ),
            const SizedBox(width: 6),
            // svg 150x160 with margin -6px -10px -8px 0
            SizedBox(
              width: 140,
              height: 146,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: 0,
                  top: -6,
                  width: 150,
                  height: 160,
                  child: Semantics(
                    image: true,
                    label: trInline(_file, 'Körpə illüstrasiyası'),
                    child: SvgPicture.string(babyHeroSvg(initial, boy: boy), width: 150, height: 160),
                  ),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Container(
                key: stats[i].key,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: const V4Auto(0xD9FFFFFF), borderRadius: BorderRadius.circular(18)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(stats[i].label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(11, color: V4.soft)),
                  const SizedBox(height: 2),
                  Text(stats[i].value, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(15, weight: FontWeight.w600)),
                ]),
              ),
            ),
          ],
        ]),
      ]),
    );
  }
}

/// A tab of the "Körpənin inkişafı" reading card.
class MommyReading {
  const MommyReading({
    required this.id,
    required this.label,
    required this.dot,
    required this.kicker,
    required this.kickerColor,
    this.title,
    required this.body,
    required this.meta,
    this.contentKey,
    this.bodyMaxLines,
    this.link,
    this.onLink,
  });
  final String id;
  final String label;
  final Color dot;
  final String kicker;
  final Color kickerColor;
  final String? title;
  final String body;
  final String meta;
  final Key? contentKey;

  /// Clamp of the body (ellipsis); null = full text.
  final int? bodyMaxLines;

  /// Optional link at the end of the meta line (e.g. "Davamını oxu" into a tool).
  final String? link;
  final VoidCallback? onLink;
}

/// Tab chips + the white article card of the selected reading, as tall as its own text.
class MommyReadingTabs extends StatefulWidget {
  const MommyReadingTabs({super.key, required this.items});
  final List<MommyReading> items;

  @override
  State<MommyReadingTabs> createState() => _MommyReadingTabsState();
}

class _MommyReadingTabsState extends State<MommyReadingTabs> {
  String? _tab;

  /// Readings opened in full with "Davamını oxu" (a clamped reading without a link of its own).
  final Set<String> _open = {};

  Widget _card(MommyReading art) {
    final open = _open.contains(art.id);
    final clamp = open ? null : art.bodyMaxLines;
    final bodyStyle = V4.t(14, height: 1.6, color: V4.body);
    return Container(
        key: art.contentKey,
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(28), boxShadow: V4.cardShadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(art.kicker, style: V4.t(11, weight: FontWeight.w600, color: art.kickerColor, ls: 0.02)),
          if (art.title != null) ...[
            const SizedBox(height: 4),
            Text(art.title!, style: V4.t(17, weight: FontWeight.w600, height: 1.3)),
          ],
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, box) {
            final text = Text(art.body, maxLines: clamp, overflow: clamp == null ? null : TextOverflow.ellipsis, style: bodyStyle);
            // A clamped reading without its own link opens in place when the text is longer than the clamp.
            if (art.onLink != null || art.bodyMaxLines == null) return text;
            final painter = TextPainter(
              text: TextSpan(text: art.body, style: bodyStyle),
              maxLines: art.bodyMaxLines,
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout(maxWidth: box.maxWidth);
            final more = painter.didExceedMaxLines;
            painter.dispose();
            if (!more) return text;
            return GestureDetector(
              key: ValueKey('reading-more-${art.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => open ? _open.remove(art.id) : _open.add(art.id)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                text,
                const SizedBox(height: 6),
                Text(
                  open ? tr('flowreminderscard_daha_az_goster_47a81d', 'Daha az göstər') : tr('partnerv2_davamini_oxu', 'Davamını oxu'),
                  style: V4.t(12, weight: FontWeight.w600, color: V4.primaryText),
                ),
              ]),
            );
          }),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.only(top: 4),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: V4.line))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(child: Text(art.meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(11, color: V4.soft))),
              if (art.link != null && art.onLink != null)
                Semantics(
                  button: true,
                  child: GestureDetector(
                    key: ValueKey('reading-link-${art.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: art.onLink,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(start: 12, top: 4, bottom: 2),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(art.link!, style: V4.t(12, weight: FontWeight.w600, color: V4.primaryText)),
                        const SizedBox(width: 2),
                        const V4Svg(MommyIcons.chevronRight, size: 14, color: V4.primaryText, strokeWidth: 2),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final art = items.firstWhere((r) => r.id == _tab, orElse: () => items.first);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 10),
      MommyBleed(
        height: 44,
        child: V4ChipRow(children: [
          for (final r in items)
            V4Chip(
              key: ValueKey('reading-tab-${r.id}'),
              label: r.label,
              selected: r.id == art.id,
              dot: r.id == art.id ? V4.onPrimary : r.dot,
              onTap: () => setState(() => _tab = r.id),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      // The card fits the selected reading's text; switching tabs animates the height change.
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: _card(art),
      ),
    ]);
  }
}

/// Milestone tile of the "İnkişaf mərhələləri" strip (68px column: 54px tile + 2-line label).
class MommyMilestoneTile extends StatelessWidget {
  const MommyMilestoneTile({super.key, required this.id, required this.emoji, required this.label, required this.done, required this.onTap});
  final String id;
  final String emoji;
  final String label;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = milestoneIconFor(id);
    final fg = done ? V4.primaryText : V4.faint;
    return Semantics(
      button: true,
      toggled: done,
      label: label,
      excludeSemantics: true,
      child: PressScale.css(
        scale: 0.94,
        duration: const Duration(milliseconds: 150),
        onTap: onTap,
        child: SizedBox(
          width: 68,
          child: Column(children: [
            Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: done ? V4.coralTint : V4.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: done ? V4.coralTint : V4.line2, width: 1.5),
                ),
                child: icon != null
                    ? V4Svg(icon, size: 24, color: fg, strokeWidth: 1.8)
                    : Opacity(opacity: done ? 1 : 0.6, child: Text(emoji, style: const TextStyle(fontSize: 22))),
              ),
              if (done)
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: V4.green2, shape: BoxShape.circle, border: Border.all(color: V4.white, width: 2)),
                    child: const V4Svg(MommyIcons.check, size: 10, color: V4.onPrimary, strokeWidth: 3),
                  ),
                ),
            ]),
            const SizedBox(height: 6),
            SizedBox(
              height: 28,
              child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                  style: V4.t(11, weight: FontWeight.w500, height: 1.25)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Line icon of a milestone, matched on its key (design icons); null = show the row's emoji.
String? milestoneIconFor(String key) {
  final k = key.toLowerCase();
  bool has(List<String> words) => words.any(k.contains);
  if (has(['walk', 'step'])) {
    return '<path d="M4 16v-2.4C4 11.5 3 10.5 3 8c0-2.7 1.5-6 4.5-6C9.4 2 10 3.8 10 5.5c0 3.1-2 5.7-2 8.7V16a2 2 0 1 1-4 0zM20 20v-2.4c0-2.1 1-3.1 1-5.6 0-2.7-1.5-6-4.5-6C14.6 6 14 7.8 14 9.5c0 3.1 2 5.7 2 8.7V20a2 2 0 1 0 4 0z"/>';
  }
  if (has(['word', 'talk', 'speak', 'babbl', 'coo'])) return '<path d="M7.9 20A9 9 0 1 0 4 16.1L2 22zM8 12h.01M12 12h.01M16 12h.01"/>';
  if (has(['point'])) {
    return '<path d="M9 11V5a2 2 0 0 1 4 0v6M13 10V8a2 2 0 0 1 4 0v4M17 11a2 2 0 0 1 4 0v3a8 8 0 0 1-8 8h-1a8 8 0 0 1-6.3-3L3 15.5a2 2 0 0 1 3-2.6L9 15"/>';
  }
  if (has(['wave', 'bye', 'reach', 'grab', 'grasp'])) {
    return '<path d="M18 11V6a2 2 0 0 0-4 0v5M14 10V4a2 2 0 0 0-4 0v6M10 10.5V6a2 2 0 0 0-4 0v8M18 8a2 2 0 1 1 4 0v6a8 8 0 0 1-8 8h-2c-2.8 0-4.5-.9-6-2.4l-3.6-3.6a2 2 0 0 1 2.8-2.8L7 15"/>';
  }
  if (has(['cup', 'drink'])) return '<path d="M8 3h8l-1 3H9zM7 6h10v13a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2zM17 9h1.5a1.5 1.5 0 0 1 0 5H17"/>';
  if (has(['spoon', 'eat', 'food', 'solid'])) {
    return '<path d="M3 2v7c0 1.1.9 2 2 2h4a2 2 0 0 0 2-2V2M7 2v20M21 15V2a5 5 0 0 0-5 5v6c0 1.1.9 2 2 2h3v7"/>';
  }
  if (has(['run'])) return '<path d="M13 4a1 1 0 1 0 2 0 1 1 0 1 0-2 0M4 17l5-1 2-4 3 3v5M9 9l3-2 3 2 2 3h3"/>';
  if (has(['stair', 'climb'])) return '<path d="M3 20h5v-5h5v-5h5V5h3"/>';
  if (has(['ball', 'kick'])) return '<path d="M12 2a10 10 0 1 1 0 20 10 10 0 0 1 0-20zM2 12h20M12 2a15 15 0 0 1 0 20"/>';
  if (has(['smile', 'laugh'])) {
    return '<path d="M12 2a10 10 0 1 1 0 20 10 10 0 0 1 0-20z"/><path d="M8 14s1.5 2 4 2 4-2 4-2M9 9h.01M15 9h.01"/>';
  }
  if (has(['roll', 'turn'])) return '<path d="M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/>';
  if (has(['head', 'sit', 'crawl', 'stand', 'tooth', 'teeth'])) {
    return '<path d="M9 12h.01M15 12h.01M10 16c.5.3 1.2.5 2 .5s1.5-.2 2-.5"/>'
        '<path d="M19 6.3a9 9 0 0 1 1.8 3.9 2 2 0 0 1 0 3.6 9 9 0 0 1-17.6 0 2 2 0 0 1 0-3.6A9 9 0 0 1 12 3c2 0 3.5 1.1 3.5 2.5s-.9 2.5-2 2.5c-.8 0-1.5-.4-1.5-1"/>';
  }
  return null;
}

/// The toddler illustration of the hero card (artboard `Main`), with [initial] on the toy block. The artboard draws a
/// girl (coral romper, hair curl); [boy] swaps in a blue romper, blue shoes and short hair without the curl.
String babyHeroSvg(String initial, {bool boy = false}) {
  final letter = initial.isEmpty ? 'A' : initial.replaceAll('&', '&amp;').replaceAll('<', '&lt;');
  final romp = boy ? ('#8EC5F0', '#4A8FD0') : ('#FF9C98', '#E8606A');
  final sleeve = boy ? '#6AAAE4' : '#F27E82';
  final shade = boy ? '#3A78B8' : '#D9545E';
  final shoe = boy ? '#2F6FB0' : '#D93A40';
  final hair = boy
      ? '<path d="M54 44c0-17 12-27 28-27 15 0 27 9 28 25-4-5-9-8-15-8 1-2 1-4 0-6-4 4-10 6-17 6-9 0-17 3-24 10z" fill="#7A4B3A"/>'
      : '<path d="M55 40c2-15 14-23 28-23 13 0 24 7 27 20-5-5-11-7-17-6 2-3 2-6 0-8-3 5-9 8-17 8-8 0-14 3-21 9z" fill="#7A4B3A"/>\n'
          '<path d="M80 18c-3-6 2-11 8-9 3 1 4 4 2 6" fill="none" stroke="#7A4B3A" stroke-width="3.5" stroke-linecap="round"/>';
  return '''
<svg xmlns="http://www.w3.org/2000/svg" width="150" height="160" viewBox="0 0 160 170">
<defs>
<radialGradient id="kbg" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.9"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/></radialGradient>
<radialGradient id="kskin" cx="0.4" cy="0.35" r="0.7"><stop offset="0" stop-color="#FCDCC2"/><stop offset="1" stop-color="#F2BE9C"/></radialGradient>
<linearGradient id="kromp" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${romp.$1}"/><stop offset="1" stop-color="${romp.$2}"/></linearGradient>
<radialGradient id="kblush" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#FF7F86" stop-opacity="0.55"/><stop offset="1" stop-color="#FF7F86" stop-opacity="0"/></radialGradient>
</defs>
<circle cx="82" cy="84" r="76" fill="url(#kbg)"/>
<path d="M22 34l2.4 5.6 5.6 2.4-5.6 2.4L22 50l-2.4-5.6L14 42l5.6-2.4z" fill="#FF8D89"/>
<path d="M142 22l1.8 4.2 4.2 1.8-4.2 1.8-1.8 4.2-1.8-4.2-4.2-1.8 4.2-1.8z" fill="#FFC94D"/>
<path d="M134 56c-1.6-2.8-5.6-2-5.6 1 0 2.4 3.2 4.4 5.6 6.4 2.4-2 5.6-4 5.6-6.4 0-3-4-3.8-5.6-1z" fill="#FFB4B1"/>
<ellipse cx="82" cy="160" rx="46" ry="5.5" fill="#E9A2A8" opacity="0.45"/>
<rect x="64" y="118" width="14" height="32" rx="7" fill="url(#kskin)" transform="rotate(7 71 118)"/>
<rect x="87" y="118" width="14" height="32" rx="7" fill="url(#kskin)" transform="rotate(-9 94 118)"/>
<rect x="61.5" y="141" width="14" height="7" rx="3" fill="#FFFFFF" transform="rotate(7 68 141)"/>
<rect x="90" y="140" width="14" height="7" rx="3" fill="#FFFFFF" transform="rotate(-9 97 140)"/>
<path d="M54 154c0-5 5-8 11-8s10 3 10 7c0 3-2 5-5 5H58c-2.4 0-4-1.6-4-4z" fill="$shoe"/>
<path d="M92 152c0-5 5-8 10-8 6 0 11 3 11 8 0 2.4-1.6 4-4 4H96c-2.4 0-4-1.6-4-4z" fill="$shoe"/>
<path d="M56 155h18M94 153h18" fill="none" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round" opacity="0.7"/>
<path d="M62 84c-9-2-17-8-22-17" fill="none" stroke="$sleeve" stroke-width="12" stroke-linecap="round"/>
<path d="M101 84c9-1 17-7 22-16" fill="none" stroke="$sleeve" stroke-width="12" stroke-linecap="round"/>
<circle cx="38" cy="63" r="7" fill="url(#kskin)"/>
<circle cx="125" cy="64" r="7" fill="url(#kskin)"/>
<path d="M60 80c2-6 8-9 14-9h15c6 0 12 3 14 9l5 36c1 9-6 15-15 15H70c-9 0-16-6-15-15z" fill="url(#kromp)"/>
<path d="M70 131c-9 0-16-6-15-15l1-7c6 8 18 12 32 12 9 0 15-2 20-5l1 0c1 9-6 15-15 15z" fill="$shade" opacity="0.35"/>
<path d="M70 74c3 6 7 9 12 9s9-3 12-9" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>
<rect x="72" y="96" width="20" height="16" rx="6" fill="#FFFFFF" opacity="0.9"/>
<path d="M82 101.5c-1.4-2.4-5-1.8-5 .8 0 2 2.6 3.8 5 5.6 2.4-1.8 5-3.6 5-5.6 0-2.6-3.6-3.2-5-.8z" fill="#FF5A5F"/>
<circle cx="74" cy="87" r="1.8" fill="#FFFFFF" opacity="0.8"/>
<circle cx="90" cy="87" r="1.8" fill="#FFFFFF" opacity="0.8"/>
<circle cx="53.5" cy="50" r="6.5" fill="#F2BE9C"/>
<circle cx="110.5" cy="50" r="6.5" fill="#F2BE9C"/>
<circle cx="82" cy="46" r="29" fill="url(#kskin)"/>
$hair
<ellipse cx="71" cy="49" rx="3.4" ry="4" fill="#3A1E24"/>
<ellipse cx="93" cy="49" rx="3.4" ry="4" fill="#3A1E24"/>
<circle cx="72.2" cy="47.6" r="1.2" fill="#FFFFFF"/>
<circle cx="94.2" cy="47.6" r="1.2" fill="#FFFFFF"/>
<path d="M66 41.5q5-3 9 0M89 41.5q5-3 9 0" fill="none" stroke="#7A4B3A" stroke-width="1.6" stroke-linecap="round" opacity="0.6"/>
<circle cx="63" cy="59" r="7.5" fill="url(#kblush)"/>
<circle cx="101" cy="59" r="7.5" fill="url(#kblush)"/>
<path d="M80.5 54.5q1.5 1.2 3 0" fill="none" stroke="#D99A7E" stroke-width="1.6" stroke-linecap="round"/>
<path d="M74.5 60c2 6 13 6 15 0z" fill="#C4262E"/>
<path d="M78 63.5c2.2 1.4 5.8 1.4 8 0-1-1.8-7-1.8-8 0z" fill="#FF8D89"/>
<g transform="rotate(-10 134 140)"><rect x="122" y="128" width="24" height="24" rx="6" fill="#FFC94D"/><text x="134" y="145.5" text-anchor="middle" font-family="Plus Jakarta Sans UI" font-weight="700" font-size="14" fill="#8A4E00">$letter</text></g>
<circle cx="30" cy="148" r="11" fill="#AB84EE"/>
<path d="M19.5 145c6 3 15 3 21 0M22 154c5-2 11-2 16 0" fill="none" stroke="#FFFFFF" stroke-width="2" opacity="0.8"/>
</svg>''';
}
