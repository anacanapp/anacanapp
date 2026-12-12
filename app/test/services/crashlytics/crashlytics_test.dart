// Ported from: src/lib/crashlytics.test.ts (consent gating, deletion on withdrawal, non-personal keys, user id),
//              plus the crash reporter → Crashlytics mirror of src/lib/crashReporter.ts
import 'package:anacan/app/crash_reporter.dart';
import 'package:anacan/services/crashlytics/crashlytics.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeCrashlytics implements CrashlyticsPort {
  final List<String> calls = [];
  final List<(Object, StackTrace?, String)> errors = [];
  bool fail = false;

  void _maybeFail() {
    if (fail) throw StateError('sdk unavailable');
  }

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    _maybeFail();
    calls.add('enabled:$enabled');
  }

  @override
  Future<void> deleteUnsentReports() async {
    _maybeFail();
    calls.add('delete');
  }

  @override
  Future<void> setCustomKey(String key, String value) async {
    _maybeFail();
    calls.add('key:$key=$value');
  }

  @override
  Future<void> setUserIdentifier(String identifier) async {
    _maybeFail();
    calls.add('user:$identifier');
  }

  @override
  Future<void> log(String message) async {
    _maybeFail();
    calls.add('log:$message');
  }

  @override
  Future<void> recordError(Object exception, StackTrace? stack, {required String reason}) async {
    _maybeFail();
    errors.add((exception, stack, reason));
  }
}

CrashReport report(String message, [String type = 'uncaught_error', String? stack]) =>
    CrashReport(errorMessage: message, errorStack: stack, extraData: {'type': type});

void main() {
  late FakeCrashlytics port;
  late CrashlyticsController controller;
  var clock = 0;

  setUp(() {
    port = FakeCrashlytics();
    clock = 1000000;
    controller = CrashlyticsController(port, now: () => clock);
  });

  test('stays disabled and records nothing without analytics consent', () async {
    await controller.applyConsent(false);
    expect(port.calls, ['enabled:false']);
    controller.record(report('boom'));
    await controller.log('breadcrumb');
    await pumpEventQueue();
    expect(port.errors, isEmpty);
    expect(port.calls, ['enabled:false']);
  });

  test('enables on consent, records non-fatals, and deletes unsent reports on withdrawal', () async {
    await controller.applyConsent(false);
    await controller.applyConsent(true);
    expect(controller.enabled, isTrue);
    controller.record(report('boom', 'react_error_boundary', '#0 main (package:anacan/main.dart:1:2)'));
    await pumpEventQueue();
    expect(port.errors, hasLength(1));
    final (error, stack, reason) = port.errors.single;
    expect(error.toString(), '[react_error_boundary] boom');
    expect(reason, 'react_error_boundary');
    expect(stack.toString(), contains('main.dart'));

    await controller.applyConsent(false);
    expect(port.calls, ['enabled:false', 'enabled:true', 'enabled:false', 'delete']);
    controller.record(report('after withdrawal'));
    await pumpEventQueue();
    expect(port.errors, hasLength(1));
  });

  test('does not delete reports when consent was never given, and repeats nothing for the same decision', () async {
    await controller.applyConsent(false);
    await controller.applyConsent(false);
    expect(port.calls, ['enabled:false']);
  });

  test('drops ignored messages and the same message within 30 s', () async {
    await controller.applyConsent(true);
    controller.record(report('Failed to fetch'));
    controller.record(report('boom'));
    controller.record(report('boom'));
    clock += CrashlyticsController.dedupeMs;
    controller.record(report('boom'));
    await pumpEventQueue();
    expect(port.errors.map((e) => e.$1.toString()), ['[uncaught_error] boom', '[uncaught_error] boom']);
  });

  test('sets only non-personal custom keys and the account UUID', () async {
    await controller.setKeys(platform: 'ios', appVersion: '60.0', language: 'nl');
    await controller.setUser('11111111-1111-4111-8111-111111111111');
    await controller.setUser(null);
    expect(port.calls, [
      'key:platform=ios',
      'key:app_version=60.0',
      'key:app_language=nl',
      'user:11111111-1111-4111-8111-111111111111',
      'user:',
    ]);
  });

  test('never throws when the SDK fails', () async {
    port.fail = true;
    await controller.applyConsent(true);
    await controller.setKeys(platform: 'android');
    await controller.setUser('u');
    controller.record(report('boom'));
    await pumpEventQueue();
    expect(port.errors, isEmpty);
  });

  group('CrashReporting mirror', () {
    tearDown(() {
      CrashReporting.crashlytics = null;
      CrashReporting.reporter = null;
    });

    test('framework, uncaught, auth and push reports reach Crashlytics with their kind', () async {
      await controller.applyConsent(true);
      CrashReporting.crashlytics = controller;
      CrashReporting.reportComponentCrash(StateError('layout'), stack: StackTrace.current);
      CrashReporting.reportUncaught(ArgumentError('bad'), StackTrace.current);
      CrashReporting.reportAuthError('google', Exception('token expired'));
      CrashReporting.reportAuthError('apple', Exception('User canceled'));
      CrashReporting.reportPushFailure('token', 'no token');
      await pumpEventQueue();
      expect(port.errors.map((e) => e.$3), ['react_error_boundary', 'uncaught_error', 'auth_error', 'push_delivery']);
      expect(port.errors[0].$2, isNotNull);
    });

    test('a failing mirror never breaks the crash reporter', () {
      CrashReporting.crashlytics = _ThrowingMirror();
      expect(() => CrashReporting.reportUncaught(StateError('x'), null), returnsNormally);
    });
  });
}

class _ThrowingMirror implements CrashMirror {
  @override
  void record(CrashReport report, {StackTrace? stack}) => throw StateError('mirror');
}
