import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/speaking_session_controller.dart';
import '../services/whisper_model_manager.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/speech_grader.dart';
import '../utils/word_hint_lookup.dart';
import 'hintable_spanish_text.dart';
import 'mascot_avatar.dart';
import 'pulsing_audio_button.dart';
import 'tactile_button.dart';

/// Duolingo-grade hands-free multilingual offline speaking panel guided by
/// **Gopi the Parrot**:
/// - Dynamically configures `sherpa_onnx` Whisper from the active language's
///   Speech Capability Registry (never hardcoded to Spanish).
/// - Live Unicode word-by-word highlighting (emerald green on recognized words,
///   neutral pending, soft amber missed on final check).
/// - Hands-free Auto-VAD (~1.2s silence auto-stop, zero manual Stop button).
/// - Honest feedback: displays recognized word match count (never fabricates
///   pronunciation accuracy scores when phoneme assessment is unavailable).
/// - Graceful fallback when ASR is unsupported or Whisper isn't downloaded yet.
class SpeakingExercisePanel extends StatefulWidget {
  final AppState appState;
  final String targetSentence;
  final String? translation;
  final Set<String>? lessonVocabKeys;
  final bool locked;
  final VoidCallback? onHintOpened;
  final void Function(SpeechGradeResult result, String transcript) onPassed;
  final VoidCallback onSkip;
  final VoidCallback? onSelfCheckPassed;
  final SpeakingSessionController? controllerOverride;

  const SpeakingExercisePanel({
    super.key,
    required this.appState,
    required this.targetSentence,
    this.translation,
    this.lessonVocabKeys,
    this.locked = false,
    this.onHintOpened,
    required this.onPassed,
    required this.onSkip,
    this.onSelfCheckPassed,
    this.controllerOverride,
  });

  @override
  State<SpeakingExercisePanel> createState() => _SpeakingExercisePanelState();
}

class _SpeakingExercisePanelState extends State<SpeakingExercisePanel>
    with SingleTickerProviderStateMixin {
  late final SpeakingSessionController _controller;
  late final bool _ownsController;
  late final AnimationController _pulseAnim;

  WordHintInfo? _activeHint;
  bool _activeHintIsNew = false;

  bool _downloading = false;
  double _downloadProgress = 0.0;
  String _downloadStatus = '';
  String? _downloadError;

  Timer? _autoArmTimer;

  String? get _activeAsrLangCode =>
      widget.appState.activeSpeechCapabilities.asrVerified
          ? widget.appState.activeSpeechCapabilities.asrLanguageCode
          : null;

  WhisperModelTier get _recommendedTier =>
      widget.appState.activeSpeechCapabilities.recommendedAsrModel ==
              WhisperModelTier.base.id
          ? WhisperModelTier.base
          : WhisperModelTier.tiny;

  @override
  void initState() {
    super.initState();
    _pulseAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    if (widget.controllerOverride != null) {
      _controller = widget.controllerOverride!;
      _ownsController = false;
    } else {
      _ownsController = true;
      _controller = SpeakingSessionController(
        modelManager: widget.appState.audio.whisperModels,
        transcriber: widget.appState.audio.whisperEngine,
        beforeMicStart: () => widget.appState.audio.stopSpeaking(),
        onAutoPassed: _handleAutoPassed,
      );
    }

    _controller.addListener(_onControllerChanged);

    _autoArmTimer = Timer(const Duration(milliseconds: 220), () {
      if (mounted && !widget.locked) {
        _controller.startForTarget(
          widget.targetSentence,
          languageCode: _activeAsrLangCode,
          preferredTier: _recommendedTier,
        );
      }
    });
  }

  @override
  void didUpdateWidget(covariant SpeakingExercisePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.targetSentence != widget.targetSentence) {
      _activeHint = null;
      _autoArmTimer?.cancel();
      if (!widget.locked) {
        _controller.startForTarget(
          widget.targetSentence,
          languageCode: _activeAsrLangCode,
          preferredTier: _recommendedTier,
        );
      }
    } else if (!oldWidget.locked && widget.locked) {
      _controller.stopSession();
    }
  }

  @override
  void dispose() {
    _autoArmTimer?.cancel();
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    _pulseAnim.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  void _handleAutoPassed(SpeechGradeResult result, String transcript) {
    if (!mounted || widget.locked) return;
    widget.appState.hapticMedium();
    widget.appState.audio.playCorrectChime();
    widget.onPassed(result, transcript);
  }

  Future<void> _downloadWhisperInline(WhisperModelTier tier) async {
    widget.appState.hapticLight();
    setState(() {
      _downloading = true;
      _downloadProgress = 0.0;
      _downloadStatus = 'Preparing ${tier.displayName}...';
      _downloadError = null;
    });

    try {
      await widget.appState.audio.downloadWhisperModel(
        tier: tier,
        warmLanguageCode: _activeAsrLangCode ?? 'es',
        onProgress: (p) {
          if (!mounted) return;
          setState(() {
            _downloadProgress = p.progress;
            _downloadStatus = p.statusText;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadStatus = '${tier.displayName} ready offline!';
      });
      await _controller.startForTarget(
        widget.targetSentence,
        languageCode: _activeAsrLangCode,
        preferredTier: tier,
      );
    } on WhisperDownloadCancelledException {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadError = 'Download cancelled.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _playTts({bool slow = false}) {
    if (!widget.appState.isActiveLanguageTtsSupported) return;
    widget.appState.hapticLight();
    _controller.stopSession().then((_) async {
      await widget.appState.speakTargetText(
        widget.targetSentence,
        slow: slow,
        source: 'speaking',
      );
      if (mounted && !widget.locked) {
        await _controller.startForTarget(
          widget.targetSentence,
          languageCode: _activeAsrLangCode,
          preferredTier: _recommendedTier,
        );
      }
    });
  }

  void _onTapTargetWord(String token) {
    widget.appState.hapticLight();
    widget.appState.dismissHintNudge();
    widget.onHintOpened?.call();
    final isNew = !widget.appState.isWordSeen(token) &&
        widget.appState.wordHints.isHighlightableVocabToken(
          token,
          lessonVocabKeys: widget.lessonVocabKeys,
        );
    final hint = widget.appState.wordHints.lookup(token);
    setState(() {
      if (_activeHint != null && _activeHint!.spanish == hint.spanish) {
        _activeHint = null;
      } else {
        _activeHint = hint;
        _activeHintIsNew = isNew;
      }
    });
  }

  MascotMood _gopiMoodFor(SpeakingSessionState state) {
    return switch (state) {
      SpeakingSessionState.passed => MascotMood.celebrating,
      SpeakingSessionState.speaking => MascotMood.listening,
      SpeakingSessionState.armed => MascotMood.listening,
      SpeakingSessionState.finalizing => MascotMood.thinking,
      SpeakingSessionState.loadingModel => MascotMood.thinking,
      SpeakingSessionState.needsRetry => MascotMood.encouraging,
      SpeakingSessionState.unsupportedLanguage => MascotMood.encouraging,
      SpeakingSessionState.error => MascotMood.encouraging,
      _ => MascotMood.neutral,
    };
  }

  @override
  Widget build(BuildContext context) {
    final grade = _controller.gradeResult;
    final state = _controller.state;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final courseName = widget.appState.activeCourse.name;
    final ttsSupported = widget.appState.isActiveLanguageTtsSupported;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Prompt card with live word-by-word green/amber highlighting
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.emerald.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.graphic_eq_rounded,
                            size: 13,
                            color: AppColors.emeraldDark,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${courseName.toUpperCase()} WHISPER • HANDS-FREE',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                              color: AppColors.emeraldDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (grade.totalWords > 0 && grade.matchedCount > 0)
                      Text(
                        '${grade.matchedCount}/${grade.totalWords} words',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: grade.passed
                              ? AppColors.emerald
                              : AppColors.sky,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // Live highlighted target words (tap any word for zero-penalty hint)
                Wrap(
                  spacing: 6,
                  runSpacing: 8,
                  children: grade.words.map((wm) {
                    final isNew = !widget.appState.isWordSeen(wm.displayWord) &&
                        widget.appState.wordHints.isHighlightableVocabToken(
                          wm.displayWord,
                          lessonVocabKeys: widget.lessonVocabKeys,
                        );
                    Color bg;
                    Color fg;
                    Color border;

                    switch (wm.status) {
                      case WordMatchStatus.matched:
                        bg = AppColors.emerald.withValues(
                          alpha: isDark ? 0.28 : 0.18,
                        );
                        fg = isDark
                            ? const Color(0xFF6EE7B7)
                            : AppColors.emeraldDark;
                        border = AppColors.emerald;
                        break;
                      case WordMatchStatus.missed:
                        bg = AppColors.gold.withValues(
                          alpha: isDark ? 0.26 : 0.24,
                        );
                        fg = isDark
                            ? const Color(0xFFFDE68A)
                            : AppColors.goldDark;
                        border = AppColors.goldDark.withValues(alpha: 0.65);
                        break;
                      case WordMatchStatus.pending:
                        bg = isNew
                            ? AppColors.purple.withValues(
                                alpha: isDark ? 0.22 : 0.11,
                              )
                            : Colors.transparent;
                        fg = isNew
                            ? (isDark
                                ? const Color(0xFFD8B4FE)
                                : const Color(0xFF7C3AED))
                            : Theme.of(context).colorScheme.onSurface;
                        border = isNew
                            ? AppColors.purple.withValues(alpha: 0.45)
                            : Colors.transparent;
                        break;
                    }

                    return GestureDetector(
                      onTap: () => _onTapTargetWord(wm.displayWord),
                      child: AnimatedContainer(
                        key: ValueKey('speak_word_${wm.index}_${wm.status.name}'),
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: border, width: 1.5),
                        ),
                        child: Text(
                          wm.displayWord,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 21,
                            color: fg,
                            height: 1.25,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),

                if (widget.translation != null &&
                    widget.translation!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    widget.translation!,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontSize: 14.5),
                  ),
                ],

                if (_activeHint != null) ...[
                  const SizedBox(height: 10),
                  WordHintTooltipCard(
                    hint: _activeHint!,
                    isNewWord: _activeHintIsNew,
                    onSpeak: () => widget.appState.speakTargetText(
                      _activeHint!.spanish,
                      source: 'hint',
                    ),
                    onClose: () => setState(() => _activeHint = null),
                  ),
                ],

                if (ttsSupported) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      PulsingAudioButton(
                        label: 'Normal 1.0x',
                        onPressed: () => _playTts(slow: false),
                      ),
                      PulsingAudioButton(
                        slow: true,
                        label: 'Slow 0.65x',
                        onPressed: () => _playTts(slow: true),
                      ),
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  Text(
                    'Verified TTS audio is not yet available for $courseName — use the phonetic guide above.',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontSize: 11.5),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Main Hands-Free State Area with Gopi the Parrot companion!
        _buildSpeakingStateArea(context, state, grade),

        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: widget.locked
              ? null
              : () {
                  _controller.stopSession();
                  widget.onSkip();
                },
          icon: const Icon(Icons.mic_off_rounded, size: 18),
          label: const Text("Can't speak now"),
        ),
      ],
    );
  }

  Widget _buildSpeakingStateArea(
    BuildContext context,
    SpeakingSessionState state,
    SpeechGradeResult grade,
  ) {
    final courseName = widget.appState.activeCourse.name;
    final recTier = _recommendedTier;

    // 0. Unsupported ASR language -> Gopi honestly explains without faking!
    if (state == SpeakingSessionState.unsupportedLanguage) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.gold.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppColors.goldDark.withValues(alpha: 0.4),
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                const MascotAvatar(
                  character: CharacterType.parrot,
                  mood: MascotMood.encouraging,
                  size: 62,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Gopi • Speech Model Needed',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14.5,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Verified offline speech recognition is not yet available for $courseName. Practice saying the phrase aloud using the phonetic guide.',
                        style: const TextStyle(fontSize: 12.5, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (widget.onSelfCheckPassed != null) ...[
              const SizedBox(height: 12),
              TactileButton(
                color: AppColors.emerald,
                onPressed: widget.locked ? null : widget.onSelfCheckPassed,
                child: const Text('I PRACTICED ALOUD — CONTINUE'),
              ),
            ],
          ],
        ),
      );
    }

    // 1. Whisper model not yet downloaded -> One-tap Download prompt + Cancel
    if (state == SpeakingSessionState.modelNotDownloaded) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.sky.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppColors.sky.withValues(alpha: 0.45),
            width: 1.8,
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                const MascotAvatar(
                  character: CharacterType.parrot,
                  mood: MascotMood.neutral,
                  size: 58,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Download Offline $courseName Voice',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Gopi uses ${recTier.displayName} (${recTier.sizeLabel}) with hands-free auto-stop & live word highlighting.',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(fontSize: 12, height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_downloading) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _downloadProgress > 0 ? _downloadProgress : null,
                  minHeight: 10,
                  valueColor: const AlwaysStoppedAnimation(AppColors.emerald),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _downloadStatus,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextButton(
                onPressed: widget.appState.audio.cancelWhisperDownload,
                child: const Text(
                  'Cancel Download',
                  style: TextStyle(color: AppColors.coral),
                ),
              ),
            ] else ...[
              TactileButton(
                color: AppColors.sky,
                onPressed: widget.locked
                    ? null
                    : () => _downloadWhisperInline(WhisperModelTier.tiny),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.download_rounded, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      'DOWNLOAD WHISPER TINY (${WhisperModelTier.tiny.sizeLabel})',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              if (recTier == WhisperModelTier.base) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: widget.locked
                      ? null
                      : () => _downloadWhisperInline(WhisperModelTier.base),
                  icon: const Icon(Icons.high_quality_rounded, size: 18),
                  label: Text(
                    'Download Whisper Base (${WhisperModelTier.base.sizeLabel}, better for $courseName)',
                  ),
                ),
              ],
              if (widget.onSelfCheckPassed != null) ...[
                const SizedBox(height: 6),
                TextButton(
                  onPressed: widget.locked ? null : widget.onSelfCheckPassed,
                  child: const Text(
                    'Offline right now? Shadow aloud & tap here',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                ),
              ],
            ],
            if (_downloadError != null) ...[
              const SizedBox(height: 8),
              Text(
                _downloadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.coral,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      );
    }

    // 2. Needs microphone permission (one clean tap)
    if (state == SpeakingSessionState.needsPermission) {
      return Column(
        children: [
          TactileButton(
            color: AppColors.sky,
            onPressed: widget.locked
                ? null
                : () => _controller.retry(
                      languageCode: _activeAsrLangCode,
                      preferredTier: _recommendedTier,
                    ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.mic_rounded, color: Colors.white, size: 24),
                SizedBox(width: 10),
                Text('TAP ONCE TO ENABLE HANDS-FREE MIC'),
              ],
            ),
          ),
          if (_controller.errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _controller.errorMessage!,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontSize: 12),
            ),
          ],
        ],
      );
    }

    // 3. Loading Whisper model in background isolate
    if (state == SpeakingSessionState.loadingModel) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const MascotAvatar(
              character: CharacterType.parrot,
              mood: MascotMood.thinking,
              size: 56,
            ),
            const SizedBox(width: 12),
            Text(
              'Gopi is warming up offline $courseName Whisper...',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ],
        ),
      );
    }

    // 4. Hands-free Pulsing Mic Orb alongside Gopi the Parrot!
    final isListening = state == SpeakingSessionState.armed ||
        state == SpeakingSessionState.speaking;
    final orbColor = switch (state) {
      SpeakingSessionState.speaking => AppColors.emerald,
      SpeakingSessionState.passed => AppColors.emerald,
      SpeakingSessionState.finalizing => AppColors.purple,
      SpeakingSessionState.needsRetry => AppColors.streakOrange,
      SpeakingSessionState.error => AppColors.coral,
      _ => AppColors.sky,
    };

    // Honest recognition feedback (never claims fake phoneme pronunciation scores!)
    final statusTitle = switch (state) {
      SpeakingSessionState.armed => 'Gopi is listening… speak in $courseName',
      SpeakingSessionState.speaking => 'Hearing you… pause briefly when done',
      SpeakingSessionState.finalizing => 'Checking recognized words…',
      SpeakingSessionState.passed =>
        'Recognized ${grade.matchedCount}/${grade.totalWords} target words!',
      SpeakingSessionState.needsRetry =>
        'Recognized ${grade.matchedCount}/${grade.totalWords} words — tap mic to try again',
      SpeakingSessionState.error =>
        _controller.errorMessage ?? 'Microphone hiccup — tap to retry',
      _ => 'Ready',
    };

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            MascotAvatar(
              key: const ValueKey('gopi_speaking_companion'),
              character: CharacterType.parrot,
              mood: _gopiMoodFor(state),
              size: 68,
            ),
            const SizedBox(width: 18),
            GestureDetector(
              key: const ValueKey('hands_free_mic_orb'),
              onTap: widget.locked
                  ? null
                  : () {
                      if (state == SpeakingSessionState.needsRetry ||
                          state == SpeakingSessionState.error) {
                        _controller.retry(
                          languageCode: _activeAsrLangCode,
                          preferredTier: _recommendedTier,
                        );
                      }
                    },
              child: AnimatedBuilder(
                animation: _pulseAnim,
                builder: (context, child) {
                  final levelBoost = isListening
                      ? (_controller.micLevel * 0.22 + _pulseAnim.value * 0.08)
                      : 0.0;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      if (isListening)
                        Container(
                          width: 90 + (levelBoost * 64),
                          height: 90 + (levelBoost * 64),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: orbColor.withValues(alpha: 0.16),
                          ),
                        ),
                      if (isListening)
                        Container(
                          width: 78 + (levelBoost * 32),
                          height: 78 + (levelBoost * 32),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: orbColor.withValues(alpha: 0.26),
                          ),
                        ),
                      child!,
                    ],
                  );
                },
                child: Container(
                  width: 70,
                  height: 70,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: orbColor,
                    boxShadow: [
                      BoxShadow(
                        color: orbColor.withValues(alpha: 0.35),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Icon(
                    switch (state) {
                      SpeakingSessionState.passed => Icons.check_rounded,
                      SpeakingSessionState.needsRetry => Icons.refresh_rounded,
                      SpeakingSessionState.finalizing =>
                        Icons.hourglass_top_rounded,
                      _ => Icons.mic_rounded,
                    },
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          statusTitle,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 14.5,
            color: orbColor,
          ),
        ),
        if (isListening) ...[
          const SizedBox(height: 3),
          Text(
            'Auto-stops after ~1.2s of silence — transcript word matching (not phoneme scoring)',
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontSize: 11),
          ),
        ],
        if (_controller.liveTranscript.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Heard: "${_controller.liveTranscript}"',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
