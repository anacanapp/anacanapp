// Ported from: src/bootstrap-app.tsx (`initCrashlytics({appVersion, locale})` after admission,
//              `onAuthStateChange → setCrashlyticsUser(session?.user?.id ?? null)`), src/lib/crashlytics.ts
//              (`subscribePrivacyConsent` → applyConsent)
//
// Riverpod wiring: [crashlyticsPortProvider] is null off device (tests, desktop, web) and FlutterFire inside the iOS /
// Android app (services/analytics/sdk_wiring.dart). [CrashlyticsHost] is mounted with the other session hosts once
// startup opened the backend: it installs the controller as the crash reporter's mirror and keeps consent, user id
// and language in step.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/crash_reporter.dart' show CrashReporting, detectCrashPlatform;
import '../../core/auth/auth_providers.dart' show authUserProvider;
import '../../core/data/privacy_consent.dart';
import '../../core/i18n/language_controller.dart' show appLanguageProvider;
import '../../core/net/build_config.dart' show BuildConfig;
import 'crashlytics.dart';

/// The SDK. Null = not available (nothing is collected).
final crashlyticsPortProvider = Provider<CrashlyticsPort?>((ref) => null);

/// One controller per app container.
final crashlyticsControllerProvider = Provider<CrashlyticsController?>((ref) {
  final port = ref.watch(crashlyticsPortProvider);
  return port == null ? null : CrashlyticsController(port);
});

class CrashlyticsHost extends ConsumerStatefulWidget {
  const CrashlyticsHost({super.key});

  @override
  ConsumerState<CrashlyticsHost> createState() => _CrashlyticsHostState();
}

class _CrashlyticsHostState extends ConsumerState<CrashlyticsHost> {
  CrashlyticsController? _controller;

  @override
  void initState() {
    super.initState();
    final controller = _controller = ref.read(crashlyticsControllerProvider);
    if (controller == null) return;
    CrashReporting.crashlytics = controller;
    unawaited(controller.applyConsent(ref.read(privacyConsentProvider).analytics));
    unawaited(controller.setKeys(
      platform: detectCrashPlatform(),
      appVersion: BuildConfig.fromEnvironment.appVersion,
      language: ref.read(appLanguageProvider),
    ));
    unawaited(controller.setUser(ref.read(authUserProvider)?.id));
    ref.listenManual<bool>(privacyConsentProvider.select((c) => c.analytics), (_, allowed) {
      unawaited(controller.applyConsent(allowed));
    });
    ref.listenManual<String?>(authUserProvider.select((u) => u?.id), (previous, next) {
      if (previous != next) unawaited(controller.setUser(next));
    });
    ref.listenManual<String>(appLanguageProvider, (previous, next) {
      if (previous != next) unawaited(controller.setLanguage(next));
    });
  }

  @override
  void dispose() {
    if (_controller != null && identical(CrashReporting.crashlytics, _controller)) CrashReporting.crashlytics = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
