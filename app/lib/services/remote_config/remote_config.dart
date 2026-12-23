// Ported from: src/lib/remoteConfig.ts (FLAG_DEFAULTS, ALLOWED, sanitizeFlag, initRemoteConfig, getFlag,
//              trackExposure), the bounded `initRemoteConfig()` wait of src/bootstrap-app.tsx, docs/EXPERIMENTS.md
//
// Feature flags and A/B experiments on Firebase Remote Config.
// - Every flag has a typed default here. The app works with the defaults when Remote Config is unreachable, off
//   device (tests, desktop, web) or before the first fetch: a missing or malformed remote value never changes
//   behaviour.
// - Native only. Firebase A/B Testing assigns the variant through Remote Config, so experiments are created in the
//   Firebase console, not in code (docs/flutter/FIREBASE_CRASHLYTICS_REMOTE_CONFIG.md, docs/EXPERIMENTS.md).
// - Values are read once per launch (the ones fetched on the previous launch are activated at start-up, bounded to
//   [kRemoteConfigStartupBudget]) so a screen never changes variant while it is open. New values are fetched in
//   the background and used from the next launch.
// - Flags only switch presentation (default plan, which steps are shown). Prices, entitlements, medical content
//   and safety copy are never controlled from here.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../native/purchases/purchases_providers.dart' show analyticsSinkProvider;

/// Flag keys (`FlagKey`).
abstract final class RemoteFlag {
  /// Plan pre-selected on the paywall: `yearly` | `monthly`.
  static const String paywallDefaultPlan = 'paywall_default_plan';

  /// Paywall experiment label reported with exposures (`control` = no experiment).
  static const String paywallVariant = 'paywall_variant';

  /// `short` hides the separate Premium features step in onboarding (results → paywall).
  static const String onboardingVariant = 'onboarding_variant';

  /// `true` shows the pregnancy milestones (tests, vaccine, scans, bag, due date) in the bump home's "Qarşıda" list.
  /// On by default since 23 Dec 2026 (owner decision). The server can still send `false` as a kill switch
  /// (texts: features/home/bump/pregnancy_milestones.dart).
  static const String pregnancyMilestonesEnabled = 'pregnancy_milestones_enabled';

  /// `false` turns the New Year touches off at once (they also need the 22 Dec – 7 Jan window, Baku time;
  /// features/seasonal/new_year.dart).
  static const String seasonalNewYear = 'seasonal_new_year';
}

/// `FLAG_DEFAULTS`.
const Map<String, String> kRemoteFlagDefaults = {
  RemoteFlag.paywallDefaultPlan: 'yearly',
  RemoteFlag.paywallVariant: 'control',
  RemoteFlag.onboardingVariant: 'control',
  RemoteFlag.pregnancyMilestonesEnabled: 'true',
  RemoteFlag.seasonalNewYear: 'true',
};

final RegExp _variantLabel = RegExp(r'^[a-z0-9_]{1,40}$');

/// `ALLOWED`: anything else from the server falls back to the default.
bool _allowed(String key, String value) => switch (key) {
      RemoteFlag.paywallDefaultPlan => value == 'yearly' || value == 'monthly',
      RemoteFlag.paywallVariant => _variantLabel.hasMatch(value),
      RemoteFlag.onboardingVariant => value == 'control' || value == 'short',
      RemoteFlag.pregnancyMilestonesEnabled => value == 'true' || value == 'false',
      RemoteFlag.seasonalNewYear => value == 'true' || value == 'false',
      _ => false,
    };

/// `sanitizeFlag(key, raw)`.
String sanitizeRemoteFlag(String key, String? raw) {
  final fallback = kRemoteFlagDefaults[key];
  if (fallback == null) throw ArgumentError.value(key, 'key', 'unknown remote flag');
  if (raw != null && raw.isNotEmpty && _allowed(key, raw)) return raw;
  return fallback;
}

/// The flag values of this launch.
@immutable
class RemoteFlags {
  const RemoteFlags._(this._values);
  RemoteFlags.of(Map<String, String?> raw) : _values = {for (final k in kRemoteFlagDefaults.keys) k: sanitizeRemoteFlag(k, raw[k])};

  static const RemoteFlags defaults = RemoteFlags._(kRemoteFlagDefaults);

  final Map<String, String> _values;

  String operator [](String key) => _values[key] ?? sanitizeRemoteFlag(key, null);

  /// `'yearly' | 'monthly'`.
  String get paywallDefaultPlan => this[RemoteFlag.paywallDefaultPlan];
  String get paywallVariant => this[RemoteFlag.paywallVariant];
  bool get shortOnboarding => this[RemoteFlag.onboardingVariant] == 'short';
  bool get pregnancyMilestonesEnabled => this[RemoteFlag.pregnancyMilestonesEnabled] == 'true';
  bool get seasonalNewYear => this[RemoteFlag.seasonalNewYear] == 'true';
}

/// Remote Config SDK calls (FlutterFire on device).
abstract interface class RemoteConfigPort {
  /// Settings + in-app defaults.
  Future<void> configure({required Duration fetchTimeout, required Duration minimumFetchInterval, required Map<String, String> defaults});

  /// Applies the values fetched on a previous launch.
  Future<void> activate();
  String getString(String key);

  /// Fetches new values for the next launch (not activated).
  Future<void> fetch();
}

/// `FETCH_TIMEOUT_S`.
const Duration kRemoteConfigFetchTimeout = Duration(seconds: 5);

/// `MIN_FETCH_INTERVAL_S` (Firebase recommends at least 12 h in production).
const Duration kRemoteConfigMinFetchInterval = Duration(hours: 12);

/// How long start-up may wait for the activated values (`Promise.race(…, 1500)`).
const Duration kRemoteConfigStartupBudget = Duration(milliseconds: 1500);

/// Logs `experiment_exposure` (consent is checked by the analytics service).
typedef ExposureLogger = void Function(String event, Map<String, Object?> params);

/// Module state of remoteConfig.ts for one app container.
class RemoteFlagsService {
  RemoteFlagsService({this.port, this.logExposure});

  /// Null = not available (defaults only).
  final RemoteConfigPort? port;
  final ExposureLogger? logExposure;
  RemoteFlags _flags = RemoteFlags.defaults;
  Future<void>? _started;
  final Set<String> _exposed = {};

  RemoteFlags get flags => _flags;

  /// `initRemoteConfig()`: activates the last fetched values and fetches new ones for the next launch. Never throws;
  /// safe to call more than once.
  Future<void> init() => _started ??= _init();

  Future<void> _init() async {
    final rc = port;
    if (rc == null) return;
    try {
      await rc.configure(
        fetchTimeout: kRemoteConfigFetchTimeout,
        minimumFetchInterval: kRemoteConfigMinFetchInterval,
        defaults: kRemoteFlagDefaults,
      );
      try {
        await rc.activate();
      } catch (_) {}
      final raw = <String, String?>{};
      for (final key in kRemoteFlagDefaults.keys) {
        try {
          raw[key] = rc.getString(key);
        } catch (_) {}
      }
      _flags = RemoteFlags.of(raw);
      unawaited(Future<void>.sync(rc.fetch).catchError((Object _) {}));
    } catch (_) {
      // Keep the defaults.
    }
  }

  /// [init] bounded to [budget]: start-up never waits longer; a late result still applies to screens opened later.
  Future<void> initBounded([Duration budget = kRemoteConfigStartupBudget]) =>
      init().timeout(budget, onTimeout: () {});

  /// `trackExposure(key, surface)`: one `experiment_exposure` per launch per flag, when the user actually sees it.
  void trackExposure(String key, String surface) {
    if (!_exposed.add(key)) return;
    try {
      logExposure?.call('experiment_exposure', {'flag': key, 'variant': _flags[key], 'surface': surface});
    } catch (_) {}
  }
}

/// The SDK. Null off device; FlutterFire inside the iOS / Android app (services/analytics/sdk_wiring.dart).
final remoteConfigPortProvider = Provider<RemoteConfigPort?>((ref) => null);

/// One service per app container (start-up awaits [RemoteFlagsService.initBounded] before the first screen).
final remoteFlagsServiceProvider = Provider<RemoteFlagsService>((ref) => RemoteFlagsService(
      port: ref.watch(remoteConfigPortProvider),
      // The analytics service at the app root (ServiceAnalyticsSink): consent-gated like every other event.
      logExposure: (event, params) => ref.read(analyticsSinkProvider).logEvent(event, params),
    ));
