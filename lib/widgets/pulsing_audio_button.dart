import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'tactile_button.dart';

/// Tactile TTS audio button with a brief pulsing speaker animation on tap.
/// Supports both normal (1.0x) and slow turtle (0.65x) Spanish audio.
class PulsingAudioButton extends StatefulWidget {
  final VoidCallback onPressed;
  final bool slow;
  final String label;
  final bool large;

  const PulsingAudioButton({
    super.key,
    required this.onPressed,
    this.slow = false,
    required this.label,
    this.large = false,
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
        onPressed: _handleTap,
        child: widget.large
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  widget.slow
                      ? const Text('🐢', style: TextStyle(fontSize: 32))
                      : const Icon(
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
                  widget.slow
                      ? const Text('🐢', style: TextStyle(fontSize: 16))
                      : const Icon(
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
