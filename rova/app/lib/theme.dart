import 'package:material_ui/material_ui.dart';

class RC {
  static const ink = Color(0xFF111214);
  static const muted = Color(0xFF6B7079);
  static const sheet = Color(0xFFF5F6F8);
  static const line = Color(0xFFE6E8EC);
  static const card = Colors.white;
  static const danger = Color(0xFFE5484D);
  static const ok = Color(0xFF2E9E5B);

  static const anacan = Color(0xFFFF9A7A);
  static const parla = Color(0xFF8F80F0);
  static const hugg = Color(0xFF5DBB7E);
  static const atelyx = Color(0xFF5C93E6);
  static const moda = Color(0xFFEE7FA8);
  static const event = Color(0xFFF3B33D);
  static const sport = Color(0xFF2BB3A3);
  static const family = Color(0xFFF6B8C8);

  /// Palette offered for businesses the user adds.
  static const palette = [anacan, parla, hugg, atelyx, moda, event, sport, family];

  static const gradient = LinearGradient(
    colors: [Color(0xFFB9CDF2), Color(0xFFD3E9DC), Color(0xFFF4EBCB)],
    stops: [0, .55, 1],
  );

  static Color parse(String? hex, [Color fallback = parla]) {
    if (hex == null || hex.isEmpty) return fallback;
    final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    if (v == null) return fallback;
    return Color(hex.length <= 7 ? 0xFF000000 | v : v);
  }

  static String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  /// A light tint of [c] for card backgrounds.
  static Color tint(Color c, [double a = .22]) => Color.alphaBlend(c.withValues(alpha: a), Colors.white);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: RC.parla, surface: RC.sheet, primary: RC.ink),
    scaffoldBackgroundColor: RC.sheet,
    fontFamily: null,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: RC.ink, displayColor: RC.ink),
    appBarTheme: const AppBarTheme(
      backgroundColor: RC.sheet,
      foregroundColor: RC.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: RC.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: RC.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: RC.ink, width: 1.4)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: RC.ink,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: RC.ink,
        minimumSize: const Size(48, 44),
        side: const BorderSide(color: RC.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: RC.ink),
  );
}
