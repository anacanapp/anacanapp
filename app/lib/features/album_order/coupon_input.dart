// Ported from: src/components/shop/CouponInput.tsx
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/tr.dart';
import '../../design/design.dart';
import '../settings/ui/settings_ui.dart' show ALoader, FadeRise;
import 'coupons.dart';

class CouponInput extends StatefulWidget {
  const CouponInput({super.key, required this.couponCode, required this.onCodeChange, required this.onApply, required this.onRemove, required this.appliedCoupon, required this.validating});
  final String couponCode;
  final ValueChanged<String> onCodeChange;
  final VoidCallback onApply;
  final VoidCallback onRemove;
  final AppliedCoupon? appliedCoupon;
  final bool validating;

  @override
  State<CouponInput> createState() => _CouponInputState();
}

class _CouponInputState extends State<CouponInput> {
  late final TextEditingController _c = TextEditingController(text: widget.couponCode);

  @override
  void didUpdateWidget(CouponInput old) {
    super.didUpdateWidget(old);
    if (widget.couponCode != _c.text) _c.value = TextEditingValue(text: widget.couponCode, selection: TextSelection.collapsed(offset: widget.couponCode.length));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _V4S(context);
    final applied = widget.appliedCoupon;
    if (applied != null) {
      final a = context.a;
      final ink = a.greenInk;
      return FadeRise(
        dy: -5,
        child: Container(
          key: const ValueKey('coupon-applied'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          // v4 status row: green tint, radius 22, no border.
          decoration: BoxDecoration(color: a.green1, borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            AIcon(AIcons.check, size: 16, color: ink),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: applied.coupon.code, style: AV4.text(13, weight: FontWeight.w600, color: ink)),
                TextSpan(text: '  -${applied.discountAmount.toStringAsFixed(2)}₼', style: AV4.text(12, color: ink)),
              ])),
            ),
            GestureDetector(
              key: const ValueKey('coupon-remove'),
              onTap: widget.onRemove,
              child: Padding(padding: const EdgeInsets.all(4), child: AIcon(AIcons.x, size: 16, color: ink)),
            ),
          ]),
        ),
      );
    }
    final canApply = widget.couponCode.trim().isNotEmpty && !widget.validating;
    return Row(children: [
      Expanded(
        child: Container(
          height: 52,
          padding: const EdgeInsetsDirectional.only(start: 18, end: 14),
          // v4 field inside a white card: soft fill, 1px line, radius 22.
          decoration: BoxDecoration(color: s.muted, borderRadius: BorderRadius.circular(22), border: Border.all(color: s.border)),
          child: Row(children: [
            AIcon(AIcons.tag, size: 18, color: s.mutedForeground),
            const SizedBox(width: 10),
            Expanded(
              child: Material(
                type: MaterialType.transparency,
                child: TextField(
                  key: const ValueKey('coupon-code'),
                  controller: _c,
                  onChanged: (v) => widget.onCodeChange(v.toUpperCase()),
                  // text-sm loses to keyboard.css on phones (16px, line-height stays 20px).
                  style: phoneInputStyle(context, AV4.text(15, color: s.foreground), lineHeightPx: 20),
                  cursorColor: s.primary,
                  decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: tr('untranslated_kupon_kodu_xiawxh', 'Kupon kodu'), hintStyle: phoneInputStyle(context, AV4.text(15, color: AV4.placeholder(context)), lineHeightPx: 20)),
                ),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(width: 8),
      Semantics(
        button: true,
        enabled: canApply,
        child: GestureDetector(
          key: const ValueKey('coupon-apply'),
          onTap: canApply ? widget.onApply : null,
          child: Opacity(
            opacity: canApply ? 1 : 0.45,
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: s.primary, borderRadius: BorderRadius.circular(26)),
              child: widget.validating
                  ? ALoader(size: 14, color: s.primaryForeground)
                  : Text(tr('couponinput_tetbiq_et_e5077b', 'Tətbiq et'), style: AV4.text(14, weight: FontWeight.w600, color: s.primaryForeground)),
            ),
          ),
        ),
      ),
    ]);
  }
}


/// v4 colours under the old shadcn token names (light: the v4 hexes; dark: the dark theme tokens).
class _V4S {
  _V4S(this.c);
  final BuildContext c;
  Color get primary => c.a.coral;
  Color get primaryForeground => c.a.onCoral;
  Color get foreground => c.a.ink;
  Color get cardForeground => c.a.ink;
  Color get mutedForeground => AV4.soft2(c);
  Color get muted => AV4.fieldFill(c, inCard: true);
  Color get background => c.a.surface;
  Color get card => c.a.surface;
  Color get border => c.a.line;
  Color get input => c.a.line;
  Color get destructive => c.a.coralText;
  Color get destructiveForeground => c.a.onCoral;
  Color get accent => c.a.coralSoft;
  Color get secondary => c.a.coralSoft;
  Color get secondaryForeground => c.a.coralText;
}
