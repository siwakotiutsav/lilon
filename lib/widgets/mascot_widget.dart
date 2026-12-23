import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

enum MascotMood {
  happy,
  excited,
  thinking,
  oops,
  celebrating,
  speaking,
}

/// "Sol" — our original friendly vector owl mascot that reacts to streaks,
/// correct answers, mistakes, and celebrations with smooth 60/120fps motion.
class MascotWidget extends StatefulWidget {
  final MascotMood mood;
  final double size;

  const MascotWidget({
    super.key,
    this.mood = MascotMood.happy,
    this.size = 76,
  });

  @override
  State<MascotWidget> createState() => _MascotWidgetState();
}

class _MascotWidgetState extends State<MascotWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final bounce = widget.mood == MascotMood.celebrating ||
                widget.mood == MascotMood.excited
            ? -math.sin(t * math.pi) * 6.0
            : -math.sin(t * math.pi) * 2.0;

        return Transform.translate(
          offset: Offset(0, bounce),
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: CustomPaint(
              painter: _OwlMascotPainter(mood: widget.mood, phase: t),
            ),
          ),
        );
      },
    );
  }
}

class _OwlMascotPainter extends CustomPainter {
  final MascotMood mood;
  final double phase;

  _OwlMascotPainter({required this.mood, required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bodyColor = mood == MascotMood.oops
        ? const Color(0xFF4BA63A)
        : AppColors.emerald;
    final darkFeather = AppColors.emeraldDark;
    final bellyColor = const Color(0xFFA5EE68);
    final beakColor = AppColors.gold;
    final scarfColor = mood == MascotMood.oops
        ? AppColors.coral
        : AppColors.streakOrange;

    final paint = Paint()..isAntiAlias = true;

    // Ears / tufts
    final leftEar = Path()
      ..moveTo(w * 0.24, h * 0.28)
      ..lineTo(w * 0.16, h * 0.08)
      ..lineTo(w * 0.36, h * 0.18)
      ..close();
    final rightEar = Path()
      ..moveTo(w * 0.76, h * 0.28)
      ..lineTo(w * 0.84, h * 0.08)
      ..lineTo(w * 0.64, h * 0.18)
      ..close();
    paint.color = darkFeather;
    canvas.drawPath(leftEar, paint);
    canvas.drawPath(rightEar, paint);

    // Wings (flap up when celebrating!)
    final wingLift = (mood == MascotMood.celebrating || mood == MascotMood.excited)
        ? -h * 0.10 * math.sin(phase * math.pi)
        : 0.0;

    paint.color = darkFeather;
    canvas.save();
    canvas.translate(w * 0.14, h * 0.56 + wingLift);
    canvas.rotate(mood == MascotMood.celebrating ? -0.45 : -0.15);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * 0.20, height: h * 0.34),
      paint,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(w * 0.86, h * 0.56 + wingLift);
    canvas.rotate(mood == MascotMood.celebrating ? 0.45 : 0.15);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * 0.20, height: h * 0.34),
      paint,
    );
    canvas.restore();

    // Feet
    paint.color = AppColors.goldDark;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.31, h * 0.85, w * 0.14, h * 0.10),
        Radius.circular(w * 0.05),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.55, h * 0.85, w * 0.14, h * 0.10),
        Radius.circular(w * 0.05),
      ),
      paint,
    );

    // Main plump body
    paint.color = bodyColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.16, h * 0.15, w * 0.68, h * 0.74),
        Radius.circular(w * 0.34),
      ),
      paint,
    );

    // Belly patch
    paint.color = bellyColor;
    canvas.drawOval(
      Rect.fromLTWH(w * 0.28, h * 0.54, w * 0.44, h * 0.30),
      paint,
    );

    // Friendly Spanish bandana scarf
    paint.color = scarfColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.24, h * 0.56, w * 0.52, h * 0.08),
        Radius.circular(w * 0.04),
      ),
      paint,
    );
    final knot = Path()
      ..moveTo(w * 0.44, h * 0.62)
      ..lineTo(w * 0.56, h * 0.62)
      ..lineTo(w * 0.50, h * 0.73)
      ..close();
    canvas.drawPath(knot, paint);

    // Eye sockets (bright white)
    paint.color = Colors.white;
    final leftEyeCenter = Offset(w * 0.37, h * 0.38);
    final rightEyeCenter = Offset(w * 0.63, h * 0.38);
    canvas.drawCircle(leftEyeCenter, w * 0.13, paint);
    canvas.drawCircle(rightEyeCenter, w * 0.13, paint);

    // Pupils / expressions
    if (mood == MascotMood.celebrating || mood == MascotMood.excited) {
      // Joyful curved happy eyes (^ ^)
      final arcPaint = Paint()
        ..color = const Color(0xFF1F2D36)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.045
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;
      canvas.drawArc(
        Rect.fromCircle(center: leftEyeCenter.translate(0, 2), radius: w * 0.07),
        math.pi * 1.1,
        math.pi * 0.8,
        false,
        arcPaint,
      );
      canvas.drawArc(
        Rect.fromCircle(center: rightEyeCenter.translate(0, 2), radius: w * 0.07),
        math.pi * 1.1,
        math.pi * 0.8,
        false,
        arcPaint,
      );
    } else {
      final pupilShift = mood == MascotMood.thinking
          ? Offset(w * 0.025, -h * 0.02)
          : Offset.zero;
      paint.color = const Color(0xFF1F2D36);
      canvas.drawCircle(leftEyeCenter + pupilShift, w * 0.065, paint);
      canvas.drawCircle(rightEyeCenter + pupilShift, w * 0.065, paint);

      // Sparkle in eyes
      paint.color = Colors.white;
      canvas.drawCircle(
        leftEyeCenter + pupilShift + Offset(-w * 0.022, -h * 0.022),
        w * 0.022,
        paint,
      );
      canvas.drawCircle(
        rightEyeCenter + pupilShift + Offset(-w * 0.022, -h * 0.022),
        w * 0.022,
        paint,
      );

      // Worried eyebrows if oops
      if (mood == MascotMood.oops) {
        final brow = Paint()
          ..color = darkFeather
          ..strokeWidth = w * 0.04
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(w * 0.25, h * 0.26),
          Offset(w * 0.43, h * 0.22),
          brow,
        );
        canvas.drawLine(
          Offset(w * 0.75, h * 0.26),
          Offset(w * 0.57, h * 0.22),
          brow,
        );
      }
    }

    // Beak
    paint.color = beakColor;
    final beak = Path()
      ..moveTo(w * 0.44, h * 0.45)
      ..lineTo(w * 0.56, h * 0.45)
      ..lineTo(w * 0.50, h * (mood == MascotMood.speaking ? 0.57 : 0.54))
      ..close();
    canvas.drawPath(beak, paint);

    // Golden crown when celebrating
    if (mood == MascotMood.celebrating) {
      paint.color = AppColors.gold;
      final crown = Path()
        ..moveTo(w * 0.35, h * 0.16)
        ..lineTo(w * 0.38, h * 0.03)
        ..lineTo(w * 0.46, h * 0.10)
        ..lineTo(w * 0.50, h * 0.01)
        ..lineTo(w * 0.54, h * 0.10)
        ..lineTo(w * 0.62, h * 0.03)
        ..lineTo(w * 0.65, h * 0.16)
        ..close();
      canvas.drawPath(crown, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _OwlMascotPainter oldDelegate) =>
      oldDelegate.mood != mood || oldDelegate.phase != phase;
}
