// Ported from: src/components/supermama/supermama.css (.sm-* classes, Anacan tokens only), src/components/supermama/assets.ts
//
// Look primitives of the Supermama screens. Every colour is a design token, so light and dark follow the theme.
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../settings/ui/settings_ui.dart' show cssUpper, px;
import '../../tools/health_common/health_ui.dart' show ATap;

const String kSmLogo = 'assets/supermama/sm-logo.webp';
const String kSmMark = 'assets/supermama/sm-mark.png';
const String _smGroup = 'assets/supermama/real-group.webp';

const Map<String, String> _serviceImages = {
  'yoqa-pilates': 'assets/supermama/svc-yoqa-pilates.webp',
  'fitnes': 'assets/supermama/svc-fitnes.webp',
  'masaj': 'assets/supermama/svc-masaj.webp',
  'emizdirme': 'assets/supermama/svc-emizdirme.webp',
  'dogusdan-sonra-berpa': 'assets/supermama/svc-dogusdan-sonra-berpa.webp',
  'psixoloji-destek': 'assets/supermama/svc-psixoloji-destek.webp',
  'muhazireler': 'assets/supermama/svc-muhazireler.webp',
};

/// `smImage(key, url)`: an https URL from the server, else the bundled photo for the key, else the group photo.
ImageProvider smImage(String? key, [String? url]) {
  if (url != null && url.startsWith('https://')) return NetworkImage(url);
  return AssetImage(_serviceImages[key] ?? _smGroup);
}

/// An image that shows the soft surface while loading or on error.
class SmPhoto extends StatelessWidget {
  const SmPhoto(this.image, {super.key, this.width, this.height, this.radius = 0, this.aspectRatio});
  final ImageProvider image;
  final double? width;
  final double? height;
  final double radius;
  final double? aspectRatio;

  @override
  Widget build(BuildContext context) {
    final soft = context.a.surfaceSoft;
    Widget img = Image(
      image: image,
      width: width,
      height: height,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => Container(width: width, height: height, color: soft),
    );
    if (aspectRatio != null) img = AspectRatio(aspectRatio: aspectRatio!, child: img);
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: ColoredBox(color: soft, child: img));
  }
}

/// `.sm-wrap` (column, gap 12, padding-bottom 28).
class SmWrap extends StatelessWidget {
  const SmWrap({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 12), children[i]],
        ]),
      );
}

/// `.sm-col` (column, gap 8).
class SmCol extends StatelessWidget {
  const SmCol({super.key, required this.children, this.gap = 8, this.cross = CrossAxisAlignment.stretch});
  final List<Widget> children;
  final double gap;
  final CrossAxisAlignment cross;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: cross, mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
      ]);
}

/// `.sm-card` (v4 card surface, radius lg, padding).
class SmCard extends StatelessWidget {
  const SmCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(a.radiusLg), boxShadow: a.cardShadow),
      child: child,
    );
    return onTap == null ? box : ATap(onTap: onTap, child: box);
  }
}

/// `.sm-h2`.
class SmH2 extends StatelessWidget {
  const SmH2(this.text, {super.key, this.icon});
  final String text;
  final AIconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(children: [
          if (icon != null) ...[AIcon(icon!, size: 16, color: context.a.onBg), const SizedBox(width: 6)],
          Expanded(child: Text(text, style: px(18, weight: FontWeight.w600, color: context.a.onBg, ls: -0.01, height: 1.35))),
        ]),
      );
}

/// `.sm-p`.
class SmP extends StatelessWidget {
  const SmP(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: px(14, color: context.a.ink, height: 1.5));
}

/// `.sm-small`.
class SmSmall extends StatelessWidget {
  const SmSmall(this.text, {super.key, this.maxLines});
  final String text;
  final int? maxLines;
  @override
  Widget build(BuildContext context) =>
      Text(text, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis, style: px(12.5, color: context.a.inkSoft, height: 1.45));
}

/// `.sm-badge`.
class SmBadge extends StatelessWidget {
  const SmBadge(this.text, {super.key, this.language});
  final String text;
  final String? language;
  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: context.a.peach1, borderRadius: BorderRadius.circular(999)),
          child: Text(cssUpper(text, language), style: px(11, weight: FontWeight.w700, color: context.a.accentInk, ls: 0.04, height: 1.3)),
        ),
      );
}

/// `.sm-ok` / `.sm-error` message line.
class SmMessage extends StatelessWidget {
  const SmMessage(this.text, {super.key, required this.ok});
  final String text;
  final bool ok;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: px(13, weight: FontWeight.w700, color: ok ? context.a.greenInk : context.a.alertInk, height: 1.4));
}

/// `.sm-btn` (solid coral, or `.soft`; `.small`; `.block`). [onTap] null = disabled (opacity .55).
class SmButton extends StatelessWidget {
  const SmButton({super.key, required this.label, this.onTap, this.icon, this.soft = false, this.small = false, this.block = false, this.buttonKey});
  final String label;
  final VoidCallback? onTap;
  final AIconData? icon;
  final bool soft;
  final bool small;
  final bool block;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final fg = soft ? a.ink : a.onCoral;
    final content = Container(
      key: buttonKey,
      constraints: BoxConstraints(minHeight: small ? 36 : 48),
      padding: EdgeInsets.symmetric(horizontal: small ? 12 : 18, vertical: 6),
      decoration: BoxDecoration(
        color: soft ? a.surfaceSoft : a.coral,
        borderRadius: BorderRadius.circular(999),
        border: soft ? Border.all(color: a.line) : null,
      ),
      child: Row(mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        if (icon != null) ...[AIcon(icon!, size: small ? 14 : 16, color: fg), const SizedBox(width: 6)],
        Flexible(child: Text(label, textAlign: TextAlign.center, style: px(small ? 13 : 14.5, weight: FontWeight.w600, color: fg, height: 1.25))),
      ]),
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Opacity(
        opacity: onTap == null ? 0.55 : 1,
        child: onTap == null ? content : ATap(onTap: onTap, child: content),
      ),
    );
  }
}

/// `.sm-check`: a consent checkbox. Nothing is ever pre-ticked.
class SmCheck extends StatelessWidget {
  const SmCheck({super.key, required this.value, required this.onChanged, required this.label, this.boxKey});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  final Key? boxKey;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Semantics(
      checked: value,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        key: boxKey,
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: value ? a.coral : a.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: value ? a.coral : a.lineStrong, width: 1.5),
            ),
            child: value ? AIcon(AIcons.check, size: 15, color: a.onCoral) : null,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: px(13, color: a.ink, height: 1.45))),
        ]),
      ),
    );
  }
}

/// `.sm-field`: label above a control.
class SmField extends StatelessWidget {
  const SmField({super.key, required this.label, required this.child});
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: px(12.5, weight: FontWeight.w600, color: context.a.inkSoft, height: 1.4)),
        const SizedBox(height: 5),
        child,
      ]);
}

/// `.sm-input` / `.sm-textarea`.
class SmInput extends StatelessWidget {
  const SmInput({super.key, required this.controller, this.placeholder, this.maxLength, this.keyboardType, this.minLines = 1, this.onChanged, this.fieldKey});
  final TextEditingController controller;
  final String? placeholder;
  final int? maxLength;
  final TextInputType? keyboardType;
  final int minLines;
  final ValueChanged<String>? onChanged;
  final Key? fieldKey;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    OutlineInputBorder border(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(a.radiusSm), borderSide: BorderSide(color: c));
    return TextField(
      key: fieldKey,
      controller: controller,
      maxLength: maxLength,
      keyboardType: keyboardType ?? (minLines > 1 ? TextInputType.multiline : null),
      minLines: minLines,
      maxLines: minLines > 1 ? 8 : 1,
      onChanged: onChanged,
      style: px(15, weight: FontWeight.w500, color: a.ink, height: 1.4),
      decoration: InputDecoration(
        isDense: true,
        counterText: '',
        hintText: placeholder,
        hintStyle: px(15, color: a.inkFaint, height: 1.4),
        filled: true,
        fillColor: a.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        enabledBorder: border(a.lineStrong),
        focusedBorder: border(a.coral),
        border: border(a.lineStrong),
      ),
    );
  }
}

/// `.sm-chip` (segmented choice).
class SmChip extends StatelessWidget {
  const SmChip({super.key, required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: on ? a.coral : a.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? const Color(0x00000000) : a.line),
          ),
          child: Text(label, style: px(13, weight: FontWeight.w600, color: on ? a.onCoral : a.ink, height: 1.4)),
        ),
      ),
    );
  }
}

/// `.sm-note`: disclaimer-styled note with an icon.
class SmNote extends StatelessWidget {
  const SmNote(this.text, {super.key, this.icon = AIcons.info});
  final String text;
  final AIconData icon;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: a.disclaimerBg, borderRadius: BorderRadius.circular(a.radiusMd), border: Border.all(color: a.disclaimerBorder)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: AIcon(icon, size: 14, color: a.disclaimerInk)),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: px(12.5, color: a.disclaimerInk, height: 1.45))),
      ]),
    );
  }
}

/// `.sm-price`: the amount and, when higher, the struck-through compare-at price.
class SmPrice extends StatelessWidget {
  const SmPrice({super.key, required this.price, this.compareAt, this.size = 22});
  final String price;
  final String? compareAt;
  final double size;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, children: [
      Text(price, style: px(size, weight: FontWeight.w800, color: a.ink, height: 1.2)),
      if (compareAt != null) Text(compareAt!, style: px(14, color: a.inkSoft, height: 1.4).copyWith(decoration: TextDecoration.lineThrough)),
    ]);
  }
}

// ---------------------------------------------------------------------------------------------------------------
// Concept look (content/supermama-integration/v2/app.html): logo tile in the header, hero, section rows, rails,
// big buttons, pills, stat tiles and the warning card. Colours are v4 tokens, so dark mode follows the theme.
// ---------------------------------------------------------------------------------------------------------------

/// `.ph .smtile`: the Supermama logo on a white plate, right of the page title.
class SmLogoTile extends StatelessWidget {
  const SmLogoTile({super.key, this.label = 'Supermama'});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        // The logo artwork needs a white plate in both themes.
        decoration: BoxDecoration(color: const Color(0xFFFFFFFF), borderRadius: BorderRadius.circular(14), boxShadow: context.a.cardShadow),
        child: Image.asset(kSmLogo, fit: BoxFit.contain, semanticLabel: label),
      );
}

/// `.sec`: a section title (20, w500) with an optional coral link on the right.
class SmSec extends StatelessWidget {
  const SmSec(this.title, {super.key, this.link, this.onLink, this.linkKey});
  final String title;
  final String? link;
  final VoidCallback? onLink;
  final Key? linkKey;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text(title, style: px(20, weight: FontWeight.w500, color: a.onBg, ls: -0.01, height: 1.25))),
        if (link != null)
          Semantics(
            button: true,
            child: GestureDetector(
              key: linkKey,
              behavior: HitTestBehavior.opaque,
              onTap: onLink,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(link!, style: px(14, weight: FontWeight.w600, color: a.coralText, height: 1.3)),
                  const SizedBox(width: 2),
                  AIcon(AIcons.chevronRight, size: 16, color: a.coralText),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// `.btn` family: solid coral, `.ghost` (white, coral ring), `.soft` (pink); `.sm` 40px, default 52px, `.big` 60px
/// with the coral glow. [onTap] null = disabled (opacity .45).
enum SmBtnKind { solid, ghost, soft }

class SmBtn extends StatelessWidget {
  const SmBtn({super.key, required this.label, this.onTap, this.icon, this.kind = SmBtnKind.solid, this.size = 52, this.block = false});
  final String label;
  final VoidCallback? onTap;
  final AIconData? icon;
  final SmBtnKind kind;
  final double size;
  final bool block;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final (bg, fg) = switch (kind) {
      SmBtnKind.solid => (a.coral, a.onCoral),
      SmBtnKind.ghost => (a.surface, a.coralText),
      SmBtnKind.soft => (a.pink1, a.coralText),
    };
    final big = size >= 60;
    final small = size <= 40;
    final box = Container(
      height: size,
      padding: EdgeInsets.symmetric(horizontal: small ? 16 : 22),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size / 2),
        border: kind == SmBtnKind.ghost ? Border.all(color: a.lineStrong, width: 1.5) : null,
        boxShadow: big && kind == SmBtnKind.solid && onTap != null ? a.coralShadow : null,
      ),
      child: Row(mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        if (icon != null) ...[AIcon(icon!, size: 18, color: fg), const SizedBox(width: 8)],
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: px(small ? 13.5 : 15, weight: FontWeight.w700, color: fg, height: 1.2)),
        ),
      ]),
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Opacity(opacity: onTap == null ? 0.45 : 1, child: onTap == null ? box : ATap(onTap: onTap, child: box)),
    );
  }
}

/// `.pill` (24px, tinted background, bold ink).
class SmPill extends StatelessWidget {
  const SmPill(this.text, {super.key, required this.bg, required this.fg});
  final String text;
  final Color bg;
  final Color fg;
  @override
  Widget build(BuildContext context) => Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Text(text, maxLines: 1, style: px(11.5, weight: FontWeight.w700, color: fg, height: 1.2)),
      );
}

/// `.price` + `.off`: big amount, struck compare-at price and an optional coral tag (`−25%` / "Sale").
class SmBigPrice extends StatelessWidget {
  const SmBigPrice({super.key, required this.price, this.compareAt, this.tag, this.size = 26, this.tagRight = false});
  final String price;
  final String? compareAt;
  final String? tag;
  final double size;
  final bool tagRight;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final off = tag == null
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: a.coral, borderRadius: BorderRadius.circular(10)),
            child: Text(tag!, style: px(11, weight: FontWeight.w800, color: a.onCoral, height: 1.2)),
          );
    final amount = Row(mainAxisSize: MainAxisSize.min, children: [
      Text(price, maxLines: 1, style: px(size, weight: FontWeight.w800, color: a.ink, ls: -0.02, height: 1.15)),
      if (compareAt != null) ...[
        const SizedBox(width: 8),
        Text(compareAt!, maxLines: 1, style: px(15, color: a.onBgFaint, height: 1.3).copyWith(decoration: TextDecoration.lineThrough, decorationColor: a.onBgFaint)),
      ],
    ]);
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: amount)),
      if (off != null) ...[if (tagRight) const Spacer() else const SizedBox(width: 10), off],
    ]);
  }
}

/// `.warn`: white card with a coral warning icon (safety line under courses and classes).
class SmWarn extends StatelessWidget {
  const SmWarn(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: a.line)),
      child: Row(children: [
        AIcon(AIcons.triangleAlert, size: 17, color: a.coralText),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: px(12.5, color: a.bodyText, height: 1.45))),
      ]),
    );
  }
}

/// `.note`: soft pink privacy note with a shield.
class SmShieldNote extends StatelessWidget {
  const SmShieldNote(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: a.coralSoft.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(20), border: Border.all(color: a.lineStrong)),
      child: Row(children: [
        AIcon(AIcons.shieldCheck, size: 17, color: a.inkSoft),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: px(12.5, color: a.bodyText, height: 1.45))),
      ]),
    );
  }
}

/// `.card` (radius 28, padding 18) / `.card.sm` (radius 24, padding 14).
class SmBox extends StatelessWidget {
  const SmBox({super.key, required this.child, this.small = false, this.padding, this.onTap});
  final Widget child;
  final bool small;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final box = Container(
      padding: padding ?? EdgeInsets.all(small ? 14 : 18),
      decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(small ? 24 : 28), boxShadow: a.cardShadow),
      child: child,
    );
    return onTap == null ? box : ATap(onTap: onTap, child: box);
  }
}

/// `.ex`: a round expert photo (72, white ring) with the name under it; initials when there is no photo.
class SmAvatar extends StatelessWidget {
  const SmAvatar({super.key, required this.name, this.photoUrl, this.size = 72});
  final String name;
  final String? photoUrl;
  final double size;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final url = photoUrl;
    final initials = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p.characters.first.toUpperCase()).join();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: a.peach1,
        border: Border.all(color: a.surface, width: 3),
        boxShadow: a.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: url != null && url.startsWith('https://')
          ? Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => Center(child: Text(initials, style: px(size / 3.2, weight: FontWeight.w800, color: a.coralText))))
          : Center(child: Text(initials, style: px(size / 3.2, weight: FontWeight.w800, color: a.coralText))),
    );
  }
}
