// Ported from: src/main.tsx (SDK-free retry screen of the bootstrap `catch`), src/lib/startup-i18n.ts
//              (startupText, storedStartupLanguage), src/components/RootErrorBoundary.tsx (fallback)
//
// Rendered before (or without) the i18n runtime: copy comes from the generated `kStartupCopy` map through
// `startupText`, never from `tr`.
import 'package:flutter/widgets.dart';

import '../../core/i18n/app_languages.dart' show materialLocaleFor, normalizeAppLanguage, textDirectionFor;
import '../../core/i18n/tr.dart' show startupText;
import '../../design/theme.dart';
import '../../design/widgets/v4.dart';
import 'startup_screen.dart' show kBrandMarkAsset;

/// v4 brand block shared by the SDK-free screens: 72 px mark, "Anacan" 24 w600.
Widget _brand(Color ink) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: V4.heroShadow),
      child: Image.asset(kBrandMarkAsset, width: 72, height: 72, excludeFromSemantics: true),
    ),
    const SizedBox(height: 16),
    Semantics(
      header: true,
      child: Text(
        'Anacan',
        style: V4.t(24, weight: FontWeight.w600, ls: -0.01, height: 1.25, color: ink),
      ),
    ),
  ],
);

/// v4 main action: solid coral pill, height 60, coral shadow, white 16 w600.
Widget _retryButton(String label, VoidCallback onRetry) => Semantics(
  button: true,
  child: GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onRetry,
    child: Container(
      height: 60,
      width: double.infinity,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: V4.primary,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [v4Shadow(12, 28, const V4Auto(0x59D93A40))],
      ),
      child: Text(
        label,
        style: V4.t(16, weight: FontWeight.w600, color: V4.onPrimary, height: 1.2),
      ),
    ),
  ),
);

/// Which message the blocking startup screen shows.
enum AdmissionScreenKind {
  /// `ADMISSION_UPDATE_REQUIRED` → `updateRequired`.
  updateRequired,

  /// Maintenance and every other startup failure → `connectionPending`.
  connectionPending,
}

/// The `<main>` that `src/main.tsx` puts into `#root` when the bootstrap throws: title "Anacan", the message,
/// a retry button (`window.location.reload()` → [onRetry]). `lang`/`dir` from the stored language.
class AdmissionScreen extends StatelessWidget {
  const AdmissionScreen({super.key, required this.kind, required this.language, required this.onRetry});

  final AdmissionScreenKind kind;

  /// `storedStartupLanguage()`.
  final String language;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final lang = normalizeAppLanguage(language);
    // No html.dark before React: always the light body (`bg-background text-foreground font-nunito`).
    final theme = buildAnacanTheme(Brightness.light, locale: materialLocaleFor(lang), lite: false);
    final s = AnacanTokens.light.shadcn;
    final body = theme.textTheme.bodyMedium!;
    final message = kind == AdmissionScreenKind.updateRequired
        ? startupText(lang, 'updateRequired', 'Davam etmək üçün Anacan tətbiqini mağazadan yeniləyin.')
        : startupText(lang, 'connectionPending', 'Bağlantı hazırlanır. Bir qədər sonra yenidən cəhd edin.');
    return Directionality(
      textDirection: textDirectionFor(lang),
      child: DefaultTextStyle(
        style: body.copyWith(color: V4.ink),
        textAlign: TextAlign.center,
        child: ColoredBox(
          color: s.background,
          child: V4PageBackground(
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _brand(V4.ink),
                        const SizedBox(height: 20),
                        // White v4 card with the message.
                        V4Card(
                          padding: const EdgeInsets.all(20),
                          child: SizedBox(
                            width: double.infinity,
                            child: Text(
                              message,
                              style: V4.t(15, weight: FontWeight.w500, color: V4.body, height: 1.5),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        _retryButton(startupText(lang, 'retry', 'Yenidən cəhd et'), onRetry),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `RootErrorBoundary` fallback: brand mark, "Anacan", a retry button; inline light styles, SDK-free copy.
/// `background: hsl(var(--background))` follows `html.dark` when the theme already applied it.
class RootErrorFallback extends StatelessWidget {
  const RootErrorFallback({super.key, required this.language, required this.onRetry, this.dark = false});

  final String language;
  final VoidCallback onRetry;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final lang = normalizeAppLanguage(language);
    final s = (dark ? AnacanTokens.dark : AnacanTokens.light).shadcn;
    // fontFamily: system-ui (no bundled family).
    final base = TextStyle(color: s.foreground, fontSize: 16, height: 1.5, decoration: TextDecoration.none);
    final ink = dark ? const Color(0xFFFFFFFF) : V4.ink;
    final page = SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _brand(ink),
                const SizedBox(height: 24),
                _retryButton(startupText(lang, 'retry', 'Yenidən cəhd et'), onRetry),
              ],
            ),
          ),
        ),
      ),
    );
    return Directionality(
      textDirection: textDirectionFor(lang),
      child: DefaultTextStyle(
        style: base.copyWith(color: ink),
        textAlign: TextAlign.center,
        child: ColoredBox(
          color: s.background,
          // Light: v4 pink page gradient; dark: the flat dark page.
          child: dark ? page : V4PageBackground(child: page),
        ),
      ),
    );
  }
}
