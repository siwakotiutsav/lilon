import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/curriculum_models.dart';
import '../models/user_progress_models.dart';
import '../services/audio_service.dart';
import '../services/curriculum_repository.dart';
import '../services/database_service.dart';

class AppState extends ChangeNotifier {
  final DatabaseService db;
  final CurriculumRepository curriculum;
  final AudioService audio;

  bool _isLoaded = false;
  String? _loadError;

  UserProfile _profile = const UserProfile();
  Map<String, DailyActivity> _dailyActivities = {};
  Map<String, LessonProgress> _lessonProgress = {};
  Map<String, SrsRecord> _srsRecords = {};

  int _selectedSectionIndex = 0;

  AppState({
    required this.db,
    required this.curriculum,
    required this.audio,
  });

  bool get isLoaded => _isLoaded;
  String? get loadError => _loadError;
  UserProfile get profile => _profile;
  Map<String, DailyActivity> get dailyActivities => _dailyActivities;
  Map<String, LessonProgress> get lessonProgress => _lessonProgress;
  Map<String, SrsRecord> get srsRecords => _srsRecords;
  int get selectedSectionIndex => _selectedSectionIndex;

  CefrSection? get currentSection => curriculum.sections.isEmpty
      ? null
      : curriculum.sections[
          _selectedSectionIndex.clamp(0, curriculum.sections.length - 1)];

  String get todayKey => _formatDate(DateTime.now());

  int get todayXp => _dailyActivities[todayKey]?.xp ?? 0;

  double get dailyGoalProgress =>
      (todayXp / _profile.dailyGoalXp).clamp(0.0, 1.0);

  int get totalCompletedLessons =>
      _lessonProgress.values.where((p) => p.isCompleted).length;

  int get masteredVocabCount =>
      _srsRecords.values.where((r) => r.masteryLevel >= 4).length;

  int get dueSrsCount => getDueSrsVocab().length;

  Future<void> init() async {
    try {
      await curriculum.loadAll();
      await _reloadFromDb();
      await audio.init(locale: _profile.ttsLocale);
      _isLoaded = true;
      _loadError = null;
    } catch (e) {
      _loadError = e.toString();
    }
    notifyListeners();
  }

  Future<void> _reloadFromDb() async {
    _profile = await db.loadProfile();
    _dailyActivities = await db.loadDailyActivities();
    _lessonProgress = await db.loadLessonProgress();
    _srsRecords = await db.loadSrsRecords();
    _reconcileStreakOnLoad();
  }

  void _reconcileStreakOnLoad() {
    final last = _profile.lastActiveDate;
    if (last == null) return;
    final today = todayKey;
    final yesterday = _formatDate(
      DateTime.now().subtract(const Duration(days: 1)),
    );
    if (last != today && last != yesterday && _profile.currentStreak > 0) {
      _profile = _profile.copyWith(currentStreak: 0);
      db.saveProfile(_profile);
    }
  }

  void selectSection(int index) {
    if (index < 0 || index >= curriculum.sections.length) return;
    _selectedSectionIndex = index;
    hapticLight();
    notifyListeners();
  }

  void hapticLight() {
    if (_profile.hapticsEnabled) {
      HapticFeedback.lightImpact();
    }
  }

  void hapticMedium() {
    if (_profile.hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }
  }

  void hapticHeavy() {
    if (_profile.hapticsEnabled) {
      HapticFeedback.heavyImpact();
    }
  }

  bool isLessonCompleted(String lessonId) {
    return (_lessonProgress[lessonId]?.completedCount ?? 0) > 0;
  }

  double unitCompletionRatio(CurriculumUnit unit) {
    if (unit.lessons.isEmpty) return 0;
    final done = unit.lessons.where((l) => isLessonCompleted(l.id)).length;
    return done / unit.lessons.length;
  }

  int masteryLevelFor(String vocabId) {
    return _srsRecords[vocabId]?.masteryLevel ?? 0;
  }

  /// Returns vocabulary due for SRS review, prioritizing weak words first.
  /// If user hasn't studied any words yet, returns starter vocabulary from A1.
  List<VocabItem> getDueSrsVocab({int limit = 20}) {
    final dueRecords = _srsRecords.values.where((r) => r.isDue || r.isWeak).toList();
    dueRecords.sort((a, b) {
      if (a.isWeak != b.isWeak) return a.isWeak ? -1 : 1;
      return a.nextReviewAt.compareTo(b.nextReviewAt);
    });

    final result = <VocabItem>[];
    for (final rec in dueRecords) {
      final item = curriculum.vocabById(rec.vocabId);
      if (item != null) {
        result.add(item);
        if (result.length >= limit) break;
      }
    }
    return result;
  }

  /// Returns practice vocabulary: due SRS words first, padded with unit/curriculum words.
  List<VocabItem> getPracticeVocabPool({int count = 12, String? cefrFilter}) {
    final pool = <VocabItem>[];
    final seen = <String>{};

    for (final item in getDueSrsVocab(limit: count)) {
      if (cefrFilter == null || item.cefr == cefrFilter) {
        if (seen.add(item.id)) pool.add(item);
      }
    }

    if (pool.length < count) {
      for (final item in curriculum.allVocab) {
        if (cefrFilter != null && item.cefr != cefrFilter) continue;
        if (seen.add(item.id)) {
          pool.add(item);
          if (pool.length >= count) break;
        }
      }
    }
    return pool;
  }

  Future<void> recordExerciseAnswer({
    required bool isCorrect,
    String? vocabId,
    String? unitId,
  }) async {
    _profile = _profile.copyWith(
      totalAnswered: _profile.totalAnswered + 1,
      totalCorrect: _profile.totalCorrect + (isCorrect ? 1 : 0),
    );
    await db.saveProfile(_profile);

    if (vocabId != null && vocabId.isNotEmpty) {
      await recordSrsQuality(
        vocabId: vocabId,
        unitId: unitId ?? curriculum.vocabById(vocabId)?.unitId ?? '',
        quality: isCorrect ? 4 : 1,
      );
    }
    notifyListeners();
  }

  Future<void> recordSrsQuality({
    required String vocabId,
    required String unitId,
    required int quality,
  }) async {
    final existing = _srsRecords[vocabId] ??
        SrsRecord(
          vocabId: vocabId,
          unitId: unitId,
          nextReviewAt: DateTime.now().millisecondsSinceEpoch,
        );
    final updated = existing.applyReview(quality);
    _srsRecords[vocabId] = updated;
    await db.saveSrsRecord(updated);
    notifyListeners();
  }

  Future<void> awardPracticeXp(int xp) async {
    await _addXpAndStreak(xp: xp, incrementLessonCount: false);
    notifyListeners();
  }

  Future<void> completeLesson({
    required Lesson lesson,
    required double accuracy,
    required int earnedXp,
  }) async {
    final existing = _lessonProgress[lesson.id];
    final updated = LessonProgress(
      lessonId: lesson.id,
      completedCount: (existing?.completedCount ?? 0) + 1,
      bestAccuracy: existing == null
          ? accuracy
          : (accuracy > existing.bestAccuracy ? accuracy : existing.bestAccuracy),
      lastCompletedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _lessonProgress[lesson.id] = updated;
    await db.saveLessonProgress(updated);

    // Seed unit vocabulary into SRS if not yet present so Practice Hub always has rich cards
    final unit = curriculum.unitById(lesson.unitId);
    if (unit != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final newSeeds = <SrsRecord>[];
      for (final v in unit.vocabulary) {
        if (!_srsRecords.containsKey(v.id)) {
          final seed = SrsRecord(
            vocabId: v.id,
            unitId: unit.id,
            repetitions: 1,
            intervalDays: 1,
            correctCount: 1,
            nextReviewAt: now + const Duration(hours: 12).inMilliseconds,
          );
          _srsRecords[v.id] = seed;
          newSeeds.add(seed);
        }
      }
      await db.saveSrsRecordsBatch(newSeeds);
    }

    await _addXpAndStreak(xp: earnedXp, incrementLessonCount: true);
    notifyListeners();
  }

  Future<void> _addXpAndStreak({
    required int xp,
    required bool incrementLessonCount,
  }) async {
    final today = todayKey;
    final yesterday = _formatDate(
      DateTime.now().subtract(const Duration(days: 1)),
    );

    int newStreak = _profile.currentStreak;
    if (_profile.lastActiveDate != today) {
      if (_profile.lastActiveDate == yesterday) {
        newStreak = _profile.currentStreak + 1;
      } else {
        newStreak = 1;
      }
    } else if (newStreak == 0) {
      newStreak = 1;
    }

    final newLongest =
        newStreak > _profile.longestStreak ? newStreak : _profile.longestStreak;

    _profile = _profile.copyWith(
      totalXp: _profile.totalXp + xp,
      currentStreak: newStreak,
      longestStreak: newLongest,
      lastActiveDate: today,
    );
    await db.saveProfile(_profile);

    final prevDay = _dailyActivities[today];
    final updatedDay = DailyActivity(
      date: today,
      xp: (prevDay?.xp ?? 0) + xp,
      lessonsCompleted:
          (prevDay?.lessonsCompleted ?? 0) + (incrementLessonCount ? 1 : 0),
    );
    _dailyActivities[today] = updatedDay;
    await db.saveDailyActivity(updatedDay);
  }

  // Settings mutations
  Future<void> toggleDarkMode(bool value) async {
    _profile = _profile.copyWith(darkMode: value);
    await db.saveProfile(_profile);
    notifyListeners();
  }

  Future<void> setTtsLocale(String locale) async {
    _profile = _profile.copyWith(ttsLocale: locale);
    await db.saveProfile(_profile);
    await audio.setLocale(locale);
    notifyListeners();
  }

  Future<void> toggleHaptics(bool value) async {
    _profile = _profile.copyWith(hapticsEnabled: value);
    await db.saveProfile(_profile);
    notifyListeners();
  }

  Future<void> setDailyGoal(int xp) async {
    _profile = _profile.copyWith(dailyGoalXp: xp);
    await db.saveProfile(_profile);
    notifyListeners();
  }

  // Backup export & import
  Future<String> exportBackupJson() => db.exportBackupJson();
  Future<String> saveBackupFile() => db.saveBackupToFile();
  Future<List<File>> listBackupFiles() => db.listLocalBackupFiles();

  Future<void> importBackupJson(String jsonString) async {
    await db.importBackupJson(jsonString);
    await _reloadFromDb();
    await audio.setLocale(_profile.ttsLocale);
    notifyListeners();
  }

  Future<void> resetAllProgress() async {
    await db.resetAllProgress();
    await _reloadFromDb();
    notifyListeners();
  }

  static String _formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
