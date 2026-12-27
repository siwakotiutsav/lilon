import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/curriculum_models.dart';
import '../models/language_models.dart';
import '../models/user_progress_models.dart';
import '../services/community_catalog_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/answer_checker.dart';
import '../utils/lesson_vocab_helper.dart';
import '../utils/responsive_layout.dart';
import '../utils/word_hint_lookup.dart';
import '../widgets/community_attribution_bar.dart';
import '../widgets/community_voice_banner.dart';
import '../widgets/confetti_overlay.dart';
import '../widgets/hintable_spanish_text.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/pulsing_audio_button.dart';
import '../widgets/speaking_exercise_panel.dart';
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
  late Set<String> _lessonVocabKeys;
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
  int _comboStreak = 0;

  // Resume banner & hint reaction state
  String? _resumeBannerText;
  bool _hintThinkingActive = false;
  WordHintInfo? _wordBankHint;
  bool _wordBankHintIsNew = false;

  // Non-blocking lesson community voice download prompt state (v4.5.5)
  LessonVoiceAvailability? _voiceAvailability;
  bool _downloadingLessonVoices = false;
  double _voiceDownloadProgress = 0.0;
  String? _voiceDownloadBannerStatus;
  bool _voiceDownloadPromptDismissed = false;

  // Feedback drawer state
  bool _checked = false;
  bool _lastCorrect = false;
  String _feedbackHeading = '';
  String _feedbackDetail = '';
  String _correctDisplay = '';

  // Word bank / Listening tile state (zero free-text typing!)
  List<int> _selectedBankIndices = [];

  // Multiple choice & Fill-in-the-blank state
  int? _selectedOptionIndex;
  String? _selectedBlankOption;

  // Speaking drill state (offline Spanish Whisper + Auto-VAD)
  double? _speechScore;
  bool _speakingConfirmed = false;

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
  Timer? _autoSpeakTimer;
  Timer? _hintThinkingTimer;
  Timer? _teachPulseTimer;
  Timer? _wrongMatchTimer;
  int _matchMistakes = 0;

  // Conjugation drill state
  final Map<int, String> _filledConjugations = {};
  int? _activeConjugationBlank;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Non-blocking check for available community voices strictly for the
    // active learning language (prompts learner with Download Now / Not Now)
    unawaited(_checkLessonVoicesAvailability());

    _teachCards = LessonVocabHelper.buildTeachCards(widget.unit, widget.lesson);
    _lessonVocabKeys = {
      for (final c in _teachCards) ...WordHintLookup.extractWordKeys(c.vocab.spanish),
      for (final v in widget.unit.vocabulary) ...WordHintLookup.extractWordKeys(v.spanish),
    };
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
        _autoSpeakTimer?.cancel();
        _autoSpeakTimer = Timer(const Duration(milliseconds: 350), () {
          if (mounted &&
              _phase == _LessonPhase.learnWords &&
              widget.appState.isActiveLanguageTtsSupported) {
            widget.appState.speakTargetText(
              _teachCards.first.vocab.spanish,
              wordId: _teachCards.first.vocab.id,
              audioClip: _teachCards.first.vocab.audio,
              lessonScopeKey: widget.lesson.id,
            );
          }
        });
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _saveCheckpoint();
      });
    }
  }

  Future<void> _checkLessonVoicesAvailability() async {
    final avail = await widget.appState.checkMissingVoicesForLesson(
      widget.unit,
      widget.lesson,
    );
    if (!mounted) return;
    if (avail.hasDownloadableVoices) {
      setState(() {
        _voiceAvailability = avail;
      });
    }
  }

  Future<void> _downloadLessonVoices() async {
    widget.appState.hapticLight();
    setState(() {
      _downloadingLessonVoices = true;
      _voiceDownloadProgress = 0.08;
      _voiceDownloadBannerStatus =
          'Downloading verified ${widget.appState.activeCourse.name} voices...';
    });
    try {
      final res = await widget.appState.downloadMissingVoicesForLesson(
        widget.unit,
        widget.lesson,
        onClipProgress: (done, total) {
          if (!mounted) return;
          setState(() {
            _voiceDownloadProgress =
                total > 0 ? (done / total).clamp(0.08, 0.98) : 0.9;
            _voiceDownloadBannerStatus =
                'Verifying & saving voices ($done / $total)...';
          });
        },
      );
      if (!mounted) return;
      final downloaded = res.newlyDownloadedCount;
      setState(() {
        _downloadingLessonVoices = false;
        _voiceDownloadProgress = 1.0;
        _voiceAvailability = null;
        _voiceDownloadBannerStatus = downloaded > 0
            ? 'Downloaded $downloaded verified voice clip${downloaded == 1 ? '' : 's'} — ready to play!'
            : 'Community voices are already up to date!';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloadingLessonVoices = false;
        _voiceDownloadBannerStatus =
            'Could not download voices right now — using clean fallback audio.';
      });
    }
  }

  Widget _buildLessonVoicePromptBanner() {
    if (_voiceDownloadPromptDismissed) return const SizedBox.shrink();
    final avail = _voiceAvailability;
    final showPrompt = avail != null && avail.hasDownloadableVoices;
    final showProgressOrStatus =
        _downloadingLessonVoices || _voiceDownloadBannerStatus != null;
    if (!showPrompt && !showProgressOrStatus) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final langName = widget.appState.activeCourse.name;
    final count = avail?.promptClipCount ?? 0;
    final scopeLabel = (avail?.isLessonSpecific ?? true)
        ? 'this lesson'
        : langName;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 6),
      child: ResponsiveCenterContainer(
        maxWidth: ResponsiveLayout.maxLessonWidth,
        child: Container(
          key: const ValueKey('lesson_voice_download_banner'),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: isDark
                ? AppColors.prayerTeal.withValues(alpha: 0.16)
                : AppColors.prayerTeal.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.prayerTeal.withValues(alpha: 0.45),
              width: 1.4,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.record_voice_over_rounded,
                    color: AppColors.prayerTeal,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      showPrompt
                          ? 'Community voices are available for $scopeLabel ($count clip${count == 1 ? '' : 's'}). Download now for real human pronunciation?'
                          : (_voiceDownloadBannerStatus ?? ''),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                  if (!showPrompt && !_downloadingLessonVoices)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Dismiss',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() {
                        _voiceDownloadBannerStatus = null;
                      }),
                    ),
                ],
              ),
              if (_downloadingLessonVoices) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  key: const ValueKey('lesson_voice_download_progress'),
                  value: _voiceDownloadProgress.clamp(0.0, 1.0),
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(6),
                ),
                if (_voiceDownloadBannerStatus != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    _voiceDownloadBannerStatus!,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.prayerTeal,
                    ),
                  ),
                ],
              ] else if (showPrompt) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.icon(
                      key: const ValueKey('lesson_voice_download_now_btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.prayerTeal,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                      onPressed: _downloadLessonVoices,
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text(
                        'Download Now',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('lesson_voice_not_now_btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () {
                        widget.appState.hapticLight();
                        widget.appState
                            .declineLessonVoicePromptForActiveLanguage();
                        setState(() {
                          _voiceDownloadPromptDismissed = true;
                          _voiceAvailability = null;
                        });
                      },
                      child: const Text(
                        'Not Now / Use Fallback',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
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
    _autoSpeakTimer?.cancel();
    _hintThinkingTimer?.cancel();
    _teachPulseTimer?.cancel();
    _wrongMatchTimer?.cancel();
    _teachPageController.dispose();
    widget.appState.audio.stopSpeaking();
    super.dispose();
  }

  Exercise get _exercise => _queue[_currentIndex];
  bool get _isMistakeReview => _currentIndex >= _firstPassTotal;

  CharacterType get _currentCharacter {
    // Gopi the parrot guides listening & speaking drills; Kale celebrates combos!
    if (_exercise.type == ExerciseType.listening ||
        _exercise.type == ExerciseType.speaking) {
      return CharacterType.parrot;
    }
    if (_comboStreak >= 3) {
      return CharacterType.dog;
    }
    final humans = CharacterType.humanCompanions;
    return humans[(widget.lesson.order + _currentIndex) % humans.length];
  }

  String _spanishPhraseFor(Exercise ex) {
    if (ex.audioText.isNotEmpty) return ex.audioText;
    if (ex.type == ExerciseType.fillBlank) {
      return '${ex.sentenceBefore}${ex.correctAnswer}${ex.sentenceAfter}';
    }
    if (ex.type == ExerciseType.wordBank && ex.promptLang == 'en') {
      return ex.correctAnswer;
    }
    if (ex.type == ExerciseType.speaking) {
      return ex.correctAnswer.isNotEmpty ? ex.correctAnswer : ex.prompt;
    }
    if (ex.type == ExerciseType.conjugation && ex.conjugationRows.isNotEmpty) {
      return ex.verb;
    }
    return '';
  }

  void _triggerHintThinking() {
    setState(() => _hintThinkingActive = true);
    _hintThinkingTimer?.cancel();
    _hintThinkingTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _hintThinkingActive = false);
    });
  }

  void _peekWordBankTile(String spanishWord, bool isNew) {
    widget.appState.hapticLight();
    widget.appState.dismissHintNudge();
    _triggerHintThinking();
    final info = widget.appState.wordHints.lookup(spanishWord);
    setState(() {
      if (_wordBankHint != null && _wordBankHint!.spanish == info.spanish) {
        _wordBankHint = null;
      } else {
        _wordBankHint = info;
        _wordBankHintIsNew = isNew;
      }
    });
  }

  Future<void> _saveCheckpoint({
    int? overrideIndex,
    _LessonPhase? overridePhase,
  }) async {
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
      _comboStreak = 0;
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

  Future<void> _playTeachAudio(
    String text, {
    bool slow = false,
    double? speed,
    AudioClipMetadata? audioClip,
    String? wordId,
  }) async {
    widget.appState.hapticLight();
    setState(() => _teachAudioPulse = true);
    _teachPulseTimer?.cancel();
    _teachPulseTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _teachAudioPulse = false);
    });
    final res = await widget.appState.speakTargetText(
      text,
      slow: slow,
      speed: speed,
      audioClip: audioClip,
      wordId: wordId,
      lessonScopeKey: widget.lesson.id,
    );
    if (!mounted) return;
    if (!res.played) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              res.message.isNotEmpty
                  ? res.message
                  : 'Pronunciation audio is not available for this lesson yet.',
            ),
          ),
        );
    }
  }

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
                                          widget.appState.speakTargetText(
                                        v.spanish,
                                        wordId: v.id,
                                        audioClip: v.audio,
                                        lessonScopeKey: widget.lesson.id,
                                      ),
                                      icon: const Icon(
                                        Icons.volume_up_rounded,
                                        color: AppColors.sky,
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () =>
                                          widget.appState.speakTargetText(
                                        v.spanish,
                                        slow: true,
                                        wordId: v.id,
                                        audioClip: v.audio,
                                        lessonScopeKey: widget.lesson.id,
                                      ),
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
                                    onTap: () =>
                                        widget.appState.speakTargetText(
                                      v.exampleEs,
                                      lessonScopeKey: widget.lesson.id,
                                    ),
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
    _autoSpeakTimer?.cancel();
    _hintThinkingTimer?.cancel();
    _wrongMatchTimer?.cancel();
    _checked = false;
    _lastCorrect = false;
    _feedbackHeading = '';
    _feedbackDetail = '';
    _correctDisplay = '';
    _hintThinkingActive = false;
    _wordBankHint = null;
    _wordBankHintIsNew = false;

    _selectedBankIndices = [];
    _selectedOptionIndex = null;
    _selectedBlankOption = null;

    _speechScore = null;
    _speakingConfirmed = false;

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
    } else if ((ex.type == ExerciseType.listening ||
            (ex.type == ExerciseType.speaking &&
                !widget.appState.audio.isWhisperInstalled) ||
            (ex.type == ExerciseType.wordBank && ex.promptLang == 'es')) &&
        ex.audioText.isNotEmpty) {
      _autoSpeakTimer?.cancel();
      _autoSpeakTimer = Timer(const Duration(milliseconds: 280), () {
        if (mounted && _phase == _LessonPhase.quiz) {
          widget.appState.speakTargetText(
            ex.audioText,
            wordId: ex.vocabId,
            audioClip: _audioClipForText(ex.audioText),
            lessonScopeKey: widget.lesson.id,
          );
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
      case ExerciseType.listening:
        return _selectedBankIndices.isNotEmpty;
      case ExerciseType.multipleChoice:
        return _selectedOptionIndex != null;
      case ExerciseType.fillBlank:
        return _selectedBlankOption != null;
      case ExerciseType.matchPairs:
        return _matchedSpanish.length == _exercise.pairs.length;
      case ExerciseType.conjugation:
        return _exercise.blankIndices
            .every((idx) => _filledConjugations.containsKey(idx));
      case ExerciseType.speaking:
        return _speakingConfirmed || (_speechScore != null && _speechScore! >= 0.8);
    }
  }

  void _skipAudioExercise() {
    widget.appState.hapticLight();
    widget.appState.audio.stopSpeaking();
    _continueNext();
  }

  void _handleMatchTap({String? spanish, String? english}) {
    if (_checked) return;
    if (spanish != null) {
      if (_matchedSpanish.contains(spanish)) return;
      widget.appState.speakTargetText(
        spanish,
        audioClip: _audioClipForText(spanish),
        lessonScopeKey: widget.lesson.id,
      );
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
        _wrongMatchTimer?.cancel();
        _wrongMatchTimer = Timer(const Duration(milliseconds: 550), () {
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
      _comboStreak++;
    } else {
      _answeredIncorrectly.add(_exercise.id);
      _comboStreak = 0;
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

  void _checkAnswer() {
    final ex = _exercise;
    bool isCorrect = false;
    String correctText = ex.correctAnswer;

    switch (ex.type) {
      case ExerciseType.wordBank:
      case ExerciseType.listening:
        final built = _selectedBankIndices.map((i) => ex.wordBank[i]).join(' ');
        final res = AnswerChecker.check(
          userAnswer: built,
          correctAnswer: ex.correctAnswer,
          acceptedAnswers: ex.acceptedAnswers,
        );
        isCorrect = res.isCorrect;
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

      case ExerciseType.speaking:
        isCorrect =
            _speakingConfirmed || (_speechScore != null && _speechScore! >= 0.8);
        break;

      case ExerciseType.matchPairs:
        isCorrect = true;
        break;
    }

    final phraseToSpeak = _spanishPhraseFor(ex);

    if (isCorrect) {
      _answeredCorrectly.add(ex.id);
      _sessionXpEarned += 3;
      _comboStreak++;
      widget.appState.hapticMedium();
      SystemSound.play(SystemSoundType.click);
      if (phraseToSpeak.isNotEmpty) {
        widget.appState.speakTargetText(
          phraseToSpeak,
          wordId: ex.vocabId,
          audioClip: _audioClipForText(phraseToSpeak),
          lessonScopeKey: widget.lesson.id,
        );
      }
    } else {
      _answeredIncorrectly.add(ex.id);
      _comboStreak = 0;
      widget.appState.hapticHeavy();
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
      _resumeBannerText = null;
      _feedbackHeading = isCorrect
          ? (_comboStreak >= 3 ? '¡Increíble! $_comboStreak in a row!' : '¡Excelente!')
          : 'Good try — we will review this at the end!';
      _correctDisplay = correctText;
      _feedbackDetail = ex.explanation;
    });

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
        unitOverride: widget.unit,
      );
      if (mounted) {
        setState(() => _phase = _LessonPhase.completed);
      }
    }
  }

  void _handleKeyboardPlayAudio() {
    if (_phase == _LessonPhase.learnWords && _teachCards.isNotEmpty) {
      final card = _teachCards[_teachIndex.clamp(0, _teachCards.length - 1)];
      _playTeachAudio(
        card.vocab.spanish,
        audioClip: card.vocab.audio,
        wordId: card.vocab.id,
      );
      return;
    }
    if (_phase == _LessonPhase.quiz) {
      final phrase = _spanishPhraseFor(_exercise);
      if (phrase.isNotEmpty) {
        widget.appState.speakTargetText(
          phrase,
          wordId: _exercise.vocabId,
        );
      }
    }
  }

  void _handleKeyboardEnter() {
    if (_phase == _LessonPhase.learnWords) {
      _advanceTeachCard();
      return;
    }
    if (_phase == _LessonPhase.quiz) {
      if (_checked) {
        _continueNext();
      } else if (_canCheck) {
        _checkAnswer();
      }
      return;
    }
    if (_phase == _LessonPhase.completed && mounted) {
      Navigator.of(context).pop();
    }
  }

  void _handleKeyboardOptionDigit(int zeroBasedIndex) {
    if (_phase != _LessonPhase.quiz || _checked) return;
    if (_exercise.type == ExerciseType.multipleChoice &&
        zeroBasedIndex < _exercise.options.length) {
      widget.appState.hapticLight();
      setState(() => _selectedOptionIndex = zeroBasedIndex);
      return;
    }
    if (_exercise.type == ExerciseType.fillBlank &&
        zeroBasedIndex < _exercise.options.length) {
      widget.appState.hapticLight();
      setState(() => _selectedBlankOption = _exercise.options[zeroBasedIndex]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): _handleKeyboardPlayAudio,
        const SingleActivator(LogicalKeyboardKey.keyR): _handleKeyboardPlayAudio,
        const SingleActivator(LogicalKeyboardKey.enter): _handleKeyboardEnter,
        const SingleActivator(LogicalKeyboardKey.numpadEnter):
            _handleKeyboardEnter,
        const SingleActivator(LogicalKeyboardKey.digit1): () =>
            _handleKeyboardOptionDigit(0),
        const SingleActivator(LogicalKeyboardKey.digit2): () =>
            _handleKeyboardOptionDigit(1),
        const SingleActivator(LogicalKeyboardKey.digit3): () =>
            _handleKeyboardOptionDigit(2),
        const SingleActivator(LogicalKeyboardKey.digit4): () =>
            _handleKeyboardOptionDigit(3),
        const SingleActivator(LogicalKeyboardKey.escape): () async {
          await _saveCheckpoint();
          if (context.mounted) Navigator.of(context).maybePop();
        },
      },
      child: Focus(
        autofocus: true,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: switch (_phase) {
            _LessonPhase.learnWords => _buildLearnWordsPhase(context),
            _LessonPhase.quiz => _buildQuizPhase(context),
            _LessonPhase.completed => _buildCompletionScreen(context),
          },
        ),
      ),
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
    final chosenChar = CharacterType.fromId(widget.appState.profile.avatarId);

    return Scaffold(
      key: const ValueKey('phase_learn_words'),
      body: SafeArea(
        child: Column(
          children: [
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
            _buildLessonVoicePromptBanner(),

            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
              child: Row(
                children: [
                  MascotAvatar(
                    character: chosenChar,
                    clothingPack: widget.appState.activeClothingPack,
                    mood: _teachAudioPulse
                        ? MascotMood.speaking
                        : MascotMood.neutral,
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
                  if (widget.appState.isActiveLanguageTtsSupported) {
                    widget.appState.speakTargetText(
                      _teachCards[idx].vocab.spanish,
                      wordId: _teachCards[idx].vocab.id,
                      audioClip: _teachCards[idx].vocab.audio,
                      lessonScopeKey: widget.lesson.id,
                    );
                  }
                },
                itemBuilder: (context, idx) {
                  final card = _teachCards[idx];
                  final v = card.vocab;
                  final isNew = !widget.appState.isWordSeen(v.spanish);

                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                    child: Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                        side: BorderSide(
                          color: isNew
                              ? AppColors.purple.withValues(alpha: 0.65)
                              : unitColor.withValues(alpha: 0.55),
                          width: 2.2,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              children: [
                                if (isNew)
                                  const _MiniBadge(
                                    label: '✨ NEW WORD',
                                    color: AppColors.purpleDark,
                                  ),
                                _MiniBadge(label: v.cefr, color: unitColor),
                                _MiniBadge(
                                  label: v.partOfSpeech.toUpperCase(),
                                  color: AppColors.sky,
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            GestureDetector(
                              onTap: () => _playTeachAudio(
                                v.spanish,
                                audioClip: v.audio,
                                wordId: v.id,
                              ),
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
                            ValueListenableBuilder<bool>(
                              valueListenable:
                                  widget.appState.audio.isAudioLoadingNotifier,
                              builder: (_, loading, __) {
                                return Column(
                                  children: [
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 10,
                                      alignment: WrapAlignment.center,
                                      children: [
                                        PulsingAudioButton(
                                          label: 'Listen',
                                          loading: loading,
                                          onPressed: () => _playTeachAudio(
                                            v.spanish,
                                            audioClip: v.audio,
                                            wordId: v.id,
                                          ),
                                        ),
                                        PulsingAudioButton(
                                          slow: true,
                                          label: 'Slow 0.75x',
                                          loading: loading,
                                          onPressed: () => _playTeachAudio(
                                            v.spanish,
                                            slow: true,
                                            audioClip: v.audio,
                                            wordId: v.id,
                                          ),
                                        ),
                                        IconButton.outlined(
                                          key: ValueKey('replay_teach_${v.id}'),
                                          tooltip: 'Replay pronunciation',
                                          onPressed: loading
                                              ? null
                                              : () => _playTeachAudio(
                                                    v.spanish,
                                                    audioClip: v.audio,
                                                    wordId: v.id,
                                                  ),
                                          icon: const Icon(Icons.replay_rounded),
                                        ),
                                      ],
                                    ),
                                    if (widget.appState
                                            .isActiveLanguageTtsSupported ||
                                        (v.audio?.audioAvailable ?? false)) ...[
                                      const SizedBox(height: 10),
                                      ValueListenableBuilder<double>(
                                        valueListenable: widget.appState.audio
                                            .playbackSpeedNotifier,
                                        builder: (_, spd, __) =>
                                            PlaybackSpeedBar(
                                          currentSpeed: spd,
                                          onChanged:
                                              widget.appState.setPlaybackSpeed,
                                        ),
                                      ),
                                    ] else ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        'Pronunciation audio is not available for this lesson yet.',
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              fontSize: 12,
                                              fontStyle: FontStyle.italic,
                                            ),
                                      ),
                                    ],
                                    if (widget.appState
                                                .lastPlayedCommunityRecording !=
                                            null &&
                                        widget.appState
                                                .lastPlayedCommunityRecording!
                                                .wordId ==
                                            v.id) ...[
                                      const SizedBox(height: 12),
                                      CommunityVoiceAttributionChip(
                                        appState: widget.appState,
                                        recording: widget.appState
                                            .lastPlayedCommunityRecording!,
                                        vocabText: v.spanish,
                                        translationText: v.english,
                                        onSkipAndAdvance: _advanceTeachCard,
                                      ),
                                    ] else ...[
                                      const SizedBox(height: 10),
                                      InlineVoiceRatingStrip(
                                        appState: widget.appState,
                                        vocabId: v.id,
                                        wordText: v.spanish,
                                        translationText: v.english,
                                      ),
                                    ],
                                    if (widget.appState
                                        .isActiveCourseCommunityCreated) ...[
                                      const SizedBox(height: 10),
                                      const CommunityCourseDisclaimerBanner(
                                        compact: true,
                                      ),
                                    ],
                                  ],
                                );
                              },
                            ),
                            if (v.exampleEs.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              InkWell(
                                onTap: () => _playTeachAudio(
                                  v.exampleEs,
                                  audioClip: v.sentenceAudio,
                                ),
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
              child: ResponsiveCenterContainer(
                maxWidth: ResponsiveLayout.isDesktopWidth(
                  MediaQuery.sizeOf(context).width,
                )
                    ? 360
                    : double.infinity,
                child: TactileButton(
                  color: isLastCard ? AppColors.emerald : AppColors.sky,
                  onPressed: _advanceTeachCard,
                  child: Text(
                    isLastCard ? 'START QUIZ! →' : 'GOT IT → NEXT',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // PHASE 2: GAMIFIED SPEAKING-FIRST QUIZ WITH CAST, NEW-WORD HINTS & SHINE BAR
  // ===========================================================================
  Widget _buildQuizPhase(BuildContext context) {
    final progress = (_currentIndex + (_checked && _lastCorrect ? 1 : 0)) /
        _queue.length.clamp(1, 999);
    final mood = _checked
        ? (_lastCorrect ? MascotMood.happy : MascotMood.encouraging)
        : (_hintThinkingActive ? MascotMood.thinking : MascotMood.neutral);
    final character = _currentCharacter;

    return Scaffold(
      key: const ValueKey('phase_quiz'),
      body: SafeArea(
        child: Column(
          children: [
            // Animated Progress Bar with subtle shine & streak pulse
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
                    child: _ShiningProgressBar(
                      progress: progress,
                      color: _isMistakeReview
                          ? AppColors.streakOrange
                          : (_comboStreak >= 3
                              ? AppColors.gold
                              : AppColors.emerald),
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

            // Combo streak pulse banner ("3 in a row!", "5 in a row!")
            if (_comboStreak >= 3)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: AnimatedScale(
                  scale: 1.0,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutBack,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.streakOrange.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.streakOrange.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      '🔥 $_comboStreak in a row!',
                      style: const TextStyle(
                        color: AppColors.streakOrangeDark,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),

            _buildResumeChip(),
            _buildLessonVoicePromptBanner(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: ResponsiveCenterContainer(
                maxWidth: ResponsiveLayout.maxLessonWidth,
                child: CommunityVoiceBanner(
                  appState: widget.appState,
                  margin: const EdgeInsets.only(bottom: 6),
                ),
              ),
            ),

            // Subtle desktop keyboard shortcuts legend on wide viewports
            if (ResponsiveLayout.isDesktopWidth(MediaQuery.sizeOf(context).width))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'Shortcuts: Space / R = Play audio • 1–4 = Pick option • Enter = Check / Continue • Esc = Exit',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),

            // Exercise Body with smooth slide & fade transition
            Expanded(
              child: ResponsiveCenterContainer(
                maxWidth: ResponsiveLayout.maxLessonWidth,
                child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0.12, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: SingleChildScrollView(
                  key: ValueKey('exercise_${_currentIndex}_${_exercise.id}'),
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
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
                              color:
                                  AppColors.streakOrange.withValues(alpha: 0.16),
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
                      // Cycling Cast Character + Duolingo-style Speech Bubble
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          MascotAvatar(
                            character: character,
                            clothingPack: widget.appState.activeClothingPack,
                            mood: _exercise.type == ExerciseType.speaking &&
                                    !_checked
                                ? MascotMood.listening
                                : mood,
                            size: 64,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context).cardTheme.color,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: character.accentColor
                                      .withValues(alpha: 0.45),
                                  width: 1.8,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    character.name.toUpperCase(),
                                    style: TextStyle(
                                      color: character.accentColor,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 10,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _exerciseHeader(_exercise.type),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16.5,
                                        ),
                                  ),
                                ],
                              ),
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
              ),
            ),

            // Bottom Action Bar OR Snappy Sliding Green/Red Feedback Drawer
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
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

  AudioClipMetadata? _audioClipForText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    for (final v in widget.unit.vocabulary) {
      if (v.spanish.trim() == trimmed && v.audio?.audioAvailable == true) {
        return v.audio;
      }
      if (v.exampleEs.trim() == trimmed &&
          v.sentenceAudio?.audioAvailable == true) {
        return v.sentenceAudio;
      }
    }
    if (_exercise.vocabId.isNotEmpty) {
      for (final v in widget.unit.vocabulary) {
        if (v.id == _exercise.vocabId) {
          if (trimmed.contains(' ') && v.sentenceAudio?.audioAvailable == true) {
            return v.sentenceAudio;
          }
          if (v.audio?.audioAvailable == true) return v.audio;
        }
      }
    }
    return null;
  }

  String _exerciseHeader(ExerciseType type) {
    final langName = widget.appState.activeCourse.name;
    switch (type) {
      case ExerciseType.wordBank:
        return _exercise.promptLang == 'es'
            ? 'Listen & translate to English'
            : 'Build this sentence in $langName';
      case ExerciseType.multipleChoice:
        return 'Select the correct meaning';
      case ExerciseType.listening:
        return 'What do you hear?';
      case ExerciseType.speaking:
        return 'Speak this $langName phrase aloud';
      case ExerciseType.matchPairs:
        return 'Tap the matching pairs';
      case ExerciseType.fillBlank:
        return 'Complete the sentence';
      case ExerciseType.conjugation:
        return 'Complete the verb conjugation';
    }
  }

  Widget _buildAudioPromptRow(
    String spanishText, {
    String? caption,
  }) {
    final clip = _audioClipForText(spanishText);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (caption != null) ...[
          Row(
            children: [
              const Icon(
                Icons.record_voice_over_rounded,
                size: 14,
                color: AppColors.sky,
              ),
              const SizedBox(width: 5),
              Text(
                caption,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.skyDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            PulsingAudioButton(
              label: 'Normal 1.0x',
              onPressed: () => _playTeachAudio(
                spanishText,
                audioClip: clip,
                wordId: _exercise.vocabId,
              ),
            ),
            PulsingAudioButton(
              slow: true,
              label: 'Slow 0.65x',
              onPressed: () => _playTeachAudio(
                spanishText,
                slow: true,
                audioClip: clip,
                wordId: _exercise.vocabId,
              ),
            ),
            IconButton.outlined(
              tooltip: 'Replay',
              onPressed: () => _playTeachAudio(
                spanishText,
                audioClip: clip,
                wordId: _exercise.vocabId,
              ),
              icon: const Icon(Icons.replay_rounded, size: 20),
            ),
          ],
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
      case ExerciseType.speaking:
        return _buildSpeaking(context);
      case ExerciseType.fillBlank:
        return _buildFillBlank(context);
      case ExerciseType.matchPairs:
        return _buildMatchPairs(context);
      case ExerciseType.conjugation:
        return _buildConjugation(context);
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (ex.iconEmoji.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 12, top: 2),
                        child: Text(
                          ex.iconEmoji,
                          style: const TextStyle(fontSize: 32),
                        ),
                      ),
                    Expanded(
                      child: HintableSpanishText(
                        text: ex.prompt,
                        appState: widget.appState,
                        lessonVocabKeys: _lessonVocabKeys,
                        onHintOpened: _triggerHintThinking,
                      ),
                    ),
                  ],
                ),
                if (ex.audioText.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _buildAudioPromptRow(
                    ex.audioText,
                    caption: 'Shadow out loud:',
                  ),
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
            padding: const EdgeInsets.only(bottom: 11),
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

  Widget _buildAnimatedTrayTile({
    required int bankIdx,
    required String word,
  }) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('tray_${_currentIndex}_$bankIdx'),
      tween: Tween<double>(begin: 0.82, end: 1.0),
      duration: const Duration(milliseconds: 190),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) {
        return Transform.scale(
          scale: scale,
          child: Opacity(
            opacity: scale.clamp(0.0, 1.0),
            child: child,
          ),
        );
      },
      child: TactileTile(
        selected: true,
        onTap: _checked
            ? null
            : () => setState(() => _selectedBankIndices.remove(bankIdx)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Text(
          word,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15.5,
          ),
        ),
      ),
    );
  }

  Widget _buildWordBankPoolTile({
    required int index,
    required String word,
    required bool isSpanishTile,
  }) {
    final used = _selectedBankIndices.contains(index);
    final isNew = isSpanishTile &&
        widget.appState.wordHints.isHighlightableVocabToken(
          word,
          lessonVocabKeys: _lessonVocabKeys,
        ) &&
        !widget.appState.isWordSeen(word);

    return GestureDetector(
      onLongPress: isSpanishTile ? () => _peekWordBankTile(word, isNew) : null,
      child: TactileTile(
        disabled: used,
        onTap: (_checked || used)
            ? null
            : () {
                if (isSpanishTile) {
                  widget.appState.speakTargetText(
                    word,
                    lessonScopeKey: widget.lesson.id,
                  );
                }
                setState(() => _selectedBankIndices.add(index));
              },
        padding: EdgeInsets.fromLTRB(14, 10, isSpanishTile ? 8 : 14, 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isNew)
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(right: 6),
                decoration: const BoxDecoration(
                  color: AppColors.purple,
                  shape: BoxShape.circle,
                ),
              ),
            Text(
              word,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15.5,
                color: isNew ? AppColors.purpleDark : null,
              ),
            ),
            if (isSpanishTile) ...[
              const SizedBox(width: 4),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _peekWordBankTile(word, isNew),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: isNew
                        ? AppColors.purple
                        : Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.color
                            ?.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWordBank(BuildContext context) {
    final ex = _exercise;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSpanishTarget = ex.promptLang == 'en';
    final audioPhrase = _spanishPhraseFor(ex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (ex.promptLang == 'es')
                  HintableSpanishText(
                    text: ex.prompt,
                    appState: widget.appState,
                    lessonVocabKeys: _lessonVocabKeys,
                    onHintOpened: _triggerHintThinking,
                  )
                else
                  Text(
                    ex.prompt,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                      height: 1.3,
                    ),
                  ),
                if (audioPhrase.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _buildAudioPromptRow(
                    audioPhrase,
                    caption: isSpanishTarget
                        ? 'Listen & shadow Spanish aloud:'
                        : 'Listen & repeat aloud:',
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Inline tooltip when user peeks a Spanish Word Bank tile (zero penalty!)
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: _wordBankHint == null
              ? const SizedBox.shrink()
              : Padding(
                  key: ValueKey('wb_hint_${_wordBankHint!.spanish}'),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: WordHintTooltipCard(
                    hint: _wordBankHint!,
                    isNewWord: _wordBankHintIsNew,
                    onSpeak: () => widget.appState.speakTargetText(
                      _wordBankHint!.spanish,
                      lessonScopeKey: widget.lesson.id,
                    ),
                    onClose: () => setState(() => _wordBankHint = null),
                  ),
                ),
        ),

        // Answer Tray
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 88),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _selectedBankIndices.isEmpty
                  ? Theme.of(context).colorScheme.outline
                  : AppColors.sky.withValues(alpha: 0.55),
              width: 2,
            ),
          ),
          child: _selectedBankIndices.isEmpty
              ? Center(
                  child: Text(
                    isSpanishTarget
                        ? 'Tap Spanish tiles below (tap ⓘ or hold any tile for a hint)'
                        : 'Tap English tiles below to build your answer...',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              : Wrap(
                  spacing: 9,
                  runSpacing: 10,
                  children: _selectedBankIndices.map((bankIdx) {
                    return _buildAnimatedTrayTile(
                      bankIdx: bankIdx,
                      word: ex.wordBank[bankIdx],
                    );
                  }).toList(),
                ),
        ),
        const SizedBox(height: 20),

        // Tactile Word Bank Pool
        Wrap(
          spacing: 10,
          runSpacing: 12,
          children: List.generate(ex.wordBank.length, (i) {
            return _buildWordBankPoolTile(
              index: i,
              word: ex.wordBank[i],
              isSpanishTile: isSpanishTarget,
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
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            PulsingAudioButton(
              large: true,
              label: 'NORMAL 1.0x',
              onPressed: () => widget.appState.speakTargetText(
                ex.audioText,
                wordId: ex.vocabId,
                audioClip: _audioClipForText(ex.audioText),
                lessonScopeKey: widget.lesson.id,
              ),
            ),
            PulsingAudioButton(
              large: true,
              slow: true,
              label: 'SLOW 0.65x',
              onPressed: () => widget.appState.speakTargetText(
                ex.audioText,
                slow: true,
                wordId: ex.vocabId,
                audioClip: _audioClipForText(ex.audioText),
                lessonScopeKey: widget.lesson.id,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: _checked ? null : _skipAudioExercise,
          icon: const Icon(Icons.volume_off_rounded, size: 18),
          label: const Text("Can't listen now"),
        ),
        const SizedBox(height: 8),

        if (_wordBankHint != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: WordHintTooltipCard(
              hint: _wordBankHint!,
              isNewWord: _wordBankHintIsNew,
              onSpeak: () => widget.appState.speakTargetText(
                _wordBankHint!.spanish,
                lessonScopeKey: widget.lesson.id,
              ),
              onClose: () => setState(() => _wordBankHint = null),
            ),
          ),

        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 86),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _selectedBankIndices.isEmpty
                  ? Theme.of(context).colorScheme.outline
                  : AppColors.sky.withValues(alpha: 0.55),
              width: 2,
            ),
          ),
          child: _selectedBankIndices.isEmpty
              ? Center(
                  child: Text(
                    'Tap the Spanish words you hear & say them aloud...',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              : Wrap(
                  spacing: 9,
                  runSpacing: 10,
                  children: _selectedBankIndices.map((idx) {
                    return _buildAnimatedTrayTile(
                      bankIdx: idx,
                      word: ex.wordBank[idx],
                    );
                  }).toList(),
                ),
        ),
        const SizedBox(height: 20),

        Wrap(
          spacing: 10,
          runSpacing: 11,
          children: List.generate(ex.wordBank.length, (i) {
            return _buildWordBankPoolTile(
              index: i,
              word: ex.wordBank[i],
              isSpanishTile: true,
            );
          }),
        ),
      ],
    );
  }

  Widget _buildSpeaking(BuildContext context) {
    final ex = _exercise;
    final targetPhrase = _spanishPhraseFor(ex);

    return SpeakingExercisePanel(
      key: ValueKey('speaking_panel_${ex.id}_$_currentIndex'),
      appState: widget.appState,
      targetSentence: targetPhrase,
      translation: ex.translation,
      lessonVocabKeys: _lessonVocabKeys,
      locked: _checked,
      onHintOpened: _triggerHintThinking,
      onPassed: (result, transcript) {
        if (_checked) return;
        setState(() {
          _speechScore = result.matchRatio;
          _speakingConfirmed = true;
        });
        _checkAnswer();
      },
      onSelfCheckPassed: () {
        if (_checked) return;
        setState(() => _speakingConfirmed = true);
        _checkAnswer();
      },
      onSkip: _skipAudioExercise,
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
                      widget.appState.speakTargetText(
                        opt,
                        lessonScopeKey: widget.lesson.id,
                      );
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
                  onPressed: () => widget.appState.speakTargetText(
                    ex.verb,
                    lessonScopeKey: widget.lesson.id,
                  ),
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
                      widget.appState.speakTargetText(
                        choice,
                        lessonScopeKey: widget.lesson.id,
                      );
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

  Widget _buildCheckBar(BuildContext context) {
    if (_exercise.type == ExerciseType.speaking) {
      return const SizedBox.shrink(key: ValueKey('check_bar_speaking_hidden'));
    }
    return Container(
      key: const ValueKey('check_bar'),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
      child: ResponsiveCenterContainer(
        maxWidth: ResponsiveLayout.isDesktopWidth(
          MediaQuery.sizeOf(context).width,
        )
            ? 360
            : double.infinity,
        child: TactileButton(
          color: AppColors.emerald,
          onPressed: _canCheck ? _checkAnswer : null,
          child: const Text('CHECK'),
        ),
      ),
    );
  }

  Widget _buildFeedbackDrawer(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = _lastCorrect
        ? (isDark ? const Color(0xFF1A3316) : AppColors.emeraldSoft)
        : (isDark ? const Color(0xFF3E191B) : AppColors.coralSoft);
    final accent = _lastCorrect ? AppColors.emerald : AppColors.coral;
    final audioPhrase = _spanishPhraseFor(_exercise);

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
              if (audioPhrase.isNotEmpty) ...[
                IconButton(
                  tooltip: 'Replay 1.0x',
                  onPressed: () => widget.appState.speakTargetText(
                    audioPhrase,
                    wordId: _exercise.vocabId,
                    audioClip: _audioClipForText(audioPhrase),
                    lessonScopeKey: widget.lesson.id,
                  ),
                  icon: Icon(Icons.volume_up_rounded, color: accent),
                ),
                IconButton(
                  tooltip: 'Replay slow 0.65x',
                  onPressed: () => widget.appState.speakTargetText(
                    audioPhrase,
                    slow: true,
                    wordId: _exercise.vocabId,
                    audioClip: _audioClipForText(audioPhrase),
                    lessonScopeKey: widget.lesson.id,
                  ),
                  icon: const Text('🐢', style: TextStyle(fontSize: 18)),
                ),
              ],
            ],
          ),
          if (!_lastCorrect && _correctDisplay.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Correct answer: $_correctDisplay',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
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
          ResponsiveCenterContainer(
            maxWidth: ResponsiveLayout.isDesktopWidth(
              MediaQuery.sizeOf(context).width,
            )
                ? 360
                : double.infinity,
            child: TactileButton(
              color: accent,
              onPressed: _continueNext,
              child: const Text('CONTINUE'),
            ),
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
    final chosenAvatar = CharacterType.fromId(widget.appState.profile.avatarId);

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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      MascotAvatar(
                        character: chosenAvatar,
                        clothingPack: widget.appState.activeClothingPack,
                        mood: MascotMood.celebrating,
                        size: 132,
                      ),
                      if (chosenAvatar != CharacterType.dog) ...[
                        const SizedBox(width: 12),
                        const MascotAvatar(
                          character: CharacterType.dog,
                          mood: MascotMood.excited,
                          size: 98,
                        ),
                      ],
                    ],
                  ),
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
                    '${_teachCards.length} words mastered & saved • $_firstPassTotal exercises done',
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

/// Animated top lesson progress bar with Duolingo-style top specular shine.
class _ShiningProgressBar extends StatelessWidget {
  final double progress;
  final Color color;

  const _ShiningProgressBar({
    required this.progress,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final trackColor =
        Theme.of(context).colorScheme.outline.withValues(alpha: 0.42);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: progress.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      builder: (context, val, _) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 15,
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: trackColor)),
                FractionallySizedBox(
                  widthFactor: val,
                  heightFactor: 1.0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        height: 4,
                        margin: const EdgeInsets.fromLTRB(6, 2.5, 6, 0),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
