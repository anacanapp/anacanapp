// Ported from: the initCrashlytics / subscribePrivacyConsent wiring of src/lib/crashlytics.ts and
//              src/bootstrap-app.tsx: the stored privacy decision drives collection, a later withdrawal deletes
//              unsent reports, and the crash reporter mirrors into Crashlytics only while the host is mounted.
import 'package:anacan/app/crash_reporter.dart';
import 'package:anacan/core/auth/auth_providers.dart' show authUserProvider;
import 'package:anacan/core/data/privacy_consent.dart';
import 'package:anacan/services/crashlytics/crashlytics_providers.dart';
import 'package:anacan/state/local_store.dart';
import 'package:anacan/state/persisted_store.dart' show localStoreProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'crashlytics_test.dart' show FakeCrashlytics;

void main() {
  testWidgets('follows the analytics consent and clears the mirror on unmount', (tester) async {
    final store = LocalStore.memory();
    final port = FakeCrashlytics();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        crashlyticsPortProvider.overrideWithValue(port),
        authUserProvider.overrideWithValue(null),
      ],
      child: const Directionality(textDirection: TextDirection.ltr, child: CrashlyticsHost()),
    ));
    await tester.pump();
    expect(port.calls.first, 'enabled:false');
    expect(port.calls, contains('user:'));
    expect(port.calls.where((c) => c.startsWith('key:')).map((c) => c.split('=').first), containsAll(['key:platform', 'key:app_language']));
    expect(CrashReporting.crashlytics, isNotNull);

    store.writeJson(kPrivacyConsentKey, {'analytics': true, 'ads': false, 'attribution': false, 'decidedAt': '2026-12-12T10:00:00Z'});
    await tester.pump();
    expect(port.calls.last, 'enabled:true');
    CrashReporting.reportUncaught(StateError('boom'), StackTrace.current);
    await tester.pump();
    expect(port.errors.single.$3, 'uncaught_error');

    store.writeJson(kPrivacyConsentKey, {'analytics': false, 'ads': false, 'attribution': false, 'decidedAt': '2026-12-12T11:00:00Z'});
    await tester.pump();
    expect(port.calls.sublist(port.calls.length - 2), ['enabled:false', 'delete']);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(CrashReporting.crashlytics, isNull);
    // The LocalStore's debounced write.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('installs nothing without the SDK', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [localStoreProvider.overrideWithValue(LocalStore.memory()), authUserProvider.overrideWithValue(null)],
      child: const Directionality(textDirection: TextDirection.ltr, child: CrashlyticsHost()),
    ));
    expect(CrashReporting.crashlytics, isNull);
  });
}
