// Ported from: src/lib/remoteConfig.test.ts (defaults, sanitisation, activation before reads, background fetch,
//              one exposure per flag per launch), plus the 1.5 s start-up bound of src/bootstrap-app.tsx
import 'dart:async';

import 'package:anacan/services/remote_config/remote_config.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeRemoteConfig implements RemoteConfigPort {
  FakeRemoteConfig([this.values = const {}]);
  final Map<String, String> values;
  final List<String> calls = [];
  Completer<void>? configureGate;
  bool failActivate = false, failFetch = false, failConfigure = false;
  Map<String, String>? defaults;

  @override
  Future<void> configure({required Duration fetchTimeout, required Duration minimumFetchInterval, required Map<String, String> defaults}) async {
    calls.add('configure:${fetchTimeout.inSeconds}s/${minimumFetchInterval.inHours}h');
    this.defaults = defaults;
    if (failConfigure) throw StateError('no firebase');
    await configureGate?.future;
  }

  @override
  Future<void> activate() async {
    calls.add('activate');
    if (failActivate) throw StateError('activate');
  }

  @override
  String getString(String key) {
    calls.add('get:$key');
    return values[key] ?? defaults?[key] ?? '';
  }

  @override
  Future<void> fetch() async {
    calls.add('fetch');
    if (failFetch) throw StateError('offline');
  }
}

void main() {
  test('defaults match the React flags', () {
    expect(kRemoteFlagDefaults, {
      'paywall_default_plan': 'yearly',
      'paywall_variant': 'control',
      'onboarding_variant': 'control',
      'pregnancy_milestones_enabled': 'true',
      // Flutter only: the New Year touches (features/seasonal/new_year.dart).
      'seasonal_new_year': 'true',
    });
    expect(RemoteFlags.defaults.paywallDefaultPlan, 'yearly');
    expect(RemoteFlags.defaults.shortOnboarding, isFalse);
    expect(RemoteFlags.defaults.pregnancyMilestonesEnabled, isTrue);
  });

  test('the New Year touches are on unless the server sends exactly "false"', () {
    expect(RemoteFlags.of({'seasonal_new_year': 'false'}).seasonalNewYear, isFalse);
    expect(RemoteFlags.of({'seasonal_new_year': 'no'}).seasonalNewYear, isTrue);
    expect(RemoteFlags.defaults.seasonalNewYear, isTrue);
  });

  test('pregnancy milestones are on unless the server sends exactly "false"', () {
    expect(sanitizeRemoteFlag('pregnancy_milestones_enabled', 'false'), 'false');
    expect(sanitizeRemoteFlag('pregnancy_milestones_enabled', 'FALSE'), 'true');
    expect(sanitizeRemoteFlag('pregnancy_milestones_enabled', '1'), 'true');
    expect(sanitizeRemoteFlag('pregnancy_milestones_enabled', null), 'true');
    expect(RemoteFlags.of({'pregnancy_milestones_enabled': 'false'}).pregnancyMilestonesEnabled, isFalse);
    expect(RemoteFlags.of({'pregnancy_milestones_enabled': 'yes'}).pregnancyMilestonesEnabled, isTrue);
  });

  test('sanitises every value to its allowed set', () {
    expect(sanitizeRemoteFlag('paywall_default_plan', 'monthly'), 'monthly');
    expect(sanitizeRemoteFlag('paywall_default_plan', 'lifetime'), 'yearly');
    expect(sanitizeRemoteFlag('paywall_default_plan', ''), 'yearly');
    expect(sanitizeRemoteFlag('paywall_default_plan', null), 'yearly');
    expect(sanitizeRemoteFlag('paywall_variant', 'price_test_2'), 'price_test_2');
    expect(sanitizeRemoteFlag('paywall_variant', 'Price Test'), 'control');
    expect(sanitizeRemoteFlag('paywall_variant', 'a' * 41), 'control');
    expect(sanitizeRemoteFlag('onboarding_variant', 'short'), 'short');
    expect(sanitizeRemoteFlag('onboarding_variant', 'long'), 'control');
    expect(() => sanitizeRemoteFlag('unknown', 'x'), throwsArgumentError);
  });

  test('keeps the defaults without the SDK', () async {
    final service = RemoteFlagsService();
    await service.init();
    expect(service.flags.paywallDefaultPlan, 'yearly');
  });

  test('activates the last fetched values before reading, then fetches in the background', () async {
    final rc = FakeRemoteConfig({'paywall_default_plan': 'monthly', 'onboarding_variant': 'short', 'paywall_variant': 'BAD!'});
    final service = RemoteFlagsService(port: rc);
    await service.init();
    await pumpEventQueue();
    expect(rc.calls.first, 'configure:5s/12h');
    expect(rc.calls[1], 'activate');
    expect(rc.calls.last, 'fetch');
    expect(rc.defaults, kRemoteFlagDefaults);
    expect(service.flags.paywallDefaultPlan, 'monthly');
    expect(service.flags.shortOnboarding, isTrue);
    expect(service.flags.paywallVariant, 'control');
    // Safe to call again: one start-up per launch.
    await service.init();
    expect(rc.calls.where((c) => c == 'activate'), hasLength(1));
  });

  test('never throws: activation or fetch failures keep cached / default values', () async {
    final rc = FakeRemoteConfig({'paywall_default_plan': 'monthly'})
      ..failActivate = true
      ..failFetch = true;
    final service = RemoteFlagsService(port: rc);
    await service.init();
    await pumpEventQueue();
    expect(service.flags.paywallDefaultPlan, 'monthly');

    final broken = RemoteFlagsService(port: FakeRemoteConfig({'paywall_default_plan': 'monthly'})..failConfigure = true);
    await broken.init();
    expect(broken.flags.paywallDefaultPlan, 'yearly');
  });

  testWidgets('start-up waits at most 1.5 s', (tester) async {
    final rc = FakeRemoteConfig({'paywall_default_plan': 'monthly'})..configureGate = Completer<void>();
    final service = RemoteFlagsService(port: rc);
    var done = false;
    unawaited(service.initBounded().then((_) => done = true));
    await tester.pump(const Duration(milliseconds: 1499));
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(done, isTrue);
    expect(service.flags.paywallDefaultPlan, 'yearly');
    // A late answer still applies to screens opened afterwards.
    rc.configureGate!.complete();
    await tester.pump();
    expect(service.flags.paywallDefaultPlan, 'monthly');
  });

  test('logs one experiment_exposure per flag per launch', () async {
    final logged = <(String, Map<String, Object?>)>[];
    final service = RemoteFlagsService(port: FakeRemoteConfig({'onboarding_variant': 'short'}), logExposure: (e, p) => logged.add((e, p)));
    await service.init();
    service.trackExposure(RemoteFlag.onboardingVariant, 'onboarding');
    service.trackExposure(RemoteFlag.onboardingVariant, 'onboarding');
    service.trackExposure(RemoteFlag.paywallDefaultPlan, 'paywall');
    expect(logged.map((e) => e.$1), ['experiment_exposure', 'experiment_exposure']);
    expect(logged.map((e) => e.$2), [
      {'flag': 'onboarding_variant', 'variant': 'short', 'surface': 'onboarding'},
      {'flag': 'paywall_default_plan', 'variant': 'yearly', 'surface': 'paywall'},
    ]);
  });
}
