# Crashlytics, Remote Config and retention in the Flutter app

Same behaviour as the Capacitor app (`src/lib/crashlytics.ts`, `src/lib/remoteConfig.ts`,
`src/lib/analytics/activity.ts`). Flags, rules and the experiment process: `docs/EXPERIMENTS.md`.

## What the app does

| Area | Code | Behaviour |
| --- | --- | --- |
| Crashlytics | `app/lib/services/crashlytics/` | Collection is off natively (`FirebaseCrashlyticsCollectionEnabled` in Info.plist, `firebase_crashlytics_collection_enabled` in AndroidManifest). It is switched on only while the privacy consent allows analytics, and unsent reports are deleted when consent is withdrawn. Dart errors (zone, `PlatformDispatcher`, `FlutterError.onError`) and the crash reporter's auth / push reports are recorded as non-fatal errors, next to the `crash_reports` table. Only the account UUID is attached. Custom keys: `platform`, `app_version`, `app_language`. |
| Remote Config | `app/lib/services/remote_config/` | Flags `paywall_default_plan`, `paywall_variant`, `onboarding_variant` with the same defaults and allowed values as React. Values fetched on the previous launch are activated at start-up (bounded to 1.5 s), new values are fetched in the background for the next launch. `experiment_exposure` (`flag`, `variant`, `surface`) is logged once per launch through the analytics service. |
| Retention | `app/lib/services/analytics/activity.dart`, `activity_session.dart` | On open and resume, a signed-in user writes one `user_activity_days` row per Asia/Baku day (user id only, independent of analytics consent). `app_opened` (`launch` / `resume`, at most once per 30 min) goes through the consent-gated analytics service. |

Off device (tests, desktop) every SDK call is a no-op and the flags keep their defaults.

## Owner steps (Firebase console, not done from code)

1. **Crashlytics**: Firebase console, project, Crashlytics. Enable it for the iOS app (`com.atlasoon.anacan`) and the
   Android app. The first report appears after a release build runs on a device with analytics consent given.
2. **Remote Config parameters**: Remote Config, create the three parameters with these in-app defaults:

   | Key | Default | Allowed values |
   | --- | --- | --- |
   | `paywall_default_plan` | `yearly` | `yearly`, `monthly` |
   | `paywall_variant` | `control` | lowercase letters, digits, `_`, up to 40 characters |
   | `onboarding_variant` | `control` | `control`, `short` |

   Any other value is ignored by the app. Publish a template only after the team approves it.
3. **A/B Testing**: create experiments on these parameters as described in `docs/EXPERIMENTS.md`. Target both the
   iOS and Android apps so Flutter and Capacitor users are in the same experiment.
4. **BigQuery**: Project settings, Integrations, BigQuery. Link it and enable export for Google Analytics and
   Crashlytics (needed for cohort retention and crash analysis outside the console).
5. **Dart stack traces** (optional): store builds use `--obfuscate`. Native crashes are symbolicated from the dSYMs
   (uploaded by the `ios-flutter-store` workflow) and the R8 mapping (uploaded by the Crashlytics Gradle plugin).
   For readable Dart frames, upload the `flutter-symbols-*.zip` build artifact with the Firebase CLI
   (`firebase crashlytics:symbols:upload --app=<Firebase app id> <unzipped symbols folder>`).

## Build notes

- iOS uses Swift Package Manager (no Podfile): `flutter build` resolves `firebase-ios-sdk` itself, no `pod install`.
- Android: the Crashlytics Gradle plugin (`com.google.firebase.crashlytics`) is applied in
  `app/android/app/build.gradle.kts`.
- `flutter analyze` and `flutter test` block every Flutter store build (`codemagic.yaml`) and run on GitHub
  (`.github/workflows/flutter-ci.yml`).
