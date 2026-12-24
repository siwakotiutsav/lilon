import 'dart:convert';

class UserProfile {
  final int totalXp;
  final int currentStreak;
  final int longestStreak;
  final String? lastActiveDate; // YYYY-MM-DD
  final int dailyGoalXp;
  final int totalAnswered;
  final int totalCorrect;
  final bool darkMode;
  final String ttsLocale; // 'es-MX' or 'es-ES'
  final bool hapticsEnabled;
  final int lastSectionIndex;
  final String? lastUnitId;
  final int streakFreezes;
  final String? lastFreezeUsedDate; // YYYY-MM-DD
  final String avatarId; // 'toucan', 'owl', 'llama', 'fox', 'cat'
  final bool hintNudgeDismissed;

  const UserProfile({
    this.totalXp = 0,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.lastActiveDate,
    this.dailyGoalXp = 50,
    this.totalAnswered = 0,
    this.totalCorrect = 0,
    this.darkMode = false,
    this.ttsLocale = 'es-MX',
    this.hapticsEnabled = true,
    this.lastSectionIndex = 0,
    this.lastUnitId,
    this.streakFreezes = 2,
    this.lastFreezeUsedDate,
    this.avatarId = 'toucan',
    this.hintNudgeDismissed = false,
  });

  double get accuracyPercent {
    if (totalAnswered == 0) return 100.0;
    return (totalCorrect / totalAnswered) * 100.0;
  }

  UserProfile copyWith({
    int? totalXp,
    int? currentStreak,
    int? longestStreak,
    String? lastActiveDate,
    int? dailyGoalXp,
    int? totalAnswered,
    int? totalCorrect,
    bool? darkMode,
    String? ttsLocale,
    bool? hapticsEnabled,
    int? lastSectionIndex,
    String? lastUnitId,
    int? streakFreezes,
    String? lastFreezeUsedDate,
    String? avatarId,
    bool? hintNudgeDismissed,
  }) {
    return UserProfile(
      totalXp: totalXp ?? this.totalXp,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      lastActiveDate: lastActiveDate ?? this.lastActiveDate,
      dailyGoalXp: dailyGoalXp ?? this.dailyGoalXp,
      totalAnswered: totalAnswered ?? this.totalAnswered,
      totalCorrect: totalCorrect ?? this.totalCorrect,
      darkMode: darkMode ?? this.darkMode,
      ttsLocale: ttsLocale ?? this.ttsLocale,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      lastSectionIndex: lastSectionIndex ?? this.lastSectionIndex,
      lastUnitId: lastUnitId ?? this.lastUnitId,
      streakFreezes: streakFreezes ?? this.streakFreezes,
      lastFreezeUsedDate: lastFreezeUsedDate ?? this.lastFreezeUsedDate,
      avatarId: avatarId ?? this.avatarId,
      hintNudgeDismissed: hintNudgeDismissed ?? this.hintNudgeDismissed,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': 1,
      'total_xp': totalXp,
      'current_streak': currentStreak,
      'longest_streak': longestStreak,
      'last_active_date': lastActiveDate,
      'daily_goal_xp': dailyGoalXp,
      'total_answered': totalAnswered,
      'total_correct': totalCorrect,
      'dark_mode': darkMode ? 1 : 0,
      'tts_locale': ttsLocale,
      'haptics_enabled': hapticsEnabled ? 1 : 0,
      'last_section_index': lastSectionIndex,
      'last_unit_id': lastUnitId,
      'streak_freezes': streakFreezes,
      'last_freeze_used_date': lastFreezeUsedDate,
      'avatar_id': avatarId,
      'hint_nudge_dismissed': hintNudgeDismissed ? 1 : 0,
    };
  }

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      totalXp: (map['total_xp'] as int?) ?? 0,
      currentStreak: (map['current_streak'] as int?) ?? 0,
      longestStreak: (map['longest_streak'] as int?) ?? 0,
      lastActiveDate: map['last_active_date'] as String?,
      dailyGoalXp: (map['daily_goal_xp'] as int?) ?? 50,
      totalAnswered: (map['total_answered'] as int?) ?? 0,
      totalCorrect: (map['total_correct'] as int?) ?? 0,
      darkMode: ((map['dark_mode'] as int?) ?? 0) == 1,
      ttsLocale: (map['tts_locale'] as String?) ?? 'es-MX',
      hapticsEnabled: ((map['haptics_enabled'] as int?) ?? 1) == 1,
      lastSectionIndex: (map['last_section_index'] as int?) ?? 0,
      lastUnitId: map['last_unit_id'] as String?,
      streakFreezes: (map['streak_freezes'] as int?) ?? 2,
      lastFreezeUsedDate: map['last_freeze_used_date'] as String?,
      avatarId: (map['avatar_id'] as String?) ?? 'toucan',
      hintNudgeDismissed: ((map['hint_nudge_dismissed'] as int?) ?? 0) == 1,
    );
  }
}

/// Tracks every Spanish vocabulary word the learner has completed so unseen
/// words automatically display the Duolingo-style "NEW WORD" hint highlight.
class SeenWord {
  final String wordKey; // normalized lowercase Spanish token/phrase
  final String vocabId;
  final int seenAt; // epoch ms

  const SeenWord({
    required this.wordKey,
    this.vocabId = '',
    required this.seenAt,
  });

  Map<String, dynamic> toMap() => {
        'word_key': wordKey,
        'vocab_id': vocabId,
        'seen_at': seenAt,
      };

  factory SeenWord.fromMap(Map<String, dynamic> map) {
    return SeenWord(
      wordKey: (map['word_key'] as String?) ?? '',
      vocabId: (map['vocab_id'] as String?) ?? '',
      seenAt: (map['seen_at'] as int?) ?? 0,
    );
  }
}

/// Persistent mid-lesson checkpoint saved on every single step & lifecycle pause
/// so learners never lose their place even after a force-close.
class ActiveLessonSession {
  static const String phaseLearnWords = 'learn_words';
  static const String phaseQuiz = 'quiz';

  final String unitId;
  final String lessonId;
  final String phase; // 'learn_words' or 'quiz'
  final int currentIndex;
  final List<String> answeredCorrectly;
  final List<String> answeredIncorrectly;
  final List<String> retryExerciseIds;
  final int sessionXpEarned;
  final int lastUpdated; // epoch ms

  const ActiveLessonSession({
    required this.unitId,
    required this.lessonId,
    required this.phase,
    required this.currentIndex,
    this.answeredCorrectly = const [],
    this.answeredIncorrectly = const [],
    this.retryExerciseIds = const [],
    this.sessionXpEarned = 0,
    required this.lastUpdated,
  });

  bool get isLearnWordsPhase => phase == phaseLearnWords;
  bool get isQuizPhase => phase == phaseQuiz;

  Map<String, dynamic> toMap() {
    return {
      'id': 1,
      'unit_id': unitId,
      'lesson_id': lessonId,
      'phase': phase,
      'current_index': currentIndex,
      'answered_correctly': jsonEncode(answeredCorrectly),
      'answered_incorrectly': jsonEncode(answeredIncorrectly),
      'retry_exercise_ids': jsonEncode(retryExerciseIds),
      'session_xp_earned': sessionXpEarned,
      'last_updated': lastUpdated,
    };
  }

  factory ActiveLessonSession.fromMap(Map<String, dynamic> map) {
    List<String> decodeList(dynamic raw) {
      if (raw is List) {
        return raw.map((e) => e.toString()).toList();
      }
      if (raw is String && raw.isNotEmpty) {
        try {
          final parsed = jsonDecode(raw);
          if (parsed is List) {
            return parsed.map((e) => e.toString()).toList();
          }
        } catch (_) {}
      }
      return [];
    }

    return ActiveLessonSession(
      unitId: (map['unit_id'] as String?) ?? '',
      lessonId: (map['lesson_id'] as String?) ?? '',
      phase: (map['phase'] as String?) ?? phaseLearnWords,
      currentIndex: (map['current_index'] as int?) ?? 0,
      answeredCorrectly: decodeList(map['answered_correctly']),
      answeredIncorrectly: decodeList(map['answered_incorrectly']),
      retryExerciseIds: decodeList(map['retry_exercise_ids']),
      sessionXpEarned: (map['session_xp_earned'] as int?) ?? 0,
      lastUpdated: (map['last_updated'] as int?) ?? 0,
    );
  }
}

class DailyActivity {
  final String date; // YYYY-MM-DD
  final int xp;
  final int lessonsCompleted;

  const DailyActivity({
    required this.date,
    required this.xp,
    required this.lessonsCompleted,
  });

  Map<String, dynamic> toMap() => {
        'date': date,
        'xp': xp,
        'lessons_completed': lessonsCompleted,
      };

  factory DailyActivity.fromMap(Map<String, dynamic> map) {
    return DailyActivity(
      date: map['date'] as String,
      xp: (map['xp'] as int?) ?? 0,
      lessonsCompleted: (map['lessons_completed'] as int?) ?? 0,
    );
  }
}

class LessonProgress {
  final String lessonId;
  final int completedCount;
  final double bestAccuracy;
  final int lastCompletedAt;

  const LessonProgress({
    required this.lessonId,
    required this.completedCount,
    required this.bestAccuracy,
    required this.lastCompletedAt,
  });

  bool get isCompleted => completedCount > 0;

  Map<String, dynamic> toMap() => {
        'lesson_id': lessonId,
        'completed_count': completedCount,
        'best_accuracy': bestAccuracy,
        'last_completed_at': lastCompletedAt,
      };

  factory LessonProgress.fromMap(Map<String, dynamic> map) {
    return LessonProgress(
      lessonId: map['lesson_id'] as String,
      completedCount: (map['completed_count'] as int?) ?? 0,
      bestAccuracy: ((map['best_accuracy'] as num?) ?? 0).toDouble(),
      lastCompletedAt: (map['last_completed_at'] as int?) ?? 0,
    );
  }
}

class SrsRecord {
  final String vocabId;
  final String unitId;
  final double easeFactor;
  final int intervalDays;
  final int repetitions;
  final int nextReviewAt; // epoch ms
  final int correctCount;
  final int wrongCount;

  const SrsRecord({
    required this.vocabId,
    required this.unitId,
    this.easeFactor = 2.5,
    this.intervalDays = 0,
    this.repetitions = 0,
    required this.nextReviewAt,
    this.correctCount = 0,
    this.wrongCount = 0,
  });

  /// 0 = New, 1 = Learning, 2 = Familiar, 3 = Practicing, 4 = Strong, 5 = Mastered
  int get masteryLevel {
    if (correctCount == 0 && wrongCount == 0) return 0;
    if (repetitions >= 5 && intervalDays >= 21) return 5;
    if (repetitions >= 4 || intervalDays >= 10) return 4;
    if (repetitions >= 3 || intervalDays >= 5) return 3;
    if (repetitions >= 2 || correctCount >= 2) return 2;
    return 1;
  }

  bool get isDue => DateTime.now().millisecondsSinceEpoch >= nextReviewAt;

  bool get isWeak =>
      wrongCount > correctCount ||
      (wrongCount > 0 && repetitions <= 1) ||
      (repetitions <= 1 && (correctCount + wrongCount) > 0);

  /// SM-2 spaced repetition algorithm (quality: 0..5)
  SrsRecord applyReview(int quality) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final clampedQ = quality.clamp(0, 5);
    double newEase =
        easeFactor + (0.1 - (5 - clampedQ) * (0.08 + (5 - clampedQ) * 0.02));
    if (newEase < 1.3) newEase = 1.3;

    int newReps;
    int newInterval;
    if (clampedQ < 3) {
      newReps = 0;
      newInterval = 0;
    } else {
      newReps = repetitions + 1;
      if (newReps == 1) {
        newInterval = 1;
      } else if (newReps == 2) {
        newInterval = 3;
      } else {
        newInterval = (intervalDays * newEase).round().clamp(1, 365);
      }
    }

    final nextMs = clampedQ < 3
        ? now + const Duration(minutes: 10).inMilliseconds
        : now + Duration(days: newInterval).inMilliseconds;

    return SrsRecord(
      vocabId: vocabId,
      unitId: unitId,
      easeFactor: newEase,
      intervalDays: newInterval,
      repetitions: newReps,
      nextReviewAt: nextMs,
      correctCount: correctCount + (clampedQ >= 3 ? 1 : 0),
      wrongCount: wrongCount + (clampedQ < 3 ? 1 : 0),
    );
  }

  Map<String, dynamic> toMap() => {
        'vocab_id': vocabId,
        'unit_id': unitId,
        'ease_factor': easeFactor,
        'interval_days': intervalDays,
        'repetitions': repetitions,
        'next_review_at': nextReviewAt,
        'correct_count': correctCount,
        'wrong_count': wrongCount,
      };

  factory SrsRecord.fromMap(Map<String, dynamic> map) {
    return SrsRecord(
      vocabId: map['vocab_id'] as String,
      unitId: (map['unit_id'] as String?) ?? '',
      easeFactor: ((map['ease_factor'] as num?) ?? 2.5).toDouble(),
      intervalDays: (map['interval_days'] as int?) ?? 0,
      repetitions: (map['repetitions'] as int?) ?? 0,
      nextReviewAt: (map['next_review_at'] as int?) ?? 0,
      correctCount: (map['correct_count'] as int?) ?? 0,
      wrongCount: (map['wrong_count'] as int?) ?? 0,
    );
  }
}
