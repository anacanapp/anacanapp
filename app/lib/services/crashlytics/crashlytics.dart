// Ported from: src/lib/crashlytics.ts (initCrashlytics, setCrashlyticsUser, setCrashlyticsLanguage, crashlyticsLog,
//              recordJsException), the crashlytics calls of src/bootstrap-app.tsx and src/lib/crashReporter.ts
//
// Firebase Crashlytics (native iOS / Android only; a no-op elsewhere).
// - Native crashes are caught by the SDK itself. Dart errors (zone, PlatformDispatcher, framework errors) and the
//   crash reporter's auth / push reports are recorded here as non-fatal errors, next to the existing
//   crash_reports table (app/crash_reporter.dart), exactly like React's JS errors.
// - Opt-in, same as analytics: collection is off in Info.plist / AndroidManifest and is switched on only while the
//   person's privacy consent allows analytics (core/data/privacy_consent.dart). On withdrawal unsent reports are
//   deleted.
// - Only the internal account UUID is attached (setUserIdentifier). Never an e-mail, name, phone or health value.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../app/crash_reporter.dart' show CrashMirror, CrashReport, shouldIgnoreCrash;

/// The Crashlytics SDK calls the app uses (FlutterFire on device, fakes in tests).
abstract interface class CrashlyticsPort {
  Future<void> setCollectionEnabled(bool enabled);
  Future<void> deleteUnsentReports();
  Future<void> setCustomKey(String key, String value);
  Future<void> setUserIdentifier(String identifier);
  Future<void> log(String message);
  Future<void> recordError(Object exception, StackTrace? stack, {required String reason});
}

/// The exception recorded for a crash report: `[kind] message`, like React's `recordException` message.
@immutable
class ReportedCrash implements Exception {
  const ReportedCrash(this.kind, this.message);
  final String kind;
  final String message;

  @override
  String toString() {
    final text = '[$kind] $message';
    return text.length > 1000 ? text.substring(0, 1000) : text;
  }
}

/// Consent-driven Crashlytics state. Every SDK call is best effort and never throws.
class CrashlyticsController implements CrashMirror {
  CrashlyticsController(this.port, {int Function()? now}) : _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  /// Same window as the crash reporter's `DEDUPE_MS`.
  static const int dedupeMs = 30000;

  final CrashlyticsPort port;
  final int Function() _now;
  bool _enabled = false;
  bool? _applied;
  String _lastMessage = '';
  int _lastTime = 0;

  /// Collection is on (analytics consent given).
  bool get enabled => _enabled;

  /// `applyConsent(allowed)`: collection follows the analytics consent; a withdrawal deletes unsent reports.
  Future<void> applyConsent(bool allowed) async {
    if (_applied == allowed) return;
    _applied = allowed;
    final wasEnabled = _enabled;
    // Stop recording before the SDK call so nothing new is queued while it is being switched off.
    if (!allowed) _enabled = false;
    try {
      await port.setCollectionEnabled(allowed);
      if (!allowed && wasEnabled) await port.deleteUnsentReports();
    } catch (_) {
      // Crashlytics must never break the app.
    }
    if (allowed && _applied == true) _enabled = true;
  }

  /// Non-personal custom keys (`platform`, `app_version`, `app_language`).
  Future<void> setKeys({required String platform, String? appVersion, String? language}) async {
    try {
      await port.setCustomKey('platform', platform);
      if (appVersion != null && appVersion.isNotEmpty) await port.setCustomKey('app_version', appVersion);
      if (language != null && language.isNotEmpty) await port.setCustomKey('app_language', language);
    } catch (_) {}
  }

  Future<void> setLanguage(String language) async {
    if (language.isEmpty) return;
    try {
      await port.setCustomKey('app_language', language);
    } catch (_) {}
  }

  /// Internal account UUID only; null on sign-out clears it.
  Future<void> setUser(String? userId) async {
    try {
      await port.setUserIdentifier(userId ?? '');
    } catch (_) {}
  }

  /// Breadcrumb shown with the next report. Keep it free of personal or health data.
  Future<void> log(String message) async {
    if (!_enabled) return;
    try {
      await port.log(message.length > 500 ? message.substring(0, 500) : message);
    } catch (_) {}
  }

  /// [CrashMirror]: one crash report as a non-fatal error. Ignored without consent, for noisy transient messages
  /// and for the same message within [dedupeMs].
  @override
  void record(CrashReport report, {StackTrace? stack}) {
    if (!_enabled) return;
    final message = report.errorMessage;
    if (shouldIgnoreCrash(message)) return;
    final now = _now();
    if (message == _lastMessage && now - _lastTime < dedupeMs) return;
    _lastMessage = message;
    _lastTime = now;
    final kind = report.extraData?['type'];
    final reason = kind is String && kind.isNotEmpty ? kind : 'dart_error';
    StackTrace? trace = stack;
    final text = report.errorStack;
    if (trace == null && text != null && text.isNotEmpty) trace = StackTrace.fromString(text);
    unawaited(Future<void>.sync(() => port.recordError(ReportedCrash(reason, message), trace, reason: reason)).catchError((Object _) {}));
  }
}
