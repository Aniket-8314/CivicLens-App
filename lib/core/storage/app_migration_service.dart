import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

/// Runs safely on every app startup to handle upgrades between versions
/// (e.g. v1.0.0+1 -> v1.1.0+2) without wiping user sessions, language,
/// theme, biometric setting, or queued offline drafts.
class AppMigrationService {
  static const _keyPrefsSchemaVersion = 'meta_prefs_schema_version';
  static const _keyLastAppVersion = 'meta_last_app_version';
  static const _keyLastBuildNumber = 'meta_last_build_number';
  static const _keyMigratedAt = 'meta_last_migrated_at';

  /// Returns true if the app was just updated from an older version/build.
  static Future<bool> runIfNeeded(SharedPreferences prefs) async {
    final prevSchema = prefs.getInt(_keyPrefsSchemaVersion) ?? 0;
    final prevBuild = prefs.getInt(_keyLastBuildNumber) ?? 0;
    final wasUpdated = prevBuild > 0 && prevBuild < AppConfig.buildNumber;

    // Step-by-step non-destructive preference migrations.
    if (prevSchema < 1) {
      // Initial defaults — only write if missing so existing data is untouched.
      if (!prefs.containsKey('settings_language_code')) {
        await prefs.setString('settings_language_code', 'en');
      }
      if (!prefs.containsKey('settings_dark_mode')) {
        await prefs.setBool('settings_dark_mode', false);
      }
      if (!prefs.containsKey('settings_biometric_lock')) {
        await prefs.setBool('settings_biometric_lock', false);
      }
    }

    // Future example when `prefsSchemaVersion` becomes 2:
    // if (prevSchema < 2) {
    //   // Safely rename or backfill new keys here without clearing old keys.
    // }

    await prefs.setInt(_keyPrefsSchemaVersion, AppConfig.prefsSchemaVersion);
    await prefs.setString(_keyLastAppVersion, AppConfig.appVersion);
    await prefs.setInt(_keyLastBuildNumber, AppConfig.buildNumber);
    if (prevSchema < AppConfig.prefsSchemaVersion || wasUpdated) {
      await prefs.setString(_keyMigratedAt, DateTime.now().toIso8601String());
    }

    return wasUpdated;
  }
}
