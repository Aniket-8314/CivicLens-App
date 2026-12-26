import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/storage/app_migration_service.dart';
import 'core/utils/app_strings.dart';

/// App entry point — equivalent of `frontend/src/main.jsx`.
///
/// Startup sequence:
/// 1. Ensure Flutter engine bindings are ready.
/// 2. Load SharedPreferences & run safe, non-destructive version migrations
///    (so upgrading from v1.0.0 -> v1.1.0 never wipes user data or drafts).
/// 3. Launch `ProviderScope` (Riverpod) with `CivicLensApp`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final justUpdated = await AppMigrationService.runIfNeeded(prefs);

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: CivicLensApp(justUpdated: justUpdated),
    ),
  );
}
