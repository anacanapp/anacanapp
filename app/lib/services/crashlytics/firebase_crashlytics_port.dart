// Ported from: node_modules/@capacitor-firebase/crashlytics (setEnabled, deleteUnsentReports, setCustomKey, setUserId,
//              log, recordException)
//
// [CrashlyticsPort] on firebase_crashlytics. Firebase is initialised once per process through the push runtime
// ([FirebaseRuntime]); without the native config every call throws and the controller swallows it.
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

import '../push/firebase_push_platform.dart' show FirebaseRuntime;
import 'crashlytics.dart';

class FlutterFireCrashlytics implements CrashlyticsPort {
  FlutterFireCrashlytics({Future<void> Function()? ensureInitialized, FirebaseCrashlytics Function()? instance})
      : _ensureInitialized = ensureInitialized ?? FirebaseRuntime.instance.ensureInitialized,
        _instance = instance ?? (() => FirebaseCrashlytics.instance);

  final Future<void> Function() _ensureInitialized;
  final FirebaseCrashlytics Function() _instance;

  Future<FirebaseCrashlytics> _crashlytics() async {
    await _ensureInitialized();
    return _instance();
  }

  @override
  Future<void> setCollectionEnabled(bool enabled) async => (await _crashlytics()).setCrashlyticsCollectionEnabled(enabled);

  @override
  Future<void> deleteUnsentReports() async => (await _crashlytics()).deleteUnsentReports();

  @override
  Future<void> setCustomKey(String key, String value) async => (await _crashlytics()).setCustomKey(key, value);

  @override
  Future<void> setUserIdentifier(String identifier) async => (await _crashlytics()).setUserIdentifier(identifier);

  @override
  Future<void> log(String message) async => (await _crashlytics()).log(message);

  @override
  Future<void> recordError(Object exception, StackTrace? stack, {required String reason}) async =>
      (await _crashlytics()).recordError(exception, stack, reason: reason, fatal: false, printDetails: false);
}
