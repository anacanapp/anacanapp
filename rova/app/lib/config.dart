/// Backend settings are passed at build time:
///   flutter build ipa --dart-define=ROVA_API_URL=... --dart-define=ROVA_COGNITO_REGION=...
///   --dart-define=ROVA_COGNITO_CLIENT_ID=...
/// Without them the app runs on-device only (no account, no AI chat).
class Config {
  static const apiUrl = String.fromEnvironment('ROVA_API_URL');
  static const cognitoRegion = String.fromEnvironment('ROVA_COGNITO_REGION', defaultValue: 'eu-central-1');
  static const cognitoClientId = String.fromEnvironment('ROVA_COGNITO_CLIENT_ID');

  static bool get cloudConfigured => apiUrl.isNotEmpty && cognitoClientId.isNotEmpty;

  static String get apiBase => apiUrl.endsWith('/') ? apiUrl.substring(0, apiUrl.length - 1) : apiUrl;
}
