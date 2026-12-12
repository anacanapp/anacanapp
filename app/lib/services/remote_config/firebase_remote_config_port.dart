// Ported from: node_modules/@capacitor-firebase/remote-config (setSettings, setDefaults, activate, getString,
//              fetchConfig)
//
// [RemoteConfigPort] on firebase_remote_config. Firebase is initialised once per process through the push runtime
// ([FirebaseRuntime]); without the native config every call throws and the flags keep their defaults.
import 'package:firebase_remote_config/firebase_remote_config.dart';

import '../push/firebase_push_platform.dart' show FirebaseRuntime;
import 'remote_config.dart';

class FlutterFireRemoteConfig implements RemoteConfigPort {
  FlutterFireRemoteConfig({Future<void> Function()? ensureInitialized, FirebaseRemoteConfig Function()? instance})
      : _ensureInitialized = ensureInitialized ?? FirebaseRuntime.instance.ensureInitialized,
        _instance = instance ?? (() => FirebaseRemoteConfig.instance);

  final Future<void> Function() _ensureInitialized;
  final FirebaseRemoteConfig Function() _instance;

  @override
  Future<void> configure({required Duration fetchTimeout, required Duration minimumFetchInterval, required Map<String, String> defaults}) async {
    await _ensureInitialized();
    final rc = _instance();
    await rc.setConfigSettings(RemoteConfigSettings(fetchTimeout: fetchTimeout, minimumFetchInterval: minimumFetchInterval));
    await rc.setDefaults(defaults);
  }

  @override
  Future<void> activate() async => _instance().activate();

  @override
  String getString(String key) => _instance().getString(key);

  @override
  Future<void> fetch() => _instance().fetch();
}
