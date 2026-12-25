import 'package:material_ui/material_ui.dart';

import '../services/audio_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'mascot_avatar.dart';
import 'tactile_button.dart';

/// Tactile TTS/audio button with pulsing speaker animation and loading spinner.
/// Works seamlessly across verified native recordings, sherpa-onnx offline TTS,
/// and validated Android TTS.
class PulsingAudioButton extends StatefulWidget {
  final VoidCallback onPressed;
  final bool slow;
  final String label;
  final bool large;
  final bool loading;

  const PulsingAudioButton({
    super.key,
    required this.onPressed,
    this.slow = false,
    required this.label,
    this.large = false,
    this.loading = false,
  });

  @override
  State<PulsingAudioButton> createState() => _PulsingAudioButtonState();
}

class _PulsingAudioButtonState extends State<PulsingAudioButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _scaleAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.12), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 1.12, end: 0.97), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.97, end: 1.0), weight: 35),
    ]).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (widget.loading) return;
    _pulseController.forward(from: 0);
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.slow ? AppColors.teal : AppColors.sky;

    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final pulsing = _pulseController.isAnimating;
        return Transform.scale(
          scale: _scaleAnim.value,
          child: Container(
            decoration: pulsing
                ? BoxDecoration(
                    borderRadius:
                        BorderRadius.circular(widget.large ? 26 : 18),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(
                          alpha: 0.45 * (1.0 - _pulseController.value),
                        ),
                        blurRadius: 16 * _pulseController.value + 4,
                        spreadRadius: 4 * _pulseController.value,
                      ),
                    ],
                  )
                : null,
            child: child,
          ),
        );
      },
      child: TactileButton(
        expand: false,
        color: color,
        borderRadius: widget.large ? 24 : 16,
        padding: widget.large
            ? const EdgeInsets.symmetric(horizontal: 24, vertical: 18)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        onPressed: widget.loading ? null : _handleTap,
        child: widget.large
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.loading)
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.8,
                        color: Colors.white,
                      ),
                    )
                  else if (widget.slow)
                    const Text('🐢', style: TextStyle(fontSize: 32))
                  else
                    const Icon(
                      Icons.volume_up_rounded,
                      color: Colors.white,
                      size: 36,
                    ),
                  const SizedBox(height: 4),
                  Text(widget.label, style: const TextStyle(fontSize: 11)),
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.loading)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  else if (widget.slow)
                    const Text('🐢', style: TextStyle(fontSize: 16))
                  else
                    const Icon(
                      Icons.volume_up_rounded,
                      color: Colors.white,
                      size: 21,
                    ),
                  const SizedBox(width: 6),
                  Text(widget.label),
                ],
              ),
      ),
    );
  }
}

/// Reusable 0.75x / 1.0x / 1.25x playback speed selector bar.
class PlaybackSpeedBar extends StatelessWidget {
  final double currentSpeed;
  final ValueChanged<double> onChanged;

  const PlaybackSpeedBar({
    super.key,
    required this.currentSpeed,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      alignment: WrapAlignment.center,
      children: AudioService.supportedSpeeds.map((spd) {
        final selected = (currentSpeed - spd).abs() < 0.05;
        final label = spd == 1.0 ? '1.0x' : '${spd}x';
        return ChoiceChip(
          key: ValueKey('speed_${label.replaceAll('.', '_')}'),
          label: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 11.5,
              color: selected ? Colors.white : null,
            ),
          ),
          selected: selected,
          selectedColor: AppColors.sky,
          visualDensity: VisualDensity.compact,
          onSelected: (_) => onChanged(spd),
        );
      }).toList(),
    );
  }
}

/// Gopi the Parrot guided Listen -> Record -> Replay -> Compare widget.
/// Allows learners to practice pronunciation side-by-side with reference audio
/// WITHOUT fabricating fake accuracy percentages when phoneme scoring is unavailable.
class GopiPronunciationCompareCard extends StatefulWidget {
  final AppState appState;
  final String targetText;
  final String? translation;

  const GopiPronunciationCompareCard({
    super.key,
    required this.appState,
    required this.targetText,
    this.translation,
  });

  @override
  State<GopiPronunciationCompareCard> createState() =>
      _GopiPronunciationCompareCardState();
}

class _GopiPronunciationCompareCardState
    extends State<GopiPronunciationCompareCard> {
  bool _recording = false;
  bool _hasRecording = false;
  String? _statusMessage;

  Future<void> _playReference({double? speed}) async {
    widget.appState.hapticLight();
    final res = await widget.appState.speakTargetText(
      widget.targetText,
      speed: speed ?? widget.appState.playbackSpeed,
    );
    if (!mounted) return;
    setState(() {
      _statusMessage = res.played ? res.message : res.message;
    });
  }

  Future<void> _toggleRecord() async {
    widget.appState.hapticMedium();
    if (_recording) {
      final path = await widget.appState.audio.stopComparisonRecording();
      if (!mounted) return;
      setState(() {
        _recording = false;
        _hasRecording = path != null && path.isNotEmpty;
        _statusMessage = _hasRecording
            ? 'Recording saved! Tap "Replay Mine" and compare with the reference.'
            : 'Could not capture audio. Please try again.';
      });
    } else {
      final started = await widget.appState.audio.startComparisonRecording();
      if (!mounted) return;
      if (!started) {
        setState(() {
          _statusMessage =
              'Microphone permission is required to record your pronunciation.';
        });
        return;
      }
      setState(() {
        _recording = true;
        _statusMessage = 'Gopi is listening... Tap Stop when done speaking.';
      });
    }
  }

  Future<void> _replayMine() async {
    widget.appState.hapticLight();
    final ok = await widget.appState.audio.replayComparisonRecording(
      speed: widget.appState.playbackSpeed,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _statusMessage = 'Record your voice first to replay and compare.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mood = _recording
        ? MascotMood.listening
        : (_hasRecording ? MascotMood.happy : MascotMood.speaking);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: AppColors.emerald.withValues(alpha: 0.35),
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MascotAvatar(
                  character: CharacterType.parrot,
                  mood: mood,
                  size: 48,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Gopi • Listen, Repeat & Compare',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                          color: AppColors.emeraldDark,
                        ),
                      ),
                      Text(
                        'Hear the pronunciation, record yourself, and compare honestly (no fake scores).',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ValueListenableBuilder<double>(
              valueListenable: widget.appState.audio.playbackSpeedNotifier,
              builder: (_, spd, __) => PlaybackSpeedBar(
                currentSpeed: spd,
                onChanged: widget.appState.setPlaybackSpeed,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('gopi_play_reference'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.sky),
                  onPressed: _playReference,
                  icon: const Icon(Icons.volume_up_rounded, size: 18),
                  label: const Text('Reference'),
                ),
                FilledButton.icon(
                  key: const ValueKey('gopi_record_toggle'),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        _recording ? AppColors.coral : AppColors.emerald,
                  ),
                  onPressed: _toggleRecord,
                  icon: Icon(
                    _recording ? Icons.stop_rounded : Icons.mic_rounded,
                    size: 18,
                  ),
                  label: Text(_recording ? 'Stop' : 'Record'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('gopi_replay_mine'),
                  onPressed: _hasRecording ? _replayMine : null,
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: const Text('Replay Mine'),
                ),
              ],
            ),
            if (_statusMessage != null && _statusMessage!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _statusMessage!,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
