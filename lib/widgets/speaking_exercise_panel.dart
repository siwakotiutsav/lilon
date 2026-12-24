import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/speaking_session_controller.dart';
import '../services/whisper_model_manager.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/speech_grader.dart';
import '../utils/word_hint_lookup.dart';
import 'hintable_spanish_text.dart';
import 'pulsing_audio_button.dart';
import 'tactile_button.dart';

/// Duolingo-grade hands-free offline Spanish speaking widget:
/// - Live word-by-word highlighting (matched words turn emerald green in real
///   time, missed words turn soft amber on final check, and words remain
///   tappable for zero-penalty meaning/phonetic hints).
/// - Hands-free Auto-VAD mic orb (automatically arms & stops after ~1.2s of
///   silence — no manual Stop button required).
/// - One-tap on-demand Whisper download with progress bar when not yet
///   installed, plus `"Can't speak now"` skip button.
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

    // Slight delay so the prompt card renders smoothly before arming hands-free VAD
    _autoArmTimer = Timer(const Duration(milliseconds: 220), () {
      if (mounted && !widget.locked) {
        _controller.startForTarget(widget.targetSentence);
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
        _controller.startForTarget(widget.targetSentence);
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

  Future<void> _downloadWhisperInline() async {
    widget.appState.hapticLight();
    setState(() {
      _downloading = true;
      _downloadProgress = 0.0;
      _downloadStatus = 'Preparing multilingual Whisper (es)...';
      _downloadError = null;
    });

    try {
      await widget.appState.audio.downloadWhisperModel(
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
        _downloadStatus = 'Offline Spanish Voice ready!';
      });
      await _controller.startForTarget(widget.targetSentence);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _playTts({bool slow = false}) {
    widget.appState.hapticLight();
    // Pause mic briefly so TTS audio doesn't feed back into Whisper
    _controller.stopSession().then((_) async {
      await widget.appState.audio.speak(widget.targetSentence, slow: slow);
      if (mounted && !widget.locked) {
        await _controller.startForTarget(widget.targetSentence);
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

  @override
  Widget build(BuildContext context) {
    final grade = _controller.gradeResult;
    final state = _controller.state;
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.graphic_eq_rounded,
                            size: 13,
                            color: AppColors.emeraldDark,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'SPANISH WHISPER • HANDS-FREE',
                            style: TextStyle(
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

                // Live highlighted Spanish words (tap any word for zero-penalty hint)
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
                    onSpeak: () =>
                        widget.appState.audio.speak(_activeHint!.spanish),
                    onClose: () => setState(() => _activeHint = null),
                  ),
                ],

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
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Main Hands-Free State Area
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
    // 1. Whisper model not yet downloaded -> One-tap Download prompt + fallback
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
            const Row(
              children: [
                Icon(Icons.download_for_offline_rounded,
                    color: AppColors.sky, size: 26),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Download Offline Spanish Voice',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'One-time ${WhisperModelManager.totalSizeLabel} quantized multilingual Whisper pack (Spanish-locked, 100% offline with hands-free auto-stop & live green word highlighting).',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontSize: 12.5, height: 1.35),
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
            ] else ...[
              TactileButton(
                color: AppColors.sky,
                onPressed: widget.locked ? null : _downloadWhisperInline,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.download_rounded, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      'DOWNLOAD OFFLINE SPANISH VOICE (${WhisperModelManager.totalSizeLabel})',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (widget.onSelfCheckPassed != null) ...[
                const SizedBox(height: 8),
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
            onPressed: widget.locked ? null : _controller.retry,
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
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 3.5,
                valueColor: AlwaysStoppedAnimation(AppColors.emerald),
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Warming up offline Spanish Whisper...',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
            ),
          ],
        ),
      );
    }

    // 4. Hands-free Pulsing Mic Orb (Armed / Speaking / Finalizing / Passed / Retry)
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

    final statusTitle = switch (state) {
      SpeakingSessionState.armed => 'Listening… speak in Spanish',
      SpeakingSessionState.speaking => 'Hearing you… pause briefly when done',
      SpeakingSessionState.finalizing => 'Checking pronunciation…',
      SpeakingSessionState.passed =>
        '¡Excelente! ${grade.percentScore}% matched',
      SpeakingSessionState.needsRetry =>
        'Almost! ${grade.percentScore}% matched — tap mic to try again',
      SpeakingSessionState.error =>
        _controller.errorMessage ?? 'Microphone hiccup — tap to retry',
      _ => 'Ready',
    };

    return Column(
      children: [
        GestureDetector(
          key: const ValueKey('hands_free_mic_orb'),
          onTap: widget.locked
              ? null
              : () {
                  if (state == SpeakingSessionState.needsRetry ||
                      state == SpeakingSessionState.error) {
                    _controller.retry();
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
                      width: 96 + (levelBoost * 72),
                      height: 96 + (levelBoost * 72),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: orbColor.withValues(alpha: 0.16),
                      ),
                    ),
                  if (isListening)
                    Container(
                      width: 82 + (levelBoost * 36),
                      height: 82 + (levelBoost * 36),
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
              width: 74,
              height: 74,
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
                  SpeakingSessionState.finalizing => Icons.hourglass_top_rounded,
                  _ => Icons.mic_rounded,
                },
                color: Colors.white,
                size: 34,
              ),
            ),
          ),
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
            'Auto-stops after ~1.2s of silence — no stop button needed',
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontSize: 11.5),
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
