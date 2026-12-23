import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/curriculum_models.dart';
import '../models/user_progress_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/answer_checker.dart';
import '../utils/lesson_vocab_helper.dart';
import '../widgets/confetti_overlay.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/pulsing_audio_button.dart';
import '../widgets/spanish_accent_bar.dart';
import '../widgets/tactile_button.dart';

enum _LessonPhase {
  learnWords,
  quiz,
  completed,
}

class LessonScreen extends StatefulWidget {
  final AppState appState;
  final CurriculumUnit unit;
  final Lesson lesson;

  const LessonScreen({
    super.key,
    required this.appState,
    required this.unit,
    required this.lesson,
  });

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen>
    with WidgetsBindingObserver {
  // 2-Phase flow state: Phase 1 (Learn Words) -> Phase 2 (Quiz) -> Completed
  _LessonPhase _phase = _LessonPhase.learnWords;
  late List<LessonTeachCard> _teachCards;
  late PageController _teachPageController;
  int _teachIndex = 0;
  bool _teachAudioPulse = false;

  // Quiz state
  late List<Exercise> _queue;
  int _currentIndex = 0;
  int _firstPassTotal = 0;
  final List<String> _answeredCorrectly = [];
  final List<String> _answeredIncorrectly = [];
  final List<String> _retryExerciseIds = [];
  int _sessionXpEarned = 0;

  // Resume banner chip
  String? _resumeBannerText;

  // Feedback drawer state
  bool _checked = false;
  bool _lastCorrect = false;
  bool _accentNote = false;
  String _feedbackHeading = '';
  String _feedbackDetail = '';
  String _correctDisplay = '';

  // Word bank / Listening state
  List<int> _selectedBankIndices = [];
  bool _listeningKeyboardMode = false;
  final TextEditingController _textController = TextEditingController();

  // Multiple choice & Fill-in-the-blank state
  int? _selectedOptionIndex;
  String? _selectedBlankOption;

  // Match Pairs state
  List<String> _leftSpanish = [];
  List<String> _rightEnglish = [];
  String? _selectedSpanish;
  String? _selectedEnglish;
  final Set<String> _matchedSpanish = {};
  final Set<String> _matchedEnglish = {};
  String? _wrongSpanish;
  String? _wrongEnglish;
  bool _matchTimerEnabled = false;
  int _matchSecondsElapsed = 0;
  Timer? _matchTimer;
  int _matchMistakes = 0;

  // Conjugation drill state
  final Map<int, String> _filledConjugations = {};
  int? _activeConjugationBlank;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _teachCards = LessonVocabHelper.buildTeachCards(widget.unit, widget.lesson);
    _queue = List<Exercise>.from(widget.lesson.exercises);
    _firstPassTotal = _queue.length;

    final saved = widget.appState.activeSession;
    final canResume = saved != null &&
        saved.unitId == widget.unit.id &&
        saved.lessonId == widget.lesson.id;

    if (canResume) {
      _restoreFromSession(saved);
    } else {
      _teachPageController = PageController(initialPage: 0);
      if (_teachCards.isEmpty) {
        _phase = _LessonPhase.quiz;
        _prepareExercise();
      } else {
        Future.delayed(const Duration(milliseconds: 350), () {
          if (mounted && _phase == _LessonPhase.learnWords) {
            widget.appState.audio.speak(_teachCards.first.vocab.spanish);
          }
        });
      }
      // Persist initial session right away so even immediate exits are tracked
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _saveCheckpoint();
      });
    }
  }

  void _restoreFromSession(ActiveLessonSession saved) {
    _answeredCorrectly
      ..clear()
      ..addAll(saved.answeredCorrectly);
    _answeredIncorrectly
      ..clear()
      ..addAll(saved.answeredIncorrectly);
    _retryExerciseIds
      ..clear()
      ..addAll(saved.retryExerciseIds);
    _sessionXpEarned = saved.sessionXpEarned;

    // Rebuild retry queue for mistake review loop
    final exById = {for (final e in widget.lesson.exercises) e.id: e};
    for (final retryId in _retryExerciseIds) {
      final ex = exById[retryId];
      if (ex != null) _queue.add(ex);
    }

    if (saved.isQuizPhase || _teachCards.isEmpty) {
      _phase = _LessonPhase.quiz;
      _teachPageController = PageController(initialPage: 0);
      _currentIndex = saved.currentIndex.clamp(0, _queue.length - 1);
      _resumeBannerText =
          'Resumed at Step ${_currentIndex + 1} of ${_queue.length}';
      _prepareExercise();
    } else {
      _phase = _LessonPhase.learnWords;
      _teachIndex = saved.currentIndex.clamp(0, _teachCards.length - 1);
      _teachPageController = PageController(initialPage: _teachIndex);
      if (_teachIndex > 0) {
        _resumeBannerText =
            'Resumed at Word ${_teachIndex + 1} of ${_teachCards.length}';
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_phase == _LessonPhase.completed) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _saveCheckpoint();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _matchTimer?.cancel();
    _teachPageController.dispose();
    _textController.dispose();
    widget.appState.audio.stopSpeaking();
    super.dispose();
  }

  Exercise get _exercise => _queue[_currentIndex];
  bool get _isMistakeReview => _currentIndex >= _firstPassTotal;

  Future<void> _saveCheckpoint({int? overrideIndex, _LessonPhase? overridePhase}) async {
    final phase = overridePhase ?? _phase;
    if (phase == _LessonPhase.completed) return;

    final idx = overrideIndex ??
        (phase == _LessonPhase.learnWords ? _teachIndex : _currentIndex);

    final session = ActiveLessonSession(
      unitId: widget.unit.id,
      lessonId: widget.lesson.id,
      phase: phase == _LessonPhase.learnWords
          ? ActiveLessonSession.phaseLearnWords
          : ActiveLessonSession.phaseQuiz,
      currentIndex: idx,
      answeredCorrectly: List<String>.from(_answeredCorrectly),
      answeredIncorrectly: List<String>.from(_answeredIncorrectly),
      retryExerciseIds: List<String>.from(_retryExerciseIds),
      sessionXpEarned: _sessionXpEarned,
      lastUpdated: DateTime.now().millisecondsSinceEpoch,
    );
    await widget.appState.saveActiveSession(session);
  }

  Future<void> _restartLesson() async {
    widget.appState.hapticLight();
    widget.appState.audio.stopSpeaking();
    await widget.appState.clearActiveSession();

    setState(() {
      _queue = List<Exercise>.from(widget.lesson.exercises);
      _firstPassTotal = _queue.length;
      _answeredCorrectly.clear();
      _answeredIncorrectly.clear();
      _retryExerciseIds.clear();
      _sessionXpEarned = 0;
      _resumeBannerText = null;
      _currentIndex = 0;
      _teachIndex = 0;
      _phase = _teachCards.isEmpty ? _LessonPhase.quiz : _LessonPhase.learnWords;
      if (_phase == _LessonPhase.quiz) {
        _prepareExercise();
      } else if (_teachPageController.hasClients) {
        _teachPageController.jumpToPage(0);
      }
    });
    await _saveCheckpoint();
  }

  void _startQuizPhase() {
    widget.appState.hapticLight();
    widget.appState.audio.stopSpeaking();
    setState(() {
      _phase = _LessonPhase.quiz;
      _currentIndex = 0;
      _resumeBannerText = null;
      _prepareExercise();
    });
    _saveCheckpoint(overridePhase: _LessonPhase.quiz, overrideIndex: 0);
  }

  void _advanceTeachCard() {
    widget.appState.hapticLight();
    SystemSound.play(SystemSoundType.click);
    if (_teachIndex + 1 < _teachCards.length) {
      final nextIdx = _teachIndex + 1;
      setState(() {
        _teachIndex = nextIdx;
        _resumeBannerText = null;
      });
      _saveCheckpoint(
        overridePhase: _LessonPhase.learnWords,
        overrideIndex: nextIdx,
      );
      _teachPageController.animateToPage(
        nextIdx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _startQuizPhase();
    }
  }

  void _playTeachAudio(String text, {bool slow = false}) {
    widget.appState.hapticLight();
    widget.appState.audio.speak(text, slow: slow);
    setState(() => _teachAudioPulse = true);
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _teachAudioPulse = false);
    });
  }

  /// Opens a quick Vocab Cards reference sheet during the quiz without
  /// losing the user's current quiz progress or input.
  void _showVocabPeekSheet(BuildContext context) {
    widget.appState.hapticLight();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.68,
          minChildSize: 0.45,
          maxChildSize: 0.9,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.menu_book_rounded, color: AppColors.sky),
                      const SizedBox(width: 8),
                      Text(
                        'Lesson Vocab Cards',
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                      const Spacer(),
                      Text(
                        '${_teachCards.length} words',
                        style: Theme.of(ctx).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap 🔊 for normal speed or 🐢 for slow pronunciation.',
                    style: Theme.of(ctx).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: _teachCards.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final card = _teachCards[idx];
                        final v = card.vocab;
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            v.spanish,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 18,
                                            ),
                                          ),
                                          Text(
                                            v.english,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 15,
                                            ),
                                          ),
                                          if (v.pronunciation.isNotEmpty)
                                            Text(
                                              '/${v.pronunciation}/',
                                              style: Theme.of(ctx)
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(fontSize: 12),
                                            ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () =>
                                          widget.appState.audio.speak(v.spanish),
                                      icon: const Icon(
                                        Icons.volume_up_rounded,
                                        color: AppColors.sky,
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () => widget.appState.audio
                                          .speak(v.spanish, slow: true),
                                      icon: const Text(
                                        '🐢',
                                        style: TextStyle(fontSize: 18),
                                      ),
                                    ),
                                  ],
                                ),
                                if (v.exampleEs.isNotEmpty) ...[
                                  const Divider(height: 14),
                                  InkWell(
                                    onTap: () => widget.appState.audio
                                        .speak(v.exampleEs),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          v.exampleEs,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        Text(
                                          v.exampleEn,
                                          style: Theme.of(ctx)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                if (card.grammarNote != null) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.gold
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      card.grammarNote!,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildOverflowMenu() {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded),
      tooltip: 'Lesson options',
      onSelected: (val) {
        if (val == 'restart') {
          _restartLesson();
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem<String>(
          value: 'restart',
          child: Row(
            children: [
              Icon(Icons.refresh_rounded, size: 20),
              SizedBox(width: 8),
              Text('Restart Lesson'),
            ],
          ),
        ),
      ],
    );
  }

  void _prepareExercise() {
    _matchTimer?.cancel();
    _checked = false;
    _lastCorrect = false;
    _accentNote = false;
    _feedbackHeading = '';
    _feedbackDetail = '';
    _correctDisplay = '';

    _selectedBankIndices = [];
    _listeningKeyboardMode = false;
    _textController.clear();
    _selectedOptionIndex = null;
    _selectedBlankOption = null;

    _selectedSpanish = null;
    _selectedEnglish = null;
    _matchedSpanish.clear();
    _matchedEnglish.clear();
    _wrongSpanish = null;
    _wrongEnglish = null;
    _matchSecondsElapsed = 0;
    _matchMistakes = 0;

    _filledConjugations.clear();
    _activeConjugationBlank = null;

    final ex = _exercise;
    if (ex.type == ExerciseType.matchPairs) {
      _leftSpanish = ex.pairs.map((p) => p.spanish).toList();
      _rightEnglish = ex.pairs.map((p) => p.english).toList()..shuffle();
    } else if (ex.type == ExerciseType.conjugation) {
      if (ex.blankIndices.isNotEmpty) {
        _activeConjugationBlank = ex.blankIndices.first;
      }
    } else if (ex.type == ExerciseType.listening && ex.audioText.isNotEmpty) {
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted && _phase == _LessonPhase.quiz) {
          widget.appState.audio.speak(ex.audioText);
        }
      });
    }
  }

  void _toggleMatchTimer(bool enabled) {
    setState(() {
      _matchTimerEnabled = enabled;
      _matchTimer?.cancel();
      if (enabled && !_checked) {
        _matchTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted && !_checked) {
            setState(() => _matchSecondsElapsed++);
          }
        });
      }
    });
  }

  bool get _canCheck {
    if (_checked) return false;
    switch (_exercise.type) {
      case ExerciseType.wordBank:
        return _selectedBankIndices.isNotEmpty;
      case ExerciseType.freeText:
        return _textController.text.trim().isNotEmpty;
      case ExerciseType.listening:
        return _listeningKeyboardMode
            ? _textController.text.trim().isNotEmpty
            : _selectedBankIndices.isNotEmpty;
      case ExerciseType.multipleChoice:
        return _selectedOptionIndex != null;
      case ExerciseType.fillBlank:
        return _selectedBlankOption != null;
      case ExerciseType.matchPairs:
        return _matchedSpanish.length == _exercise.pairs.length;
      case ExerciseType.conjugation:
        return _exercise.blankIndices
            .every((idx) => _filledConjugations.containsKey(idx));
    }
  }

  void _handleMatchTap({String? spanish, String? english}) {
    if (_checked) return;
    if (spanish != null) {
      if (_matchedSpanish.contains(spanish)) return;
      widget.appState.audio.speak(spanish);
      setState(() {
        _selectedSpanish = spanish;
        _wrongSpanish = null;
        _wrongEnglish = null;
      });
    }
    if (english != null) {
      if (_matchedEnglish.contains(english)) return;
      setState(() {
        _selectedEnglish = english;
        _wrongSpanish = null;
        _wrongEnglish = null;
      });
    }

    if (_selectedSpanish != null && _selectedEnglish != null) {
      final isPair = _exercise.pairs.any(
        (p) => p.spanish == _selectedSpanish && p.english == _selectedEnglish,
      );
      if (isPair) {
        widget.appState.hapticLight();
        SystemSound.play(SystemSoundType.click);
        setState(() {
          _matchedSpanish.add(_selectedSpanish!);
          _matchedEnglish.add(_selectedEnglish!);
          _selectedSpanish = null;
          _selectedEnglish = null;
        });
        if (_matchedSpanish.length == _exercise.pairs.length) {
          _matchTimer?.cancel();
          _submitMatchPairsSuccess();
        }
      } else {
        widget.appState.hapticHeavy();
        _matchMistakes++;
        final badEs = _selectedSpanish;
        final badEn = _selectedEnglish;
        setState(() {
          _wrongSpanish = badEs;
          _wrongEnglish = badEn;
          _selectedSpanish = null;
          _selectedEnglish = null;
        });
        Future.delayed(const Duration(milliseconds: 550), () {
          if (mounted) {
            setState(() {
              _wrongSpanish = null;
              _wrongEnglish = null;
            });
          }
        });
      }
    }
  }

  void _submitMatchPairsSuccess() {
    if (_matchMistakes <= 1) {
      _answeredCorrectly.add(_exercise.id);
      _sessionXpEarned += 3;
    } else {
      _answeredIncorrectly.add(_exercise.id);
    }
    widget.appState.recordExerciseAnswer(
      isCorrect: true,
      vocabId: _exercise.vocabId,
      unitId: widget.unit.id,
    );
    setState(() {
      _checked = true;
      _lastCorrect = true;
      _resumeBannerText = null;
      _feedbackHeading = _matchTimerEnabled
          ? 'All pairs matched in ${_matchSecondsElapsed}s!'
          : 'All pairs matched!';
      _feedbackDetail = _exercise.explanation;
      _correctDisplay = '';
    });
    _saveCheckpoint();
  }

  /// "Can't listen now" graceful skip for listening exercises.
  void _skipListeningExercise() {
    widget.appState.hapticLight();
    widget.appState.audio.stopSpeaking();
    _continueNext();
  }

  void _checkAnswer() {
    final ex = _exercise;
    bool isCorrect = false;
    bool accentWarn = false;
    String correctText = ex.correctAnswer;

    switch (ex.type) {
      case ExerciseType.wordBank:
        final built = _selectedBankIndices.map((i) => ex.wordBank[i]).join(' ');
        final res = AnswerChecker.check(
          userAnswer: built,
          correctAnswer: ex.correctAnswer,
          acceptedAnswers: ex.acceptedAnswers,
        );
        isCorrect = res.isCorrect;
        accentWarn = res.accentWarning;
        break;

      case ExerciseType.freeText:
        final res = AnswerChecker.check(
          userAnswer: _textController.text,
          correctAnswer: ex.correctAnswer,
          acceptedAnswers: ex.acceptedAnswers,
        );
        isCorrect = res.isCorrect;
        accentWarn = res.accentWarning;
        break;

      case ExerciseType.listening:
        final userInput = _listeningKeyboardMode
            ? _textController.text
            : _selectedBankIndices.map((i) => ex.wordBank[i]).join(' ');
        final res = AnswerChecker.check(
          userAnswer: userInput,
          correctAnswer: ex.correctAnswer,
          acceptedAnswers: ex.acceptedAnswers,
        );
        isCorrect = res.isCorrect;
        accentWarn = res.accentWarning;
        break;

      case ExerciseType.multipleChoice:
        isCorrect = _selectedOptionIndex == ex.correctIndex;
        correctText = ex.options[ex.correctIndex];
        break;

      case ExerciseType.fillBlank:
        isCorrect = _selectedBlankOption == ex.correctAnswer;
        correctText = '${ex.sentenceBefore}${ex.correctAnswer}${ex.sentenceAfter}';
        break;

      case ExerciseType.conjugation:
        isCorrect = ex.blankIndices.every((idx) {
          final expected = ex.conjugationRows[idx].form;
          final actual = _filledConjugations[idx] ?? '';
          return AnswerChecker.check(
            userAnswer: actual,
            correctAnswer: expected,
          ).isCorrect;
        });
        correctText = ex.blankIndices
            .map((i) =>
                '${ex.conjugationRows[i].pronoun} → ${ex.conjugationRows[i].form}')
            .join(' • ');
        break;

      case ExerciseType.matchPairs:
        isCorrect = true;
        break;
    }

    if (isCorrect) {
      _answeredCorrectly.add(ex.id);
      _sessionXpEarned += 3;
      widget.appState.hapticMedium();
      SystemSound.play(SystemSoundType.click);
      if (ex.audioText.isNotEmpty) {
        widget.appState.audio.speak(ex.audioText);
      }
    } else {
      _answeredIncorrectly.add(ex.id);
      widget.appState.hapticHeavy();
      // Mistake review loop: keep missed question in session queue for end-of-lesson review
      _queue.add(ex);
      _retryExerciseIds.add(ex.id);
    }

    widget.appState.recordExerciseAnswer(
      isCorrect: isCorrect,
      vocabId: ex.vocabId,
      unitId: widget.unit.id,
    );

    setState(() {
      _checked = true;
      _lastCorrect = isCorrect;
      _accentNote = accentWarn;
      _resumeBannerText = null;
      _feedbackHeading = isCorrect
          ? (accentWarn ? 'Correct! Pay attention to accents' : '¡Excelente!')
          : 'Good try — we will review this at the end!';
      _correctDisplay = correctText;
      _feedbackDetail = ex.explanation;
    });

    // Save checkpoint immediately with updated queue/answers
    _saveCheckpoint();
  }

  Future<void> _continueNext() async {
    widget.appState.hapticLight();
    if (_currentIndex + 1 < _queue.length) {
      final nextIdx = _currentIndex + 1;
      setState(() {
        _currentIndex = nextIdx;
        _resumeBannerText = null;
        _prepareExercise();
      });
      await _saveCheckpoint(overrideIndex: nextIdx);
    } else {
      final totalAnswered =
          _answeredCorrectly.length + _answeredIncorrectly.length;
      final accuracy = totalAnswered == 0
          ? 100.0
          : (_answeredCorrectly.length / totalAnswered) * 100.0;
      await widget.appState.completeLesson(
        lesson: widget.lesson,
        accuracy: accuracy,
        earnedXp: widget.lesson.xpReward,
      );
      if (mounted) {
        setState(() => _phase = _LessonPhase.completed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      child: switch (_phase) {
        _LessonPhase.learnWords => _buildLearnWordsPhase(context),
        _LessonPhase.quiz => _buildQuizPhase(context),
        _LessonPhase.completed => _buildCompletionScreen(context),
      },
    );
  }

  Widget _buildResumeChip() {
    if (_resumeBannerText == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.emerald.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.emerald.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.history_rounded,
              color: AppColors.emerald,
              size: 16,
            ),
            const SizedBox(width: 6),
            Text(
              _resumeBannerText!,
              style: const TextStyle(
                color: AppColors.emeraldDark,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // PHASE 1: INTERACTIVE "LEARN NEW WORDS" CARDS (TEACHING FIRST)
  // ===========================================================================
  Widget _buildLearnWordsPhase(BuildContext context) {
    final total = _teachCards.length;
    final progress = (_teachIndex + 1) / total.clamp(1, 99);
    final isLastCard = _teachIndex == total - 1;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final unitColor = AppColors.fromHex(widget.unit.colorHex);

    return Scaffold(
      key: const ValueKey('phase_learn_words'),
      body: SafeArea(
        child: Column(
          children: [
            // Top bar with progress + "Skip to Quiz" + Restart menu
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 28),
                    onPressed: () async {
                      await _saveCheckpoint();
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: progress),
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        builder: (context, val, _) {
                          return LinearProgressIndicator(
                            value: val,
                            minHeight: 12,
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .outline
                                .withValues(alpha: 0.45),
                            valueColor: const AlwaysStoppedAnimation(
                              AppColors.sky,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: _startQuizPhase,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                    ),
                    child: const Text(
                      'Skip to Quiz',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  _buildOverflowMenu(),
                ],
              ),
            ),

            _buildResumeChip(),

            // Mascot + Phase 1 banner
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
              child: Row(
                children: [
                  MascotAvatar(
                    mood: _teachAudioPulse ? MascotMood.happy : MascotMood.idle,
                    size: 60,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.sky.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'STEP 1 OF 2 • LEARN NEW WORDS (${_teachIndex + 1}/$total)',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.skyDark,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.lesson.title,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontSize: 18),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Swipeable / Tappable Vocab Cards
            Expanded(
              child: PageView.builder(
                controller: _teachPageController,
                itemCount: total,
                onPageChanged: (idx) {
                  setState(() {
                    _teachIndex = idx;
                    _resumeBannerText = null;
                  });
                  _saveCheckpoint(
                    overridePhase: _LessonPhase.learnWords,
                    overrideIndex: idx,
                  );
                  widget.appState.audio.speak(_teachCards[idx].vocab.spanish);
                },
                itemBuilder: (context, idx) {
                  final card = _teachCards[idx];
                  final v = card.vocab;

                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                    child: Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                        side: BorderSide(
                          color: unitColor.withValues(alpha: 0.55),
                          width: 2.2,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _MiniBadge(label: v.cefr, color: unitColor),
                                const SizedBox(width: 8),
                                _MiniBadge(
                                  label: v.partOfSpeech.toUpperCase(),
                                  color: AppColors.sky,
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            GestureDetector(
                              onTap: () => _playTeachAudio(v.spanish),
                              child: Text(
                                v.spanish,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 30,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              v.english,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 19,
                                color: unitColor,
                              ),
                            ),
                            if (v.pronunciation.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppColors.darkBg
                                      : AppColors.lightSurface,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'Say it: /${v.pronunciation}/',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            // Pulsing 1.0x and 0.65x TTS Buttons
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                PulsingAudioButton(
                                  label: 'Listen 1.0x',
                                  onPressed: () => _playTeachAudio(v.spanish),
                                ),
                                const SizedBox(width: 12),
                                PulsingAudioButton(
                                  slow: true,
                                  label: 'Slow 0.65x',
                                  onPressed: () =>
                                      _playTeachAudio(v.spanish, slow: true),
                                ),
                              ],
                            ),
                            if (v.exampleEs.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              InkWell(
                                onTap: () => _playTeachAudio(v.exampleEs),
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? AppColors.darkBg
                                        : AppColors.lightSurface,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outline,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.play_circle_fill_rounded,
                                        color: AppColors.sky,
                                        size: 28,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              v.exampleEs,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              v.exampleEn,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(fontSize: 13.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            if (card.grammarNote != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.gold.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.goldDark
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.lightbulb_rounded,
                                      color: AppColors.goldDark,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        card.grammarNote!,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Page indicator dots
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(total, (i) {
                  final active = i == _teachIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: active ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: active
                          ? AppColors.emerald
                          : Theme.of(context)
                              .colorScheme
                              .outline
                              .withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  );
                }),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
              child: TactileButton(
                color: isLastCard ? AppColors.emerald : AppColors.sky,
                onPressed: _advanceTeachCard,
                child: Text(
                  isLastCard ? 'START QUIZ! →' : 'GOT IT → NEXT',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // PHASE 2: GAMIFIED QUIZ WITH VOCAB PEEK, MISTAKE REVIEW & CHECKPOINTING
  // ===========================================================================
  Widget _buildQuizPhase(BuildContext context) {
    final progress = (_currentIndex + (_checked && _lastCorrect ? 1 : 0)) /
        _queue.length.clamp(1, 999);
    final mood = !_checked
        ? MascotMood.idle
        : (_lastCorrect ? MascotMood.happy : MascotMood.encouraging);

    return Scaffold(
      key: const ValueKey('phase_quiz'),
      body: SafeArea(
        child: Column(
          children: [
            // Top Animated Progress Bar + Vocab Cards Book Icon + Restart Menu
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 4, 6),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 28),
                    onPressed: () async {
                      await _saveCheckpoint();
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: progress),
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        builder: (context, val, _) {
                          return LinearProgressIndicator(
                            value: val,
                            minHeight: 14,
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .outline
                                .withValues(alpha: 0.45),
                            valueColor: AlwaysStoppedAnimation(
                              _isMistakeReview
                                  ? AppColors.streakOrange
                                  : AppColors.emerald,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (_isMistakeReview
                              ? AppColors.streakOrange
                              : AppColors.emerald)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${_currentIndex + 1}/${_queue.length}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: _isMistakeReview
                            ? AppColors.streakOrange
                            : AppColors.emerald,
                      ),
                    ),
                  ),
                  if (_teachCards.isNotEmpty)
                    IconButton(
                      tooltip: 'Vocab Cards',
                      onPressed: () => _showVocabPeekSheet(context),
                      icon: const Icon(
                        Icons.menu_book_rounded,
                        color: AppColors.sky,
                        size: 24,
                      ),
                    ),
                  _buildOverflowMenu(),
                ],
              ),
            ),

            _buildResumeChip(),

            // Exercise Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_isMistakeReview)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.streakOrange.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.replay_rounded,
                                size: 16,
                                color: AppColors.streakOrange,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'MISTAKE REVIEW • LET\'S MASTER THIS ONE!',
                                style: TextStyle(
                                  color: AppColors.streakOrangeDark,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 11,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        MascotAvatar(mood: mood, size: 58),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _exerciseHeader(_exercise.type),
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontSize: 19),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildExerciseContent(context),
                  ],
                ),
              ),
            ),

            // Bottom Action Bar OR Sliding Green/Red Feedback Drawer
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              transitionBuilder: (child, anim) {
                return SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.35),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
                  ),
                  child: FadeTransition(opacity: anim, child: child),
                );
              },
              child: _checked
                  ? _buildFeedbackDrawer(context)
                  : _buildCheckBar(context),
            ),
          ],
        ),
      ),
    );
  }

  String _exerciseHeader(ExerciseType type) {
    switch (type) {
      case ExerciseType.wordBank:
        return _exercise.promptLang == 'es'
            ? 'Translate to English'
            : 'Translate to Spanish';
      case ExerciseType.freeText:
        return 'Write this in Spanish';
      case ExerciseType.multipleChoice:
        return 'Select the correct meaning';
      case ExerciseType.listening:
        return 'What do you hear?';
      case ExerciseType.matchPairs:
        return 'Tap the matching pairs';
      case ExerciseType.fillBlank:
        return 'Complete the sentence';
      case ExerciseType.conjugation:
        return 'Complete the verb conjugation';
    }
  }

  Widget _buildAudioPromptRow(String spanishText) {
    return Row(
      children: [
        PulsingAudioButton(
          label: '1.0x',
          onPressed: () => widget.appState.audio.speak(spanishText),
        ),
        const SizedBox(width: 10),
        PulsingAudioButton(
          slow: true,
          label: '0.65x',
          onPressed: () =>
              widget.appState.audio.speak(spanishText, slow: true),
        ),
      ],
    );
  }

  Widget _buildExerciseContent(BuildContext context) {
    switch (_exercise.type) {
      case ExerciseType.multipleChoice:
        return _buildMultipleChoice(context);
      case ExerciseType.wordBank:
        return _buildWordBank(context);
      case ExerciseType.listening:
        return _buildListening(context);
      case ExerciseType.fillBlank:
        return _buildFillBlank(context);
      case ExerciseType.matchPairs:
        return _buildMatchPairs(context);
      case ExerciseType.conjugation:
        return _buildConjugation(context);
      case ExerciseType.freeText:
        return _buildFreeText(context);
    }
  }

  Widget _buildMultipleChoice(BuildContext context) {
    final ex = _exercise;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (ex.iconEmoji.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Text(
                          ex.iconEmoji,
                          style: const TextStyle(fontSize: 34),
                        ),
                      ),
                    Expanded(
                      child: Text(
                        ex.prompt,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 19,
                        ),
                      ),
                    ),
                  ],
                ),
                if (ex.audioText.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildAudioPromptRow(ex.audioText),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        ...List.generate(ex.options.length, (idx) {
          final selected = _selectedOptionIndex == idx;
          final showCorrect = _checked && idx == ex.correctIndex;
          final showWrong = _checked && selected && idx != ex.correctIndex;

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SizedBox(
              width: double.infinity,
              child: TactileTile(
                selected: selected && !_checked,
                correct: showCorrect,
                wrong: showWrong,
                onTap: _checked
                    ? null
                    : () => setState(() => _selectedOptionIndex = idx),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: selected
                              ? AppColors.sky
                              : Theme.of(context).colorScheme.outline,
                          width: 2,
                        ),
                      ),
                      child: Text(
                        '${idx + 1}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        ex.options[idx],
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildWordBank(BuildContext context) {
    final ex = _exercise;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ex.prompt,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
                if (ex.promptLang == 'es' && ex.audioText.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildAudioPromptRow(ex.audioText),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Theme.of(context).colorScheme.outline,
              width: 2,
            ),
          ),
          child: _selectedBankIndices.isEmpty
              ? Center(
                  child: Text(
                    'Tap words below to build your answer...',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _selectedBankIndices.map((bankIdx) {
                    return TactileTile(
                      selected: true,
                      onTap: _checked
                          ? null
                          : () => setState(
                                () => _selectedBankIndices.remove(bankIdx),
                              ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Text(
                        ex.wordBank[bankIdx],
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    );
                  }).toList(),
                ),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 9,
          runSpacing: 10,
          children: List.generate(ex.wordBank.length, (i) {
            final used = _selectedBankIndices.contains(i);
            return TactileTile(
              disabled: used,
              onTap: (_checked || used)
                  ? null
                  : () {
                      if (ex.promptLang == 'en') {
                        widget.appState.audio.speak(ex.wordBank[i]);
                      }
                      setState(() => _selectedBankIndices.add(i));
                    },
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                ex.wordBank[i],
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildListening(BuildContext context) {
    final ex = _exercise;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PulsingAudioButton(
              large: true,
              label: 'NORMAL 1.0x',
              onPressed: () => widget.appState.audio.speak(ex.audioText),
            ),
            const SizedBox(width: 14),
            PulsingAudioButton(
              large: true,
              slow: true,
              label: 'SLOW 0.65x',
              onPressed: () =>
                  widget.appState.audio.speak(ex.audioText, slow: true),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: _checked
                  ? null
                  : () => setState(
                        () => _listeningKeyboardMode = !_listeningKeyboardMode,
                      ),
              icon: Icon(
                _listeningKeyboardMode
                    ? Icons.grid_view_rounded
                    : Icons.keyboard_rounded,
              ),
              label: Text(
                _listeningKeyboardMode ? 'Use Word Bank' : 'Use Keyboard',
              ),
            ),
            TextButton.icon(
              onPressed: _checked ? null : _skipListeningExercise,
              icon: const Icon(Icons.volume_off_rounded, size: 18),
              label: const Text("Can't listen now"),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_listeningKeyboardMode) ...[
          TextField(
            controller: _textController,
            enabled: !_checked,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Type the Spanish sentence you heard...',
            ),
          ),
          const SizedBox(height: 12),
          SpanishAccentBar(
            controller: _textController,
            onChanged: () => setState(() {}),
          ),
        ] else ...[
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 80),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Theme.of(context).colorScheme.outline,
                width: 2,
              ),
            ),
            child: _selectedBankIndices.isEmpty
                ? Center(
                    child: Text(
                      'Build what you hear...',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _selectedBankIndices.map((idx) {
                      return TactileTile(
                        selected: true,
                        onTap: _checked
                            ? null
                            : () => setState(
                                  () => _selectedBankIndices.remove(idx),
                                ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 9,
                        ),
                        child: Text(
                          ex.wordBank[idx],
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 9,
            children: List.generate(ex.wordBank.length, (i) {
              final used = _selectedBankIndices.contains(i);
              return TactileTile(
                disabled: used,
                onTap: (_checked || used)
                    ? null
                    : () => setState(() => _selectedBankIndices.add(i)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                child: Text(
                  ex.wordBank[i],
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }

  Widget _buildFillBlank(BuildContext context) {
    final ex = _exercise;
    final filledWord = _selectedBlankOption ?? '______';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      height: 1.45,
                    ),
                    children: [
                      TextSpan(text: ex.sentenceBefore),
                      TextSpan(
                        text: ' $filledWord ',
                        style: TextStyle(
                          color: _selectedBlankOption == null
                              ? AppColors.sky
                              : (_checked
                                  ? (_lastCorrect
                                      ? AppColors.emerald
                                      : AppColors.coral)
                                  : AppColors.sky),
                          decoration: TextDecoration.underline,
                          decorationThickness: 2.5,
                        ),
                      ),
                      TextSpan(text: ex.sentenceAfter),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  ex.translation,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontSize: 14),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.4,
          children: ex.options.map((opt) {
            final selected = _selectedBlankOption == opt;
            final showCorrect = _checked && opt == ex.correctAnswer;
            final showWrong = _checked && selected && opt != ex.correctAnswer;
            return TactileTile(
              selected: selected && !_checked,
              correct: showCorrect,
              wrong: showWrong,
              onTap: _checked
                  ? null
                  : () {
                      widget.appState.audio.speak(opt);
                      setState(() => _selectedBlankOption = opt);
                    },
              child: Center(
                child: Text(
                  opt,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildMatchPairs(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            const Icon(Icons.timer_outlined, size: 18, color: AppColors.sky),
            const SizedBox(width: 6),
            Text(
              _matchTimerEnabled
                  ? 'Timed: ${_matchSecondsElapsed}s'
                  : 'Untimed Mode',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            Switch(
              value: _matchTimerEnabled,
              onChanged: _checked ? null : _toggleMatchTimer,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: _leftSpanish.map((es) {
                  final matched = _matchedSpanish.contains(es);
                  final selected = _selectedSpanish == es;
                  final wrong = _wrongSpanish == es;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SizedBox(
                      width: double.infinity,
                      child: TactileTile(
                        selected: selected,
                        correct: matched,
                        wrong: wrong,
                        disabled: matched,
                        onTap: matched
                            ? null
                            : () => _handleMatchTap(spanish: es),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 14,
                        ),
                        child: Text(
                          es,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: _rightEnglish.map((en) {
                  final matched = _matchedEnglish.contains(en);
                  final selected = _selectedEnglish == en;
                  final wrong = _wrongEnglish == en;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SizedBox(
                      width: double.infinity,
                      child: TactileTile(
                        selected: selected,
                        correct: matched,
                        wrong: wrong,
                        disabled: matched,
                        onTap: matched
                            ? null
                            : () => _handleMatchTap(english: en),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 14,
                        ),
                        child: Text(
                          en,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildConjugation(BuildContext context) {
    final ex = _exercise;
    final usedChoices = _filledConjugations.values.toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ex.verb,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                        color: AppColors.purple,
                      ),
                    ),
                    Text(
                      '${ex.verbMeaning} • ${ex.tense}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => widget.appState.audio.speak(ex.verb),
                  icon: const Icon(
                    Icons.volume_up_rounded,
                    color: AppColors.sky,
                    size: 28,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: List.generate(ex.conjugationRows.length, (i) {
                final row = ex.conjugationRows[i];
                final isBlank = ex.blankIndices.contains(i);
                final filled = _filledConjugations[i];
                final isActive = _activeConjugationBlank == i;
                final isRowCorrect = _checked &&
                    isBlank &&
                    filled != null &&
                    AnswerChecker.check(
                      userAnswer: filled,
                      correctAnswer: row.form,
                    ).isCorrect;
                final isRowWrong = _checked && isBlank && !isRowCorrect;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 112,
                        child: Text(
                          row.pronoun,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Expanded(
                        child: isBlank
                            ? InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: _checked
                                    ? null
                                    : () {
                                        setState(() {
                                          if (filled != null && isActive) {
                                            _filledConjugations.remove(i);
                                          } else {
                                            _activeConjugationBlank = i;
                                          }
                                        });
                                      },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isRowCorrect
                                        ? AppColors.emerald
                                            .withValues(alpha: 0.16)
                                        : isRowWrong
                                            ? AppColors.coral
                                                .withValues(alpha: 0.16)
                                            : isActive
                                                ? AppColors.sky
                                                    .withValues(alpha: 0.14)
                                                : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isRowCorrect
                                          ? AppColors.emerald
                                          : isRowWrong
                                              ? AppColors.coral
                                              : isActive
                                                  ? AppColors.sky
                                                  : Theme.of(context)
                                                      .colorScheme
                                                      .outline,
                                      width: 2,
                                    ),
                                  ),
                                  child: Text(
                                    filled ?? 'Tap to fill...',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                      color: filled == null
                                          ? Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.color
                                          : null,
                                    ),
                                  ),
                                ),
                              )
                            : Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Text(
                                  row.form,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 9,
          children: ex.conjugationChoices.map((choice) {
            final used = usedChoices.contains(choice);
            return TactileTile(
              disabled: used,
              onTap: (_checked || used)
                  ? null
                  : () {
                      widget.appState.audio.speak(choice);
                      setState(() {
                        final target = _activeConjugationBlank ??
                            ex.blankIndices.firstWhere(
                              (idx) => !_filledConjugations.containsKey(idx),
                              orElse: () => ex.blankIndices.first,
                            );
                        _filledConjugations[target] = choice;
                        final nextEmpty = ex.blankIndices
                            .where((idx) => !_filledConjugations.containsKey(idx))
                            .toList();
                        _activeConjugationBlank =
                            nextEmpty.isNotEmpty ? nextEmpty.first : null;
                      });
                    },
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                choice,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildFreeText(BuildContext context) {
    final ex = _exercise;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ex.prompt,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
                if (ex.hint.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    ex.hint,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _textController,
          enabled: !_checked,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Type your Spanish translation here...',
          ),
        ),
        const SizedBox(height: 14),
        SpanishAccentBar(
          controller: _textController,
          onChanged: () => setState(() {}),
        ),
      ],
    );
  }

  Widget _buildCheckBar(BuildContext context) {
    return Container(
      key: const ValueKey('check_bar'),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
      child: TactileButton(
        color: AppColors.emerald,
        onPressed: _canCheck ? _checkAnswer : null,
        child: const Text('CHECK'),
      ),
    );
  }

  Widget _buildFeedbackDrawer(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = _lastCorrect
        ? (isDark ? const Color(0xFF1A3316) : AppColors.emeraldSoft)
        : (isDark ? const Color(0xFF3E191B) : AppColors.coralSoft);
    final accent = _lastCorrect ? AppColors.emerald : AppColors.coral;

    return Container(
      key: ValueKey('feedback_${_currentIndex}_$_lastCorrect'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: accent, width: 2.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _lastCorrect
                    ? Icons.check_circle_rounded
                    : Icons.favorite_rounded,
                color: accent,
                size: 28,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _feedbackHeading,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    color: accent,
                  ),
                ),
              ),
              if (_exercise.audioText.isNotEmpty)
                IconButton(
                  onPressed: () =>
                      widget.appState.audio.speak(_exercise.audioText),
                  icon: Icon(Icons.volume_up_rounded, color: accent),
                ),
            ],
          ),
          if (_accentNote && _correctDisplay.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Pay attention to accents: $_correctDisplay',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: AppColors.streakOrangeDark,
              ),
            ),
          ] else if (!_lastCorrect && _correctDisplay.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Correct answer: $_correctDisplay',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: accent,
              ),
            ),
          ],
          if (_feedbackDetail.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _feedbackDetail,
              style: const TextStyle(fontSize: 14, height: 1.35),
            ),
          ],
          const SizedBox(height: 14),
          TactileButton(
            color: accent,
            onPressed: _continueNext,
            child: const Text('CONTINUE'),
          ),
        ],
      ),
    );
  }

  Widget _buildCompletionScreen(BuildContext context) {
    final totalAnswered =
        _answeredCorrectly.length + _answeredIncorrectly.length;
    final accuracy = totalAnswered == 0
        ? 100
        : ((_answeredCorrectly.length / totalAnswered) * 100).round();

    return Scaffold(
      key: const ValueKey('phase_completed'),
      body: Stack(
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Spacer(),
                  const MascotAvatar(mood: MascotMood.celebrating, size: 142),
                  const SizedBox(height: 20),
                  Text(
                    '¡Lección completada!',
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(color: AppColors.emerald),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${widget.unit.title} • ${widget.lesson.title}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: _CelebrationStatCard(
                          label: 'TOTAL XP',
                          value: '+${widget.lesson.xpReward}',
                          color: AppColors.gold,
                          icon: Icons.bolt_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _CelebrationStatCard(
                          label: 'ACCURACY',
                          value: '$accuracy%',
                          color: AppColors.emerald,
                          icon: Icons.track_changes_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _CelebrationStatCard(
                          label: 'STREAK',
                          value: '${widget.appState.profile.currentStreak}d',
                          color: AppColors.streakOrange,
                          icon: Icons.local_fire_department_rounded,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${_teachCards.length} words taught • $_firstPassTotal quiz exercises mastered',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const Spacer(),
                  TactileButton(
                    color: AppColors.emerald,
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('CONTINUE'),
                  ),
                ],
              ),
            ),
          ),
          const Positioned.fill(child: ConfettiOverlay()),
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w900,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _CelebrationStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _CelebrationStatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
