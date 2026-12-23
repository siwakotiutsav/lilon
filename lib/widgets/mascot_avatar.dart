import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

enum MascotMood {
  /// Gentle breathing/bobbing bounce on the Home/Learn path.
  idle,

  /// Cheerful jump and sparkle on correct answers and streaks.
  happy,

  /// Supportive, slightly tilted warm look on wrong answers (never harsh).
  encouraging,

  /// Excited bounce with confetti stars on lesson completion.
  celebrating,
}

/// "Tuki" — a cute, expressive flat-vector Spanish toucan mascot with warm
/// emerald, sunny yellow, and coral-red colors and 4 reactive emotional states.
class MascotAvatar extends StatefulWidget {
  final MascotMood mood;
  final double size;

  const MascotAvatar({
    super.key,
    this.mood = MascotMood.idle,
    this.size = 84,
  });

  @override
  State<MascotAvatar> createState() => _MascotAvatarState();
}

class _MascotAvatarState extends State<MascotAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _durationForMood(widget.mood),
    )..repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant MascotAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood) {
      _controller.duration = _durationForMood(widget.mood);
      _controller.repeat(reverse: true);
    }
  }

  Duration _durationForMood(MascotMood mood) {
    switch (mood) {
      case MascotMood.idle:
        return const Duration(milliseconds: 1900);
      case MascotMood.happy:
        return const Duration(milliseconds: 780);
      case MascotMood.encouraging:
        return const Duration(milliseconds: 1600);
      case MascotMood.celebrating:
        return const Duration(milliseconds: 680);
    }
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
        final wave = math.sin(t * math.pi);

        double dy = 0;
        double scaleX = 1.0;
        double scaleY = 1.0;
        double tilt = 0;

        switch (widget.mood) {
          case MascotMood.idle:
            dy = -wave * 2.5;
            scaleY = 1.0 + wave * 0.025;
            scaleX = 1.0 - wave * 0.015;
            break;
          case MascotMood.happy:
            dy = -wave * 7.5;
            scaleY = 1.0 + wave * 0.04;
            break;
          case MascotMood.encouraging:
            dy = -wave * 1.5;
            tilt = -0.11 - wave * 0.04; // Warm, supportive head tilt
            break;
          case MascotMood.celebrating:
            dy = -wave * 10.5;
            tilt = math.sin(t * math.pi * 2) * 0.07;
            scaleY = 1.0 + wave * 0.05;
            break;
        }

        return Transform.translate(
          offset: Offset(0, dy),
          child: Transform.rotate(
            angle: tilt,
            child: Transform.scale(
              scaleX: scaleX,
              scaleY: scaleY,
              child: SizedBox(
                width: widget.size,
                height: widget.size,
                child: CustomPaint(
                  painter: ToucanMascotPainter(
                    mood: widget.mood,
                    phase: t,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Reusable vector painter for Tuki the Spanish Toucan.
/// Also used for rendering matching high-resolution launcher icons.
class ToucanMascotPainter extends CustomPainter {
  final MascotMood mood;
  final double phase;
  final bool showSpeechBadge;

  const ToucanMascotPainter({
    this.mood = MascotMood.idle,
    this.phase = 0.0,
    this.showSpeechBadge = false,
  });

  static const Color emeraldMain = Color(0xFF10B981);
  static const Color emeraldDeep = Color(0xFF047857);
  static const Color emeraldLight = Color(0xFF34D399);
  static const Color sunYellow = Color(0xFFFBBF24);
  static const Color warmAmber = Color(0xFFF59E0B);
  static const Color coralRed = Color(0xFFEF4444);
  static const Color coralSoft = Color(0xFFFCA5A5);
  static const Color inkDark = Color(0xFF1E293B);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..isAntiAlias = true;
    final wave = math.sin(phase * math.pi);

    // Subtle soft ground shadow when bouncing
    if (!showSpeechBadge) {
      final shadowScale = (1.0 - wave * 0.14).clamp(0.75, 1.0);
      paint.color = inkDark.withValues(alpha: 0.10);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.48, h * 0.94),
          width: w * 0.46 * shadowScale,
          height: h * 0.08 * shadowScale,
        ),
        paint,
      );
    }

    // Tail feathers (peeking bottom-left in warm Spanish colors)
    paint.color = emeraldDeep;
    final tail = Path()
      ..moveTo(w * 0.25, h * 0.68)
      ..quadraticBezierTo(w * 0.06, h * 0.78, w * 0.14, h * 0.87)
      ..quadraticBezierTo(w * 0.24, h * 0.85, w * 0.34, h * 0.77)
      ..close();
    canvas.drawPath(tail, paint);

    // Cute little feet
    paint.color = warmAmber;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.33, h * 0.82, w * 0.12, h * 0.09),
        Radius.circular(w * 0.045),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.52, h * 0.82, w * 0.12, h * 0.09),
        Radius.circular(w * 0.045),
      ),
      paint,
    );

    // Cheerful crest feathers on top of head
    paint.color = emeraldDeep;
    final crest1 = Path()
      ..moveTo(w * 0.34, h * 0.22)
      ..quadraticBezierTo(w * 0.26, h * 0.07, w * 0.41, h * 0.14)
      ..close();
    canvas.drawPath(crest1, paint);

    paint.color = sunYellow;
    final crest2 = Path()
      ..moveTo(w * 0.41, h * 0.19)
      ..quadraticBezierTo(w * 0.44, h * 0.05, w * 0.53, h * 0.15)
      ..close();
    canvas.drawPath(crest2, paint);

    // Main plump rounded body
    paint.color = emeraldMain;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.18, h * 0.17, w * 0.58, h * 0.69),
        Radius.circular(w * 0.29),
      ),
      paint,
    );

    // Soft highlight crescent on head
    paint.color = emeraldLight.withValues(alpha: 0.45);
    canvas.drawOval(
      Rect.fromLTWH(w * 0.26, h * 0.21, w * 0.24, h * 0.10),
      paint,
    );

    // Sunny yellow throat/bib (classic toucan signature!)
    paint.color = sunYellow;
    final bib = Path()
      ..moveTo(w * 0.32, h * 0.43)
      ..quadraticBezierTo(w * 0.56, h * 0.40, w * 0.72, h * 0.50)
      ..quadraticBezierTo(w * 0.75, h * 0.76, w * 0.50, h * 0.79)
      ..quadraticBezierTo(w * 0.27, h * 0.76, w * 0.32, h * 0.43)
      ..close();
    canvas.drawPath(bib, paint);

    // Coral-red Spanish bandana trim along lower bib
    paint.color = coralRed;
    final stripe = Path()
      ..moveTo(w * 0.31, h * 0.69)
      ..quadraticBezierTo(w * 0.51, h * 0.75, w * 0.70, h * 0.68)
      ..quadraticBezierTo(w * 0.68, h * 0.75, w * 0.50, h * 0.78)
      ..quadraticBezierTo(w * 0.34, h * 0.76, w * 0.31, h * 0.69)
      ..close();
    canvas.drawPath(stripe, paint);

    // Expressive flapping left wing
    final wingAngle = switch (mood) {
      MascotMood.celebrating => -0.78 - wave * 0.35,
      MascotMood.happy => -0.52 - wave * 0.22,
      MascotMood.encouraging => -0.18,
      MascotMood.idle => -0.12 - wave * 0.06,
    };
    canvas.save();
    canvas.translate(w * 0.22, h * 0.55);
    canvas.rotate(wingAngle);
    paint.color = emeraldDeep;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(0, h * 0.08), width: w * 0.18, height: h * 0.30),
      paint,
    );
    canvas.restore();

    // Right wing (visible especially when celebrating/happy)
    if (mood == MascotMood.celebrating || mood == MascotMood.happy) {
      canvas.save();
      canvas.translate(w * 0.74, h * 0.55);
      canvas.rotate(mood == MascotMood.celebrating ? 0.72 + wave * 0.3 : 0.48);
      paint.color = emeraldDeep;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(0, h * 0.06), width: w * 0.15, height: h * 0.26),
        paint,
      );
      canvas.restore();
    }

    // Iconic oversized cute toucan beak (warm yellow -> amber -> coral red tip!)
    final beakRect = Rect.fromLTWH(w * 0.55, h * 0.32, w * 0.39, h * 0.25);
    final beakPath = Path()
      ..moveTo(w * 0.57, h * 0.33)
      ..quadraticBezierTo(w * 0.87, h * 0.30, w * 0.93, h * 0.49)
      ..quadraticBezierTo(w * 0.88, h * 0.56, w * 0.57, h * 0.54)
      ..close();

    paint.shader = const LinearGradient(
      colors: [sunYellow, warmAmber, coralRed],
      stops: [0.0, 0.55, 1.0],
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
    ).createShader(beakRect);
    canvas.drawPath(beakPath, paint);
    paint.shader = null;

    // Subtle smile line on beak
    final smilePaint = Paint()
      ..color = const Color(0xFFB45309).withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.022
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final smileY = mood == MascotMood.encouraging ? h * 0.49 : h * 0.47;
    final smileCurve = Path()
      ..moveTo(w * 0.59, smileY)
      ..quadraticBezierTo(
        w * 0.74,
        mood == MascotMood.happy || mood == MascotMood.celebrating
            ? h * 0.53
            : h * 0.49,
        w * 0.88,
        h * 0.48,
      );
    canvas.drawPath(smileCurve, smilePaint);

    // Glossy white beak highlight
    paint.color = Colors.white.withValues(alpha: 0.42);
    canvas.drawOval(
      Rect.fromLTWH(w * 0.65, h * 0.355, w * 0.15, h * 0.045),
      paint,
    );

    // Cute white eye ring + big expressive eye
    final eyeCenter = Offset(w * 0.48, h * 0.38);
    paint.color = Colors.white;
    canvas.drawCircle(eyeCenter, w * 0.135, paint);

    // Rosy cheek blush
    paint.color = coralSoft.withValues(alpha: 0.65);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.39, h * 0.49),
        width: w * 0.11,
        height: h * 0.065,
      ),
      paint,
    );

    final bool isBlinking =
        mood == MascotMood.idle && phase > 0.92;

    if (mood == MascotMood.happy || mood == MascotMood.celebrating) {
      // Joyful curved happy eye (^)
      final arcPaint = Paint()
        ..color = inkDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.045
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;
      canvas.drawArc(
        Rect.fromCircle(center: eyeCenter.translate(0, h * 0.02), radius: w * 0.075),
        math.pi * 1.12,
        math.pi * 0.76,
        false,
        arcPaint,
      );
    } else if (isBlinking) {
      final blinkPaint = Paint()
        ..color = inkDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.04
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        eyeCenter.translate(-w * 0.065, 0),
        eyeCenter.translate(w * 0.065, 0),
        blinkPaint,
      );
    } else {
      // Large glossy dark pupil
      final pupilOffset = mood == MascotMood.encouraging
          ? Offset(w * 0.015, -h * 0.01)
          : Offset(w * 0.018, 0);
      paint.color = inkDark;
      canvas.drawCircle(eyeCenter + pupilOffset, w * 0.078, paint);

      // Dual anime-style glossy sparkles
      paint.color = Colors.white;
      canvas.drawCircle(
        eyeCenter + pupilOffset + Offset(-w * 0.025, -h * 0.028),
        w * 0.028,
        paint,
      );
      canvas.drawCircle(
        eyeCenter + pupilOffset + Offset(w * 0.028, h * 0.025),
        w * 0.014,
        paint,
      );

      // Warm empathetic eyebrow when encouraging
      if (mood == MascotMood.encouraging) {
        final brow = Paint()
          ..color = emeraldDeep
          ..strokeWidth = w * 0.036
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true;
        canvas.drawLine(
          Offset(w * 0.36, h * 0.25),
          Offset(w * 0.50, h * 0.22),
          brow,
        );
      }
    }

    // Mood-specific floating accents!
    if (mood == MascotMood.happy || mood == MascotMood.celebrating) {
      _drawSparkle(
        canvas,
        Offset(w * 0.14, h * (0.20 - wave * 0.05)),
        w * 0.065,
        sunYellow,
      );
      _drawSparkle(
        canvas,
        Offset(w * 0.84, h * (0.18 - wave * 0.04)),
        w * 0.055,
        coralRed,
      );
    }

    if (mood == MascotMood.celebrating) {
      // Festive tiny golden crown perched on Tuki's head!
      paint.color = sunYellow;
      final crown = Path()
        ..moveTo(w * 0.34, h * 0.18)
        ..lineTo(w * 0.37, h * 0.05)
        ..lineTo(w * 0.44, h * 0.12)
        ..lineTo(w * 0.49, h * 0.02)
        ..lineTo(w * 0.54, h * 0.12)
        ..lineTo(w * 0.61, h * 0.06)
        ..lineTo(w * 0.63, h * 0.18)
        ..close();
      canvas.drawPath(crown, paint);

      _drawSparkle(
        canvas,
        Offset(w * 0.78, h * 0.74),
        w * 0.05,
        emeraldLight,
      );
    }

    if (mood == MascotMood.encouraging) {
      // Warm little supportive golden heart bubble
      final heartCenter = Offset(w * 0.82, h * 0.22 - wave * 2);
      paint.color = coralRed.withValues(alpha: 0.9);
      final r = w * 0.045;
      final heart = Path()
        ..moveTo(heartCenter.dx, heartCenter.dy + r * 1.1)
        ..cubicTo(
          heartCenter.dx - r * 1.8,
          heartCenter.dy - r * 0.2,
          heartCenter.dx - r * 0.9,
          heartCenter.dy - r * 1.5,
          heartCenter.dx,
          heartCenter.dy - r * 0.4,
        )
        ..cubicTo(
          heartCenter.dx + r * 0.9,
          heartCenter.dy - r * 1.5,
          heartCenter.dx + r * 1.8,
          heartCenter.dy - r * 0.2,
          heartCenter.dx,
          heartCenter.dy + r * 1.1,
        )
        ..close();
      canvas.drawPath(heart, paint);
    }
  }

  void _drawSparkle(Canvas canvas, Offset center, double radius, Color color) {
    final p = Paint()
      ..color = color
      ..isAntiAlias = true;
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + radius, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + radius)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - radius, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - radius)
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant ToucanMascotPainter oldDelegate) =>
      oldDelegate.mood != mood || oldDelegate.phase != phase;
}
