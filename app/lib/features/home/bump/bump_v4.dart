// v4 "Yeni Dizayn" building blocks shared by the bump home (HamileMain artboard) and the pregnancy week page
// (HamileHefte artboard): trimester labels, fruit capitalisation, the hero illustrations (design SVG backdrop with
// the real per-month fetus illustration on top), progress bar, dashed tile border, full-bleed horizontal rails,
// the device-local tick lists (trimester tips per day, week checklist per week) and the compact disclaimer footnote.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../state/local_store.dart';
import '../dashboard/medical_disclaimer.dart' show MedicalDisclaimer, homeEmergencyNumberProvider;
import 'fetus_hero_image.dart';

const String _file = 'bump_v4.dart';

/// "1-ci trimester" (design wording, lower-case t).
String bumpTrimester(int trimester) => switch (trimester) {
  1 => trInline(_file, '1-ci trimester'),
  2 => trInline(_file, '2-ci trimester'),
  _ => trInline(_file, '3-cü trimester'),
};

/// Upper-cases the first letter (Azerbaijani i → İ).
String capitalizeFirst(String s, String language) {
  if (s.isEmpty) return s;
  final first = s.substring(0, 1);
  final up = (language == 'az' || language == 'tr') && first == 'i' ? 'İ' : first.toUpperCase();
  return '$up${s.substring(1)}';
}

/// Design heart path (lucide heart).
const String bumpHeartPath =
    '<path d="M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7z"/>';
const String bumpChevronRight = '<path d="M9 6l6 6-6 6"/>';
const String bumpChevronDown = '<path d="M6 9l6 6 6-6"/>';
const String bumpPlus = '<path d="M12 5v14M5 12h14"/>';
const String bumpCheck = '<path d="M5 12l5 5L20 7"/>';

/// Lets a horizontal rail scroll edge to edge although its parent is inset by [inset] on both sides.
class BumpBleed extends StatelessWidget {
  const BumpBleed({super.key, required this.height, required this.child, this.inset = 20});
  final double height;
  final double inset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => SizedBox(
        height: height,
        child: OverflowBox(minWidth: c.maxWidth + inset * 2, maxWidth: c.maxWidth + inset * 2, child: child),
      ),
    );
  }
}

/// Progress bar with a white translucent track (hero cards).
class BumpProgress extends StatelessWidget {
  const BumpProgress({super.key, required this.value, this.height = 6, this.track = const V4Auto(0xD9FFFFFF), this.minFill = 0});
  final double value;
  final double height;
  final Color track;
  final double minFill;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth * value.clamp(0.0, 1.0)).clamp(minFill, c.maxWidth);
      return Container(
        height: height,
        decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(height / 2)),
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          width: w,
          height: height,
          decoration: BoxDecoration(gradient: V4.progressGradient, borderRadius: BorderRadius.circular(height / 2)),
        ),
      );
    });
  }
}

/// `border: 1.5px dashed` around a rounded rectangle.
class BumpDashedBorder extends CustomPainter {
  const BumpDashedBorder({required this.color, required this.radius, this.width = 1.5, this.dash = 4, this.gap = 3});
  final Color color;
  final double radius, width, dash, gap;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius((Offset.zero & size).deflate(width / 2), Radius.circular(radius - width / 2));
    final path = Path()..addRRect(r);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(BumpDashedBorder old) => old.color != color || old.radius != radius;
}

const String _mainBack = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 150 160">
<defs>
<radialGradient id="hglow" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.95"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/></radialGradient>
<radialGradient id="hcell" cx="0.4" cy="0.35" r="0.7"><stop offset="0" stop-color="#FFF4EE"/><stop offset="1" stop-color="#FFC9C4"/></radialGradient>
</defs>
<circle cx="78" cy="76" r="72" fill="url(#hglow)"/>
<circle cx="78" cy="72" r="46" fill="#FFFFFF" opacity="0.55"/>
<circle cx="78" cy="72" r="38" fill="url(#hcell)" stroke="#FFB4B1" stroke-width="2"/>
<circle cx="78" cy="72" r="30" fill="none" stroke="#FFFFFF" stroke-width="1.5" stroke-dasharray="3 4" opacity="0.9"/>
</svg>''';

const String _mainFront = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 150 160">
<circle cx="94" cy="86" r="4.5" fill="#D9CCFA"/>
<circle cx="96" cy="58" r="3" fill="#FFE08A"/>
<path d="M24 30l2.4 5.6 5.6 2.4-5.6 2.4L24 46l-2.4-5.6L16 38l5.6-2.4z" fill="#FF8D89"/>
<path d="M132 22l1.8 4.2 4.2 1.8-4.2 1.8-1.8 4.2-1.8-4.2-4.2-1.8 4.2-1.8z" fill="#FFC94D"/>
<path d="M118 108c-1.6-2.8-5.6-2-5.6 1 0 2.4 3.2 4.4 5.6 6.4 2.4-2 5.6-4 5.6-6.4 0-3-4-3.8-5.6-1z" fill="#FFB4B1"/>
</svg>''';

const String _weekBack = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 132 132">
<defs>
<radialGradient id="hglow" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.95"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/></radialGradient>
<radialGradient id="hsac" cx="0.45" cy="0.4" r="0.6"><stop offset="0" stop-color="#FFE7E1"/><stop offset="1" stop-color="#FFB4B1"/></radialGradient>
</defs>
<circle cx="62" cy="62" r="60" fill="url(#hglow)"/>
<circle cx="60" cy="62" r="40" fill="url(#hsac)"/>
<circle cx="60" cy="62" r="40" fill="none" stroke="#FFFFFF" stroke-width="3" opacity="0.8"/>
<circle cx="60" cy="62" r="30" fill="none" stroke="#FF8D89" stroke-width="1.2" stroke-dasharray="2 4" opacity="0.7"/>
</svg>''';

const String _weekFront = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 132 132">
<path d="M100 22l1.8 4.4 4.4 1.8-4.4 1.8-1.8 4.4-1.8-4.4-4.4-1.8 4.4-1.8z" fill="#FF8D89"/>
<path d="M22 26l1.2 3 3 1.2-3 1.2-1.2 3-1.2-3-3-1.2 3-1.2z" fill="#B9A6F2"/>
</svg>''';

/// The real fetus illustration of the month (remote, bundled fallback) for the hero art.
class BumpFetus {
  const BumpFetus({required this.remote, required this.month, required this.preload, required this.alt, this.week});
  final String? remote;
  final int month;
  final List<String?> preload;
  final String alt;

  /// Pregnancy week (1-40). When set, the bundled week illustration (its own sac included) is shown.
  final int? week;

  bool get hasWeekArt => week != null && week! >= 1;

  /// The bundled week illustration filling the sac circle.
  Widget buildWeek(double size) => FetusHeroImage(
    remoteSrc: null,
    fallbackAsset: fetusWeekAsset(week!),
    alt: alt,
    size: size,
  );

  Widget build(double size) => FetusHeroImage(
    remoteSrc: remote,
    fallbackAsset: fetusAsset(month < 1 ? 1 : month),
    preloadSrcs: preload,
    alt: alt,
    size: size,
  );
}

/// HamileMain hero art: 140×150 (viewBox 150×160) glow + cell, fetus in the cell, sparkles and heart on top.
class BumpMainArt extends StatelessWidget {
  const BumpMainArt({super.key, required this.fetus});
  final BumpFetus fetus;

  @override
  Widget build(BuildContext context) {
    // viewBox 150×160 in 140×150 → scale 0.9333, y offset 0.33; cell centre (78, 72), r 38.
    const s = 140 / 150;
    const cx = 78 * s, cy = 72 * s + 0.33, img = 68.0, wk = 112.0;
    return SizedBox(
      width: 140,
      height: 150,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: SvgPicture.string(_mainBack)),
        if (fetus.hasWeekArt)
          Positioned(left: cx - wk / 2, top: cy - wk / 2, width: wk, height: wk, child: fetus.buildWeek(wk))
        else
          Positioned(left: cx - img / 2, top: cy - img / 2, width: img, height: img, child: fetus.build(img)),
        Positioned.fill(child: IgnorePointer(child: SvgPicture.string(_mainFront))),
      ]),
    );
  }
}

/// HamileHefte hero art: 132×132 sac with the fetus.
class BumpWeekArt extends StatelessWidget {
  const BumpWeekArt({super.key, required this.fetus});
  final BumpFetus fetus;

  @override
  Widget build(BuildContext context) {
    const img = 70.0, wk = 116.0;
    return SizedBox(
      width: 132,
      height: 132,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: SvgPicture.string(_weekBack)),
        if (fetus.hasWeekArt)
          Positioned(left: 60 - wk / 2, top: 62 - wk / 2, width: wk, height: wk, child: fetus.buildWeek(wk))
        else
          Positioned(left: 60 - img / 2, top: 62 - img / 2, width: img, height: img, child: fetus.build(img)),
        Positioned.fill(child: IgnorePointer(child: SvgPicture.string(_weekFront))),
      ]),
    );
  }
}

/// Small white pill badge (`height 26, radius 13, #C4262E 12px`).
class BumpBadge extends StatelessWidget {
  const BumpBadge(this.text, {super.key, this.weight = FontWeight.w600});
  final String text;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) => Container(
    height: 26,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(13)),
    child: Center(widthFactor: 1, child: Text(text, maxLines: 1, style: V4.t(12, weight: weight, color: V4.primaryText, height: 1))),
  );
}

/// Section header: 20px title (+ optional 12–13px subtitle) and an optional coral link with chevron.
class BumpSectionHeader extends StatelessWidget {
  const BumpSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.link,
    this.onLink,
    this.linkKey,
    this.top = 26,
    this.titleSize = 20,
    this.titleWeight = FontWeight.w600,
  });
  final String title;
  final String? subtitle;
  final String? trailingText;
  final String? link;
  final VoidCallback? onLink;
  final Key? linkKey;
  final double top;
  final double titleSize;
  final FontWeight titleWeight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Semantics(header: true, child: Text(title, style: V4.t(titleSize, weight: titleWeight, ls: titleSize == 20 ? -0.01 : 0, height: 1.2))),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: V4.t(12, color: V4.soft2, height: 1.3)),
            ],
          ]),
        ),
        if (trailingText != null) Text(trailingText!, style: V4.t(13, color: V4.soft, height: 1.3)),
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
                  Text(link!, style: V4.t(14, weight: FontWeight.w600, color: V4.primaryText, height: 1.2)),
                  const SizedBox(width: 2),
                  const V4Svg(bumpChevronRight, size: 16, color: V4.primaryText, strokeWidth: 1.8),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// The footnote strings keep the week page's translation keys.
const String _weekFile = 'pregnancy_week_screen.dart';

const String _checksPrefix = 'anacan_bump_checks_v1';

/// LocalStore key of a tick list (scope `tips:YYYY-MM-DD` or `week:N`).
String bumpChecksKey(String? uid, String scope) => '$_checksPrefix:${uid ?? 'local'}:$scope';

/// Ticked ids of a list (device-local, like the artboard's toggles).
Set<String> readBumpChecks(LocalStore store, String key) {
  final v = store.readJson(key);
  return v is List ? {for (final e in v) if (e is String) e} : <String>{};
}

/// Stores the ticked ids; [dropPrefix] removes older lists of the same kind (yesterday's tips).
void writeBumpChecks(LocalStore store, String key, Set<String> ids, {String? dropPrefix}) {
  if (dropPrefix != null) store.removeWhere((k) => k.startsWith(dropPrefix) && k != key);
  if (ids.isEmpty) {
    store.removeItem(key);
  } else {
    store.writeJson(key, ids.toList()..sort());
  }
}

/// Compact medical disclaimer footnote (HamileHefte artboard): shield, one line, "Ətraflı" opens the full text.
class BumpDisclaimerFootnote extends ConsumerStatefulWidget {
  const BumpDisclaimerFootnote({super.key, this.margin = const EdgeInsets.only(top: 18), this.toggleKey});
  final EdgeInsetsGeometry margin;
  final Key? toggleKey;

  @override
  ConsumerState<BumpDisclaimerFootnote> createState() => _BumpDisclaimerFootnoteState();
}

class _BumpDisclaimerFootnoteState extends ConsumerState<BumpDisclaimerFootnote> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final emergency = ref.watch(homeEmergencyNumberProvider);
    return Container(
      margin: widget.margin,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: V4.glass, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const V4Svg('<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>', size: 18, color: V4.soft2),
          const SizedBox(width: 10),
          Expanded(child: Text(trInline(_weekFile, 'Tibbi məsləhət əvəzi deyil.'), style: V4.t(12, color: V4.soft2, height: 1.3))),
          Semantics(
            button: true,
            expanded: _open,
            child: GestureDetector(
              key: widget.toggleKey,
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _open = !_open),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                child: Text(
                  _open ? trInline(_weekFile, 'Bağla') : trInline(_weekFile, 'Ətraflı'),
                  style: V4.t(13, weight: FontWeight.w600, color: V4.primaryText, height: 1),
                ),
              ),
            ),
          ),
        ]),
        if (_open)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Text(MedicalDisclaimer.text(emergency), style: V4.t(12, color: V4.soft2, height: 1.55)),
          ),
      ]),
    );
  }
}
