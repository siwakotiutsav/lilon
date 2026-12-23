import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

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
  ActiveLessonSession? _activeSession;
  Map<String, DailyActivity> _dailyActivities = {};
  Map<String, LessonProgress> _lessonProgress = {};
  Map<String, SrsRecord> _srsRecords = {};

  int _selectedSectionIndex = 0;
  String? _streakFreezeNotice;

  AppState({
    required this.db,
    required this.curriculum,
    required this.audio,
  });

  bool get isLoaded => _isLoaded;
  String? get loadError => _loadError;
  UserProfile get profile => _profile;
  ActiveLessonSession? get activeSession => _activeSession;
  Map<String, DailyActivity> get dailyActivities => _dailyActivities;
  Map<String, LessonProgress> get lessonProgress => _lessonProgress;
  Map<String, SrsRecord> get srsRecords => _srsRecords;
  int get selectedSectionIndex => _selectedSectionIndex;
  String? get streakFreezeNotice => _streakFreezeNotice;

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

  int get weakVocabCount =>
      _srsRecords.values.where((r) => r.isWeak).length;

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
    _activeSession = await db.loadActiveLessonSession();
    _dailyActivities = await db.loadDailyActivities();
    _lessonProgress = await db.loadLessonProgress();
    _srsRecords = await db.loadSrsRecords();

    // Restore last active section (prioritize unfinished lesson's section if present)
    int restoredSection = _profile.lastSectionIndex;
    if (_activeSession != null) {
      final idx = sectionIndexForUnit(_activeSession!.unitId);
      if (idx != null) restoredSection = idx;
    } else if (_profile.lastUnitId != null) {
      final idx = sectionIndexForUnit(_profile.lastUnitId!);
      if (idx != null) restoredSection = idx;
    }
    if (curriculum.sections.isNotEmpty) {
      _selectedSectionIndex =
          restoredSection.clamp(0, curriculum.sections.length - 1);
    }

    _reconcileStreakOnLoad();
  }

  int? sectionIndexForUnit(String unitId) {
    for (int i = 0; i < curriculum.sections.length; i++) {
      if (curriculum.sections[i].units.any((u) => u.id == unitId)) {
        return i;
      }
    }
    return null;
  }

  /// Gentle Streak Freeze protection: if the user missed exactly 1 day and has
  /// a Streak Freeze available, automatically preserve their streak!
  void _reconcileStreakOnLoad({DateTime? nowOverride}) {
    final last = _profile.lastActiveDate;
    if (last == null || _profile.currentStreak <= 0) return;

    final now = nowOverride ?? DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final lastDate = _parseDate(last);
    if (lastDate == null) return;

    final dayGap = todayDate.difference(lastDate).inDays;
    if (dayGap <= 1) {
      return; // Active today or yesterday — streak is safe!
    }

    if (dayGap == 2 && _profile.streakFreezes > 0) {
      // Exactly 1 missed day -> apply gentle Streak Freeze automatically!
      final yesterdayKey = _formatDate(
        todayDate.subtract(const Duration(days: 1)),
      );
      _profile = _profile.copyWith(
        streakFreezes: _profile.streakFreezes - 1,
        lastActiveDate: yesterdayKey,
        lastFreezeUsedDate: yesterdayKey,
      );
      _streakFreezeNotice =
          'Streak Freeze protected your ${_profile.currentStreak}-day streak! (${_profile.streakFreezes} left)';
      db.saveProfile(_profile);
      return;
    }

    // More than 1 missed day (or no freezes remaining) -> reset cleanly
    _profile = _profile.copyWith(currentStreak: 0);
    db.saveProfile(_profile);
  }

  /// Public helper for unit testing streak freeze logic deterministically.
  @visibleForTesting
  void reconcileStreakForTest({
    required UserProfile profile,
    DateTime? nowOverride,
  }) {
    _profile = profile;
    _streakFreezeNotice = null;
    _reconcileStreakOnLoad(nowOverride: nowOverride);
  }

  void dismissStreakFreezeNotice() {
    _streakFreezeNotice = null;
    notifyListeners();
  }

  void selectSection(int index) {
    if (index < 0 || index >= curriculum.sections.length) return;
    _selectedSectionIndex = index;
    final firstUnitId = curriculum.sections[index].units.isNotEmpty
        ? curriculum.sections[index].units.first.id
        : _profile.lastUnitId;
    _profile = _profile.copyWith(
      lastSectionIndex: index,
      lastUnitId: firstUnitId,
    );
    db.saveProfile(_profile);
    hapticLight();
    notifyListeners();
  }

  Future<void> rememberActiveUnit(String unitId) async {
    final secIdx = sectionIndexForUnit(unitId) ?? _selectedSectionIndex;
    _selectedSectionIndex = secIdx;
    _profile = _profile.copyWith(
      lastSectionIndex: secIdx,
      lastUnitId: unitId,
    );
    await db.saveProfile(_profile);
  }

  Future<void> saveActiveSession(ActiveLessonSession session) async {
    _activeSession = session;
    final secIdx = sectionIndexForUnit(session.unitId) ?? _selectedSectionIndex;
    _selectedSectionIndex = secIdx;
    _profile = _profile.copyWith(
      lastSectionIndex: secIdx,
      lastUnitId: session.unitId,
    );
    await db.saveActiveLessonSession(session);
    await db.saveProfile(_profile);
    notifyListeners();
  }

  Future<void> clearActiveSession() async {
    if (_activeSession == null) return;
    _activeSession = null;
    await db.clearActiveLessonSession();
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

  bool isLessonInProgress(String lessonId) {
    return _activeSession?.lessonId == lessonId;
  }

  double unitCompletionRatio(CurriculumUnit unit) {
    if (unit.lessons.isEmpty) return 0;
    final done = unit.lessons.where((l) => isLessonCompleted(l.id)).length;
    return done / unit.lessons.length;
  }

  int masteryLevelFor(String vocabId) {
    return _srsRecords[vocabId]?.masteryLevel ?? 0;
  }

  /// Returns vocabulary due for SRS review, prioritizing recently missed/weak words first.
  List<VocabItem> getDueSrsVocab({int limit = 20}) {
    final dueRecords =
        _srsRecords.values.where((r) => r.isDue || r.isWeak).toList();
    dueRecords.sort((a, b) {
      if (a.isWeak != b.isWeak) return a.isWeak ? -1 : 1;
      if (a.wrongCount != b.wrongCount) {
        return b.wrongCount.compareTo(a.wrongCount);
      }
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

  /// Returns practice vocabulary: weak/due SRS words first, padded with curriculum words.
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

    // Seed unit vocabulary into SRS if not yet present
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

    // Clear ActiveLessonSession ONLY after XP, streak & mastery are committed!
    if (_activeSession?.lessonId == lesson.id) {
      _activeSession = null;
      await db.clearActiveLessonSession();
    }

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

    // Reward consistency: earn +1 Streak Freeze (up to max 2) every 7-day milestone
    int freezes = _profile.streakFreezes;
    if (newStreak > 0 &&
        newStreak % 7 == 0 &&
        _profile.lastActiveDate != today &&
        freezes < 2) {
      freezes = (freezes + 1).clamp(0, 2);
    }

    _profile = _profile.copyWith(
      totalXp: _profile.totalXp + xp,
      currentStreak: newStreak,
      longestStreak: newLongest,
      lastActiveDate: today,
      streakFreezes: freezes,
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

  static DateTime? _parseDate(String raw) {
    final parts = raw.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }
}
