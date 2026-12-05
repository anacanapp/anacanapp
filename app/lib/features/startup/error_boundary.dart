// Ported from: src/components/ErrorBoundary.tsx (fallback UI), src/components/RootErrorBoundary.tsx
//
// Flutter has no error boundaries: a build/layout exception replaces only the failing widget with
// `ErrorWidget.builder`'s output. The app root installs [ErrorBoundaryFallback] as that builder in release
// builds (debug keeps Flutter's red error box) and reports the error through the crash reporter
// (`reportComponentCrash`, from `FlutterError.onError`). "Retry" asks the root to rebuild the tree
// (`setState({hasError:false})` re-renders the children in React). The chunk-load / offline branch of
// ErrorBoundary is web-only (lazy chunks do not exist natively) and is not ported.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import '../../core/i18n/language_controller.dart' show appLanguageProvider;
import '../../core/i18n/tr.dart' show tr;
import '../../design/a_icon.dart';
import '../../design/icons.g.dart' show AIcons;
import '../../design/theme.dart';
import '../../design/widgets/a_v4.dart';
import '../../design/widgets/v4.dart';

/// Rebuild request from an error fallback (the root listens and remounts its subtree).
final errorBoundaryResetProvider = NotifierProvider<ErrorBoundaryReset, int>(ErrorBoundaryReset.new);

class ErrorBoundaryReset extends Notifier<int> {
  @override
  int build() => 0;
  void reset() => state++;
}

/// ErrorBoundary's default fallback: "Xəta baş verdi", the error message (or "Naməlum xəta"), "Yenidən cəhd et".
class ErrorBoundaryFallback extends StatelessWidget {
  const ErrorBoundaryFallback({super.key, this.message, this.onRetry});

  /// `this.state.error?.message`.
  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final base = (Theme.of(context).textTheme.bodyMedium ?? const TextStyle(fontSize: 16, height: 1.5)).copyWith(
      color: a.ink,
      decoration: TextDecoration.none,
    );
    final msg = message;
    return DefaultTextStyle(
      style: base,
      child: V4AdaptiveBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  // v4 white card: radius 28, padding 20, card shadow.
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: a.surface,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: V4.cardShadow,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: a.coralSoft, borderRadius: BorderRadius.circular(16)),
                          child: AIcon(AIcons.circleAlert, size: 24, strokeWidth: 1.8, color: a.coralText),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          tr('errorboundary_xeta_bas_verdi_f22fba', 'Xəta baş verdi'),
                          textAlign: TextAlign.center,
                          style: AV4.text(18, weight: FontWeight.w600, ls: -0.01, height: 1.3, color: a.ink),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          msg != null && msg.isNotEmpty ? msg : tr('errorboundary_namelum_xeta_aa30e7', 'Naməlum xəta'),
                          textAlign: TextAlign.center,
                          style: AV4.text(13, weight: FontWeight.w500, height: 1.5, color: AV4.soft2(context)),
                        ),
                        const SizedBox(height: 18),
                        // v4 primary pill (52 inside a card), solid coral.
                        Semantics(
                          button: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onRetry,
                            child: Container(
                              height: 52,
                              width: double.infinity,
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              decoration: BoxDecoration(color: a.coral, borderRadius: BorderRadius.circular(26)),
                              child: Text(
                                tr('errorboundary_yeniden_cehd_et_d273ac', 'Yenidən cəhd et'),
                                style: AV4.text(15, weight: FontWeight.w600, height: 1.2, color: a.onCoral),
                              ),
                            ),
                          ),
                        ),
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

/// [ErrorBoundaryFallback] wired to the root reset and the active language (re-renders on a switch).
class ConnectedErrorBoundaryFallback extends ConsumerWidget {
  const ConnectedErrorBoundaryFallback({super.key, this.message});
  final String? message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appLanguageProvider);
    return ErrorBoundaryFallback(
      message: message,
      onRetry: () => ref.read(errorBoundaryResetProvider.notifier).reset(),
    );
  }
}
