// Anacan v4 "Yeni Dizayn" (2026-12) helpers for the shared component kits (AButton, ACard, settings/tool kits).
// Every colour is read from the theme tokens, so a widget shared by light and dark stays readable in dark; in light
// they equal the v4 artboard hexes (see design/widgets/v4.dart and design/tokens/v4_tokens.dart).
import 'package:flutter/widgets.dart';

import '../theme.dart';

abstract final class AV4 {
  /// Text style in the inherited UI font (Plus Jakarta Sans, Noto Sans Arabic under `ar`). [ls] is in em.
  static TextStyle text(double size, {FontWeight weight = FontWeight.w400, Color? color, double ls = 0, double? height = 1.3}) =>
      TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: ls == 0 ? null : ls * size,
        height: height,
        leadingDistribution: TextLeadingDistribution.even,
      );

  static bool dark(BuildContext context) => AnacanTokens.of(context).isDark;

  /// Secondary copy colour (#6B5A56 in light).
  static Color soft2(BuildContext context) => dark(context) ? context.a.inkSoft : const Color(0xFF6B5A56);

  /// Placeholder colour (#8A7B80 in light).
  static Color placeholder(BuildContext context) => dark(context) ? context.a.inkFaint : const Color(0xFF8A7B80);

  /// Neutral choice text (#1C1719 in light).
  static Color neutralInk(BuildContext context) => dark(context) ? context.a.ink : const Color(0xFF1C1719);

  /// Segmented track / info row: `rgba(255,255,255,.7)` in light.
  static Color translucent(BuildContext context) => dark(context) ? context.a.surfaceSoft : const Color(0xB3FFFFFF);

  /// Text field fill: white pill on the page, `#F8F2F2` inside a white card.
  static Color fieldFill(BuildContext context, {bool inCard = false}) {
    final a = context.a;
    if (dark(context)) return inCard ? a.surfaceSoft : a.surface;
    return inCard ? const Color(0xFFF8F2F2) : a.surface;
  }

  /// Switch track when off (#E9DCDD in light).
  static Color switchOff(BuildContext context) => context.a.lineStrong;
}
