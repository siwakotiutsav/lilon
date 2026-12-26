import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/language_models.dart';
import '../models/user_progress_models.dart';
import '../utils/platform_support.dart';

class DatabaseService {
  // Keep existing DB filename so upgrading users retain 100% of local progress!
  static const _dbName = 'spanish_lingo_offline.db';
  static const int schemaVersion = 4;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    PlatformSupport.initializeDatabaseFactory();
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);
    _db = await openDatabase(
      fullPath,
      version: schemaVersion,
      onCreate: onCreateSchema,
      onUpgrade: onUpgradeSchema,
    );
    return _db!;
  }

  /// Exposed cleanly so migration tests can validate v1/v2/v3 -> v4 upgrades.
  static Future<void> onCreateSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE user_profile (
        id INTEGER PRIMARY KEY,
        total_xp INTEGER NOT NULL DEFAULT 0,
        current_streak INTEGER NOT NULL DEFAULT 0,
        longest_streak INTEGER NOT NULL DEFAULT 0,
        last_active_date TEXT,
        daily_goal_xp INTEGER NOT NULL DEFAULT 50,
        total_answered INTEGER NOT NULL DEFAULT 0,
        total_correct INTEGER NOT NULL DEFAULT 0,
        dark_mode INTEGER NOT NULL DEFAULT 0,
        tts_locale TEXT NOT NULL DEFAULT 'es-MX',
        haptics_enabled INTEGER NOT NULL DEFAULT 1,
        last_section_index INTEGER NOT NULL DEFAULT 0,
        last_unit_id TEXT,
        streak_freezes INTEGER NOT NULL DEFAULT 2,
        last_freeze_used_date TEXT,
        avatar_id TEXT NOT NULL DEFAULT 'adult_female',
        hint_nudge_dismissed INTEGER NOT NULL DEFAULT 0,
        interface_language TEXT NOT NULL DEFAULT 'en',
        known_language TEXT NOT NULL DEFAULT 'en',
        active_language_id TEXT NOT NULL DEFAULT 'es',
        active_dialect_id TEXT NOT NULL DEFAULT 'es-MX',
        primary_language_id TEXT NOT NULL DEFAULT 'es',
        onboarding_completed INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE daily_activity (
        date TEXT PRIMARY KEY,
        xp INTEGER NOT NULL DEFAULT 0,
        lessons_completed INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE lesson_progress (
        lesson_id TEXT PRIMARY KEY,
        language_id TEXT NOT NULL DEFAULT 'es',
        completed_count INTEGER NOT NULL DEFAULT 0,
        best_accuracy REAL NOT NULL DEFAULT 0,
        last_completed_at INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE srs_vocab (
        vocab_id TEXT PRIMARY KEY,
        language_id TEXT NOT NULL DEFAULT 'es',
        unit_id TEXT NOT NULL DEFAULT '',
        ease_factor REAL NOT NULL DEFAULT 2.5,
        interval_days INTEGER NOT NULL DEFAULT 0,
        repetitions INTEGER NOT NULL DEFAULT 0,
        next_review_at INTEGER NOT NULL DEFAULT 0,
        correct_count INTEGER NOT NULL DEFAULT 0,
        wrong_count INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await _createActiveSessionTable(db);
    await _createSeenWordsTable(db);
    await _createEnrolledLanguagesTable(db);
    await _createInstalledPacksTable(db);

    await db.insert('user_profile', const UserProfile().toMap());
  }

  static Future<void> onUpgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _safeAddColumn(
        db,
        'user_profile',
        'last_section_index INTEGER NOT NULL DEFAULT 0',
      );
      await _safeAddColumn(db, 'user_profile', 'last_unit_id TEXT');
      await _safeAddColumn(
        db,
        'user_profile',
        'streak_freezes INTEGER NOT NULL DEFAULT 2',
      );
      await _safeAddColumn(
        db,
        'user_profile',
        'last_freeze_used_date TEXT',
      );
      await _createActiveSessionTable(db);
    }
    if (oldVersion < 3) {
      await _safeAddColumn(
        db,
        'user_profile',
        "avatar_id TEXT NOT NULL DEFAULT 'adult_female'",
      );
      await _safeAddColumn(
        db,
        'user_profile',
        'hint_nudge_dismissed INTEGER NOT NULL DEFAULT 0',
      );
      await _createSeenWordsTable(db);
    }
    if (oldVersion < 4) {
      // Preserve existing Spanish learners seamlessly with onboarding already completed!
      await _safeAddColumn(
        db,
        'user_profile',
        "interface_language TEXT NOT NULL DEFAULT 'en'",
      );
      await _safeAddColumn(
        db,
        'user_profile',
        "known_language TEXT NOT NULL DEFAULT 'en'",
      );
      await _safeAddColumn(
        db,
        'user_profile',
        "active_language_id TEXT NOT NULL DEFAULT 'es'",
      );
      await _safeAddColumn(
        db,
        'user_profile',
        "active_dialect_id TEXT NOT NULL DEFAULT 'es-MX'",
      );
      await _safeAddColumn(
        db,
        'user_profile',
        "primary_language_id TEXT NOT NULL DEFAULT 'es'",
      );
      await _safeAddColumn(
        db,
        'user_profile',
        'onboarding_completed INTEGER NOT NULL DEFAULT 1',
      );
      await _safeAddColumn(
        db,
        'lesson_progress',
        "language_id TEXT NOT NULL DEFAULT 'es'",
      );
      await _safeAddColumn(
        db,
        'srs_vocab',
        "language_id TEXT NOT NULL DEFAULT 'es'",
      );
      await _safeAddColumn(
        db,
        'seen_words',
        "language_id TEXT NOT NULL DEFAULT 'es'",
      );
      await _safeAddColumn(
        db,
        'active_lesson_session',
        "language_id TEXT NOT NULL DEFAULT 'es'",
      );

      await _createEnrolledLanguagesTable(db);
      await _createInstalledPacksTable(db);

      // Seed existing Spanish enrollment preserving prior XP/accuracy/position
      final rows = await db.query('user_profile', where: 'id = 1', limit: 1);
      if (rows.isNotEmpty) {
        final pMap = rows.first;
        await db.insert(
          'enrolled_languages',
          EnrolledLanguage(
            languageId: 'es',
            dialectId: (pMap['tts_locale'] as String?) ?? 'es-MX',
            isPrimary: true,
            enrolledAt: DateTime.now().millisecondsSinceEpoch,
            lastSectionIndex: (pMap['last_section_index'] as int?) ?? 0,
            lastUnitId: pMap['last_unit_id'] as String?,
            totalXp: (pMap['total_xp'] as int?) ?? 0,
            totalAnswered: (pMap['total_answered'] as int?) ?? 0,
            totalCorrect: (pMap['total_correct'] as int?) ?? 0,
          ).toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    }
  }

  static Future<void> _createActiveSessionTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS active_lesson_session (
        id INTEGER PRIMARY KEY,
        language_id TEXT NOT NULL DEFAULT 'es',
        unit_id TEXT NOT NULL,
        lesson_id TEXT NOT NULL,
        phase TEXT NOT NULL,
        current_index INTEGER NOT NULL DEFAULT 0,
        answered_correctly TEXT NOT NULL DEFAULT '[]',
        answered_incorrectly TEXT NOT NULL DEFAULT '[]',
        retry_exercise_ids TEXT NOT NULL DEFAULT '[]',
        session_xp_earned INTEGER NOT NULL DEFAULT 0,
        last_updated INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _createSeenWordsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS seen_words (
        word_key TEXT PRIMARY KEY,
        language_id TEXT NOT NULL DEFAULT 'es',
        vocab_id TEXT NOT NULL DEFAULT '',
        seen_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _createEnrolledLanguagesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS enrolled_languages (
        language_id TEXT PRIMARY KEY,
        dialect_id TEXT NOT NULL,
        is_primary INTEGER NOT NULL DEFAULT 0,
        enrolled_at INTEGER NOT NULL DEFAULT 0,
        last_section_index INTEGER NOT NULL DEFAULT 0,
        last_unit_id TEXT,
        total_xp INTEGER NOT NULL DEFAULT 0,
        total_answered INTEGER NOT NULL DEFAULT 0,
        total_correct INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _createInstalledPacksTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS installed_language_packs (
        language_id TEXT PRIMARY KEY,
        dialect_id TEXT NOT NULL,
        version TEXT NOT NULL,
        size_bytes INTEGER NOT NULL DEFAULT 0,
        sha256 TEXT NOT NULL DEFAULT '',
        installed_at INTEGER NOT NULL DEFAULT 0,
        local_path TEXT NOT NULL DEFAULT ''
      )
    ''');
  }

  static Future<void> _safeAddColumn(
    Database db,
    String table,
    String columnDef,
  ) async {
    try {
      await db.execute('ALTER TABLE $table ADD COLUMN $columnDef');
    } catch (_) {
      // Column already exists
    }
  }

  Future<UserProfile> loadProfile() async {
    final db = await database;
    final rows = await db.query('user_profile', where: 'id = 1', limit: 1);
    if (rows.isEmpty) {
      const profile = UserProfile();
      await db.insert('user_profile', profile.toMap());
      return profile;
    }
    return UserProfile.fromMap(rows.first);
  }

  Future<void> saveProfile(UserProfile profile) async {
    final db = await database;
    await db.insert(
      'user_profile',
      profile.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, EnrolledLanguage>> loadEnrolledLanguages() async {
    final db = await database;
    final rows = await db.query('enrolled_languages');
    final map = <String, EnrolledLanguage>{};
    for (final row in rows) {
      final item = EnrolledLanguage.fromMap(row);
      map[item.languageId] = item;
    }
    return map;
  }

  Future<void> saveEnrolledLanguage(EnrolledLanguage enrolled) async {
    final db = await database;
    await db.insert(
      'enrolled_languages',
      enrolled.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, InstalledLanguagePack>> loadInstalledLanguagePacks() async {
    final db = await database;
    final rows = await db.query('installed_language_packs');
    final map = <String, InstalledLanguagePack>{};
    for (final row in rows) {
      final item = InstalledLanguagePack.fromMap(row);
      map[item.languageId] = item;
    }
    return map;
  }

  Future<void> saveInstalledLanguagePack(InstalledLanguagePack pack) async {
    final db = await database;
    await db.insert(
      'installed_language_packs',
      pack.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Removes only the installed pack registry entry — NEVER deletes the user's
  /// learning progress, XP, SRS records, or completed lessons!
  Future<void> deleteInstalledLanguagePack(String languageId) async {
    final db = await database;
    await db.delete(
      'installed_language_packs',
      where: 'language_id = ?',
      whereArgs: [languageId],
    );
  }

  Future<ActiveLessonSession?> loadActiveLessonSession({
    String? languageId,
  }) async {
    final db = await database;
    final rows = await db.query(
      'active_lesson_session',
      where: 'id = 1',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final session = ActiveLessonSession.fromMap(rows.first);
    if (session.lessonId.isEmpty) return null;
    if (languageId != null && session.languageId != languageId) return null;
    return session;
  }

  Future<void> saveActiveLessonSession(ActiveLessonSession session) async {
    final db = await database;
    await db.insert(
      'active_lesson_session',
      session.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clearActiveLessonSession() async {
    final db = await database;
    await db.delete('active_lesson_session');
  }

  Future<Map<String, SeenWord>> loadSeenWords({String? languageId}) async {
    final db = await database;
    final rows = languageId == null
        ? await db.query('seen_words')
        : await db.query(
            'seen_words',
            where: 'language_id = ?',
            whereArgs: [languageId],
          );
    final map = <String, SeenWord>{};
    for (final row in rows) {
      final item = SeenWord.fromMap(row);
      if (item.wordKey.isNotEmpty) {
        map[item.wordKey] = item;
      }
    }
    return map;
  }

  Future<void> saveSeenWordsBatch(List<SeenWord> words) async {
    if (words.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final w in words) {
      if (w.wordKey.isEmpty) continue;
      batch.insert(
        'seen_words',
        w.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<Map<String, DailyActivity>> loadDailyActivities() async {
    final db = await database;
    final rows = await db.query('daily_activity');
    final map = <String, DailyActivity>{};
    for (final row in rows) {
      final item = DailyActivity.fromMap(row);
      map[item.date] = item;
    }
    return map;
  }

  Future<void> saveDailyActivity(DailyActivity activity) async {
    final db = await database;
    await db.insert(
      'daily_activity',
      activity.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, LessonProgress>> loadLessonProgress({
    String? languageId,
  }) async {
    final db = await database;
    final rows = languageId == null
        ? await db.query('lesson_progress')
        : await db.query(
            'lesson_progress',
            where: 'language_id = ?',
            whereArgs: [languageId],
          );
    final map = <String, LessonProgress>{};
    for (final row in rows) {
      final item = LessonProgress.fromMap(row);
      map[item.lessonId] = item;
    }
    return map;
  }

  Future<void> saveLessonProgress(LessonProgress progress) async {
    final db = await database;
    await db.insert(
      'lesson_progress',
      progress.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, SrsRecord>> loadSrsRecords({String? languageId}) async {
    final db = await database;
    final rows = languageId == null
        ? await db.query('srs_vocab')
        : await db.query(
            'srs_vocab',
            where: 'language_id = ?',
            whereArgs: [languageId],
          );
    final map = <String, SrsRecord>{};
    for (final row in rows) {
      final item = SrsRecord.fromMap(row);
      map[item.vocabId] = item;
    }
    return map;
  }

  Future<void> saveSrsRecord(SrsRecord record) async {
    final db = await database;
    await db.insert(
      'srs_vocab',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveSrsRecordsBatch(List<SrsRecord> records) async {
    if (records.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final r in records) {
      batch.insert(
        'srs_vocab',
        r.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<String> exportBackupJson() async {
    final db = await database;
    final profile = await loadProfile();
    final activeSession = await loadActiveLessonSession();
    final activities = await db.query('daily_activity');
    final lessons = await db.query('lesson_progress');
    final srs = await db.query('srs_vocab');
    final seenWords = await db.query('seen_words');
    final enrolled = await db.query('enrolled_languages');
    final installed = await db.query('installed_language_packs');

    final payload = {
      'app': 'lilon',
      'legacy_app_id': 'spanish_lingo_offline',
      'schema_version': schemaVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'user_profile': profile.toMap(),
      'active_lesson_session': activeSession?.toMap(),
      'daily_activity': activities,
      'lesson_progress': lessons,
      'srs_vocab': srs,
      'seen_words': seenWords,
      'enrolled_languages': enrolled,
      'installed_language_packs': installed,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<String> saveBackupToFile() async {
    final jsonStr = await exportBackupJson();
    final dir = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final file = File(p.join(dir.path, 'lilon_backup_$stamp.json'));
    await file.writeAsString(jsonStr, flush: true);
    return file.path;
  }

  Future<List<File>> listLocalBackupFiles() async {
    final dir = await getApplicationDocumentsDirectory();
    if (!await dir.exists()) return [];
    final files = dir.listSync().whereType<File>().where((f) {
      final name = p.basename(f.path);
      return name.startsWith('lilon_backup_') ||
          name.startsWith('spanishlingo_backup_');
    }).toList();
    files.sort(
      (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
    );
    return files;
  }

  /// Backward-compatible JSON restore: handles v1/v2/v3 SpanishLingo and v4 LILON backups.
  Future<void> importBackupJson(String jsonString) async {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup must be a JSON object.');
    }
    final appTag = decoded['app'];
    if (appTag != 'lilon' && appTag != 'spanish_lingo_offline') {
      throw const FormatException('Unrecognized backup format.');
    }

    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('user_profile');
      await txn.delete('daily_activity');
      await txn.delete('lesson_progress');
      await txn.delete('srs_vocab');
      await txn.delete('active_lesson_session');
      await txn.delete('seen_words');
      await txn.delete('enrolled_languages');
      await txn.delete('installed_language_packs');

      final profileMap = decoded['user_profile'] as Map<String, dynamic>?;
      if (profileMap != null) {
        final safeProfile = UserProfile.fromMap(profileMap)
            .copyWith(onboardingCompleted: true)
            .toMap();
        await txn.insert('user_profile', safeProfile);
      } else {
        await txn.insert('user_profile', const UserProfile().toMap());
      }

      final sessionMap =
          decoded['active_lesson_session'] as Map<String, dynamic>?;
      if (sessionMap != null) {
        final session = ActiveLessonSession.fromMap(sessionMap);
        if (session.lessonId.isNotEmpty) {
          await txn.insert('active_lesson_session', session.toMap());
        }
      }

      for (final row in (decoded['daily_activity'] as List<dynamic>? ?? [])) {
        final item = DailyActivity.fromMap(row as Map<String, dynamic>);
        await txn.insert('daily_activity', item.toMap());
      }

      for (final row in (decoded['lesson_progress'] as List<dynamic>? ?? [])) {
        final item = LessonProgress.fromMap(row as Map<String, dynamic>);
        await txn.insert('lesson_progress', item.toMap());
      }

      for (final row in (decoded['srs_vocab'] as List<dynamic>? ?? [])) {
        final item = SrsRecord.fromMap(row as Map<String, dynamic>);
        await txn.insert('srs_vocab', item.toMap());
      }

      for (final row in (decoded['seen_words'] as List<dynamic>? ?? [])) {
        final item = SeenWord.fromMap(row as Map<String, dynamic>);
        if (item.wordKey.isNotEmpty) {
          await txn.insert(
            'seen_words',
            item.toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }

      for (final row
          in (decoded['enrolled_languages'] as List<dynamic>? ?? [])) {
        final item = EnrolledLanguage.fromMap(row as Map<String, dynamic>);
        await txn.insert(
          'enrolled_languages',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final row
          in (decoded['installed_language_packs'] as List<dynamic>? ?? [])) {
        final item =
            InstalledLanguagePack.fromMap(row as Map<String, dynamic>);
        await txn.insert(
          'installed_language_packs',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> resetAllProgress() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('daily_activity');
      await txn.delete('lesson_progress');
      await txn.delete('srs_vocab');
      await txn.delete('active_lesson_session');
      await txn.delete('seen_words');
      await txn.delete('enrolled_languages');
      await txn.insert(
        'user_profile',
        const UserProfile(onboardingCompleted: true).toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }
}
