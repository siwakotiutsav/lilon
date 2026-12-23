import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/user_progress_models.dart';

class DatabaseService {
  static const _dbName = 'spanish_lingo_offline.db';
  static const _dbVersion = 1;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);
    _db = await openDatabase(
      fullPath,
      version: _dbVersion,
      onCreate: (db, version) async {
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
            haptics_enabled INTEGER NOT NULL DEFAULT 1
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
            completed_count INTEGER NOT NULL DEFAULT 0,
            best_accuracy REAL NOT NULL DEFAULT 0,
            last_completed_at INTEGER NOT NULL DEFAULT 0
          )
        ''');

        await db.execute('''
          CREATE TABLE srs_vocab (
            vocab_id TEXT PRIMARY KEY,
            unit_id TEXT NOT NULL DEFAULT '',
            ease_factor REAL NOT NULL DEFAULT 2.5,
            interval_days INTEGER NOT NULL DEFAULT 0,
            repetitions INTEGER NOT NULL DEFAULT 0,
            next_review_at INTEGER NOT NULL DEFAULT 0,
            correct_count INTEGER NOT NULL DEFAULT 0,
            wrong_count INTEGER NOT NULL DEFAULT 0
          )
        ''');

        await db.insert('user_profile', const UserProfile().toMap());
      },
    );
    return _db!;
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

  Future<Map<String, LessonProgress>> loadLessonProgress() async {
    final db = await database;
    final rows = await db.query('lesson_progress');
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

  Future<Map<String, SrsRecord>> loadSrsRecords() async {
    final db = await database;
    final rows = await db.query('srs_vocab');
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
    final activities = await db.query('daily_activity');
    final lessons = await db.query('lesson_progress');
    final srs = await db.query('srs_vocab');

    final payload = {
      'app': 'spanish_lingo_offline',
      'schema_version': _dbVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'user_profile': profile.toMap(),
      'daily_activity': activities,
      'lesson_progress': lessons,
      'srs_vocab': srs,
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
    final file = File(p.join(dir.path, 'spanishlingo_backup_$stamp.json'));
    await file.writeAsString(jsonStr, flush: true);
    return file.path;
  }

  Future<List<File>> listLocalBackupFiles() async {
    final dir = await getApplicationDocumentsDirectory();
    if (!await dir.exists()) return [];
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => p.basename(f.path).startsWith('spanishlingo_backup_'))
        .toList();
    files.sort(
      (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
    );
    return files;
  }

  Future<void> importBackupJson(String jsonString) async {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup must be a JSON object.');
    }
    if (decoded['app'] != 'spanish_lingo_offline') {
      throw const FormatException('Unrecognized backup format.');
    }

    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('user_profile');
      await txn.delete('daily_activity');
      await txn.delete('lesson_progress');
      await txn.delete('srs_vocab');

      final profileMap = decoded['user_profile'] as Map<String, dynamic>?;
      if (profileMap != null) {
        final safeProfile = UserProfile.fromMap(profileMap).toMap();
        await txn.insert('user_profile', safeProfile);
      } else {
        await txn.insert('user_profile', const UserProfile().toMap());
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
    });
  }

  Future<void> resetAllProgress() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('daily_activity');
      await txn.delete('lesson_progress');
      await txn.delete('srs_vocab');
      await txn.insert(
        'user_profile',
        const UserProfile().toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }
}
