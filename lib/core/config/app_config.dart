/// Central runtime configuration for CivicLens Android.
///
/// No backend URLs or API keys are hardcoded in source code.
/// Pass them privately at build/run time using either:
///   1) A gitignored local file (recommended):
///      flutter run --dart-define-from-file=env.json
///   2) CLI flags:
///      flutter run --dart-define=API_URL=https://... --dart-define=API_KEY=...
class AppConfig {
  AppConfig._();

  static const String appName = 'CivicLens';
  static const String developerName = 'Aniket';
  static const String androidPackageId = 'com.civiclens.app';

  /// Matches `version` in pubspec.yaml — always bump `+BUILD_NUMBER` on updates.
  static const String appVersion = '1.2.1';
  static const int buildNumber = 4;

  /// Incremented only when local SharedPreferences structure changes.
  static const int prefsSchemaVersion = 1;

  /// Incremented only when local SQLite tables/columns change.
  static const int dbSchemaVersion = 3;

  /// Supplied at build time via `--dart-define` / `--dart-define-from-file`.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: '',
  );

  /// Supplied at build time via `--dart-define` / `--dart-define-from-file`.
  static const String apiKey = String.fromEnvironment(
    'API_KEY',
    defaultValue: '',
  );

  /// Optional public GitHub repo (`owner/repo`) for free in-app update checks
  /// via GitHub Releases. Leave empty to disable automatic update checks.
  static const String updateRepo = String.fromEnvironment(
    'UPDATE_REPO',
    defaultValue: '',
  );

  /// Default map center.
  static const double defaultLat = 25.5358;
  static const double defaultLng = 84.8511;

  static const int pageSize = 20;
  static const double duplicateRadiusMeters = 250.0;
  static const int maxImageBytes = 5 * 1024 * 1024; // 5 MB

  /// SLA target hours per category.
  static const Map<String, int> slaTargetHours = {
    'Electricity': 24,
    'Water': 48,
    'Sanitation': 48,
    'Road': 72,
  };
}
