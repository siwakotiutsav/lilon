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
      newInterval = 0; // Review again soon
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
