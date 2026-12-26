import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../config/app_config.dart';

/// Local SQLite database strictly for offline resilience:
/// 1. `offline_drafts`: saves citizen reports (with local photo path) when
///    there is no internet and syncs them to FastAPI once reconnected.
/// 2. `cached_issues`: keeps the latest feed available offline.
///
/// Update safety: `onUpgrade` NEVER drops `offline_drafts` or `cached_issues`.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, 'civiclens_local.db');
    _db = await openDatabase(
      dbPath,
      version: AppConfig.dbSchemaVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return _db!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS offline_drafts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT NOT NULL,
        category TEXT NOT NULL,
        severity INTEGER NOT NULL DEFAULT 3,
        location_context TEXT NOT NULL DEFAULT 'General',
        landmark TEXT,
        reporter_contact TEXT,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        local_image_path TEXT,
        status TEXT NOT NULL DEFAULT 'pending',
        last_error TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cached_issues (
        issue_id INTEGER PRIMARY KEY,
        payload_json TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Preserve all existing offline drafts & cached issues across updates.
    await _onCreate(db, newVersion);
  }
}
