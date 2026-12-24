import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Cast of 5 custom-drawn vector Spanish learning characters.
enum CharacterType {
  toucan(
    id: 'toucan',
    name: 'Tuki',
    tagline: 'Cheerful Toucan',
    accentColor: Color(0xFF10B981),
  ),
  owl(
    id: 'owl',
    name: 'Sol',
    tagline: 'Energetic Owl',
    accentColor: Color(0xFF2563EB),
  ),
  llama(
    id: 'llama',
    name: 'Lucho',
    tagline: 'Chill Llama',
    accentColor: Color(0xFFD97706),
  ),
  fox(
    id: 'fox',
    name: 'Zorro',
    tagline: 'Curious Fox',
    accentColor: Color(0xFFF97316),
  ),
  cat(
    id: 'cat',
    name: 'Luna',
    tagline: 'Dramatic Cat',
    accentColor: Color(0xFF8B5CF6),
  );

  final String id;
  final String name;
  final String tagline;
  final Color accentColor;

  const CharacterType({
    required this.id,
    required this.name,
    required this.tagline,
    required this.accentColor,
  });

  static CharacterType fromId(String id) {
    for (final c in values) {
      if (c.id == id) return c;
    }
    return CharacterType.toucan;
  }
}

/// 5 expressive reactive moods (+ idle alias for neutral) tied to lesson events.
enum MascotMood {
  neutral,
  idle,
  happy,
  thinking,
  encouraging,
  celebrating,
}

/// Animated, reusable vector character avatar supporting 5 distinct characters
/// (Tuki the Toucan, Sol the Owl, Lucho the Llama, Zorro the Fox, Luna the Cat)
/// and reactive expressions (`neutral`, `happy`, `thinking`, `encouraging`, `celebrating`).
class MascotAvatar extends StatefulWidget {
  final CharacterType character;
  final MascotMood mood;
  final double size;

  const MascotAvatar({
    super.key,
    this.character = CharacterType.toucan,
    this.mood = MascotMood.neutral,
    this.size = 84,
  });

  factory MascotAvatar.fromId({
    Key? key,
    required String avatarId,
    MascotMood mood = MascotMood.neutral,
    double size = 84,
  }) {
    return MascotAvatar(
      key: key,
      character: CharacterType.fromId(avatarId),
      mood: mood,
      size: size,
    );
  }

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
      case MascotMood.neutral:
      case MascotMood.idle:
        return const Duration(milliseconds: 1900);
      case MascotMood.thinking:
        return const Duration(milliseconds: 1500);
      case MascotMood.happy:
        return const Duration(milliseconds: 780);
      case MascotMood.encouraging:
        return const Duration(milliseconds: 1600);
      case MascotMood.celebrating:
        return const Duration(milliseconds: 660);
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
          case MascotMood.neutral:
          case MascotMood.idle:
            dy = -wave * 2.5;
            scaleY = 1.0 + wave * 0.025;
            scaleX = 1.0 - wave * 0.015;
            break;
          case MascotMood.thinking:
            dy = -wave * 2.0;
            tilt = 0.08 + wave * 0.04;
            break;
          case MascotMood.happy:
            dy = -wave * 7.5;
            scaleY = 1.0 + wave * 0.04;
            break;
          case MascotMood.encouraging:
            dy = -wave * 1.5;
            tilt = -0.11 - wave * 0.04;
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
                  painter: _CharacterCastPainter(
                    character: widget.character,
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

class _CharacterCastPainter extends CustomPainter {
  final CharacterType character;
  final MascotMood mood;
  final double phase;

  const _CharacterCastPainter({
    required this.character,
    required this.mood,
    required this.phase,
  });

  static const Color sunYellow = Color(0xFFFBBF24);
  static const Color warmAmber = Color(0xFFF59E0B);
  static const Color coralRed = Color(0xFFEF4444);
  static const Color coralSoft = Color(0xFFFCA5A5);
  static const Color inkDark = Color(0xFF1E293B);

  bool get _isNeutral => mood == MascotMood.neutral || mood == MascotMood.idle;
  bool get _isJoyful => mood == MascotMood.happy || mood == MascotMood.celebrating;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final wave = math.sin(phase * math.pi);

    // Subtle ground shadow
    final shadowScale = (1.0 - wave * 0.14).clamp(0.75, 1.0);
    final shadowPaint = Paint()
      ..isAntiAlias = true
      ..color = inkDark.withValues(alpha: 0.10);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.94),
        width: w * 0.48 * shadowScale,
        height: h * 0.08 * shadowScale,
      ),
      shadowPaint,
    );

    switch (character) {
      case CharacterType.toucan:
        _paintToucan(canvas, w, h, wave);
        break;
      case CharacterType.owl:
        _paintOwl(canvas, w, h, wave);
        break;
      case CharacterType.llama:
        _paintLlama(canvas, w, h, wave);
        break;
      case CharacterType.fox:
        _paintFox(canvas, w, h, wave);
        break;
      case CharacterType.cat:
        _paintCat(canvas, w, h, wave);
        break;
    }

    _paintMoodAccents(canvas, w, h, wave);
  }

  // =========================================================================
  // 1. TUKI — Cheerful Emerald Spanish Toucan
  // =========================================================================
  void _paintToucan(Canvas canvas, double w, double h, double wave) {
    const emeraldMain = Color(0xFF10B981);
    const emeraldDeep = Color(0xFF047857);
    const emeraldLight = Color(0xFF34D399);
    final paint = Paint()..isAntiAlias = true;

    // Tail
    paint.color = emeraldDeep;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.25, h * 0.68)
        ..quadraticBezierTo(w * 0.06, h * 0.78, w * 0.14, h * 0.87)
        ..quadraticBezierTo(w * 0.24, h * 0.85, w * 0.34, h * 0.77)
        ..close(),
      paint,
    );

    // Feet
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

    // Crest feathers
    paint.color = emeraldDeep;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.34, h * 0.22)
        ..quadraticBezierTo(w * 0.26, h * 0.07, w * 0.41, h * 0.14)
        ..close(),
      paint,
    );
    paint.color = sunYellow;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.41, h * 0.19)
        ..quadraticBezierTo(w * 0.44, h * 0.05, w * 0.53, h * 0.15)
        ..close(),
      paint,
    );

    // Plump body
    paint.color = emeraldMain;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.18, h * 0.17, w * 0.58, h * 0.69),
        Radius.circular(w * 0.29),
      ),
      paint,
    );

    // Head highlight
    paint.color = emeraldLight.withValues(alpha: 0.45);
    canvas.drawOval(
      Rect.fromLTWH(w * 0.26, h * 0.21, w * 0.24, h * 0.10),
      paint,
    );

    // Sunny yellow bib
    paint.color = sunYellow;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.32, h * 0.43)
        ..quadraticBezierTo(w * 0.56, h * 0.40, w * 0.72, h * 0.50)
        ..quadraticBezierTo(w * 0.75, h * 0.76, w * 0.50, h * 0.79)
        ..quadraticBezierTo(w * 0.27, h * 0.76, w * 0.32, h * 0.43)
        ..close(),
      paint,
    );

    // Coral bandana trim
    paint.color = coralRed;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.31, h * 0.69)
        ..quadraticBezierTo(w * 0.51, h * 0.75, w * 0.70, h * 0.68)
        ..quadraticBezierTo(w * 0.68, h * 0.75, w * 0.50, h * 0.78)
        ..quadraticBezierTo(w * 0.34, h * 0.76, w * 0.31, h * 0.69)
        ..close(),
      paint,
    );

    // Wing
    final wingAngle = mood == MascotMood.celebrating
        ? -0.78 - wave * 0.35
        : (mood == MascotMood.happy ? -0.52 - wave * 0.22 : -0.14 - wave * 0.05);
    canvas.save();
    canvas.translate(w * 0.22, h * 0.55);
    canvas.rotate(wingAngle);
    paint.color = emeraldDeep;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(0, h * 0.08), width: w * 0.18, height: h * 0.30),
      paint,
    );
    canvas.restore();

    // Gradient Toucan Beak
    final beakRect = Rect.fromLTWH(w * 0.55, h * 0.32, w * 0.39, h * 0.25);
    paint.shader = const LinearGradient(
      colors: [sunYellow, warmAmber, coralRed],
      stops: [0.0, 0.55, 1.0],
    ).createShader(beakRect);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.57, h * 0.33)
        ..quadraticBezierTo(w * 0.87, h * 0.30, w * 0.93, h * 0.49)
        ..quadraticBezierTo(w * 0.88, h * 0.56, w * 0.57, h * 0.54)
        ..close(),
      paint,
    );
    paint.shader = null;

    paint.color = Colors.white.withValues(alpha: 0.42);
    canvas.drawOval(Rect.fromLTWH(w * 0.65, h * 0.355, w * 0.15, h * 0.045), paint);

    // Cheek + expressive eye
    paint.color = coralSoft.withValues(alpha: 0.65);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.39, h * 0.49), width: w * 0.11, height: h * 0.065),
      paint,
    );
    _drawSingleEye(canvas, Offset(w * 0.48, h * 0.38), w * 0.135, emeraldDeep);
  }

  // =========================================================================
  // 2. SOL — Energetic Sapphire & Gold Owl
  // =========================================================================
  void _paintOwl(Canvas canvas, double w, double h, double wave) {
    const blueMain = Color(0xFF2563EB);
    const blueDeep = Color(0xFF1D4ED8);
    const skyBelly = Color(0xFFBAE6FD);
    final paint = Paint()..isAntiAlias = true;

    // Ear tufts
    paint.color = blueDeep;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.22, h * 0.30)
        ..lineTo(w * 0.15, h * 0.10)
        ..lineTo(w * 0.36, h * 0.20)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.78, h * 0.30)
        ..lineTo(w * 0.85, h * 0.10)
        ..lineTo(w * 0.64, h * 0.20)
        ..close(),
      paint,
    );

    // Flapping wings
    final lift = _isJoyful ? -h * 0.09 * wave : 0.0;
    paint.color = blueDeep;
    canvas.save();
    canvas.translate(w * 0.15, h * 0.56 + lift);
    canvas.rotate(_isJoyful ? -0.45 : -0.15);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * 0.20, height: h * 0.32),
      paint,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(w * 0.85, h * 0.56 + lift);
    canvas.rotate(_isJoyful ? 0.45 : 0.15);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * 0.20, height: h * 0.32),
      paint,
    );
    canvas.restore();

    // Feet
    paint.color = warmAmber;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.32, h * 0.83, w * 0.13, h * 0.09),
        Radius.circular(w * 0.045),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.55, h * 0.83, w * 0.13, h * 0.09),
        Radius.circular(w * 0.045),
      ),
      paint,
    );

    // Plump owl body
    paint.color = blueMain;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.17, h * 0.16, w * 0.66, h * 0.72),
        Radius.circular(w * 0.33),
      ),
      paint,
    );

    // Soft sky belly with feather chevrons
    paint.color = skyBelly;
    canvas.drawOval(Rect.fromLTWH(w * 0.28, h * 0.55, w * 0.44, h * 0.29), paint);

    // Cute dual eyes + golden scholarly glasses bridge
    _drawSingleEye(canvas, Offset(w * 0.37, h * 0.39), w * 0.135, blueDeep);
    _drawSingleEye(canvas, Offset(w * 0.63, h * 0.39), w * 0.135, blueDeep);

    final glassPaint = Paint()
      ..color = sunYellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.028
      ..isAntiAlias = true;
    canvas.drawCircle(Offset(w * 0.37, h * 0.39), w * 0.14, glassPaint);
    canvas.drawCircle(Offset(w * 0.63, h * 0.39), w * 0.14, glassPaint);
    canvas.drawLine(Offset(w * 0.50, h * 0.39), Offset(w * 0.50, h * 0.39), glassPaint);

    // Golden beak
    paint.color = sunYellow;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.44, h * 0.47)
        ..lineTo(w * 0.56, h * 0.47)
        ..lineTo(w * 0.50, h * 0.57)
        ..close(),
      paint,
    );
  }

  // =========================================================================
  // 3. LUCHO — Chill Andes Llama with Poncho
  // =========================================================================
  void _paintLlama(Canvas canvas, double w, double h, double wave) {
    const caramel = Color(0xFFF59E0B);
    const cream = Color(0xFFFEF3C7);
    const woolDark = Color(0xFFB45309);
    const ponchoTeal = Color(0xFF0D9488);
    final paint = Paint()..isAntiAlias = true;

    // Tall cute llama ears
    paint.color = caramel;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.27, h * 0.07, w * 0.14, h * 0.28),
        Radius.circular(w * 0.07),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.59, h * 0.07, w * 0.14, h * 0.28),
        Radius.circular(w * 0.07),
      ),
      paint,
    );
    paint.color = coralSoft;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.31, h * 0.12, w * 0.06, h * 0.16),
        Radius.circular(w * 0.03),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.63, h * 0.12, w * 0.06, h * 0.16),
        Radius.circular(w * 0.03),
      ),
      paint,
    );

    // Fluffy neck & head
    paint.color = cream;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.23, h * 0.22, w * 0.54, h * 0.64),
        Radius.circular(w * 0.26),
      ),
      paint,
    );

    // Woolly caramel forehead fluff
    paint.color = caramel;
    canvas.drawCircle(Offset(w * 0.42, h * 0.24), w * 0.10, paint);
    canvas.drawCircle(Offset(w * 0.52, h * 0.22), w * 0.11, paint);
    canvas.drawCircle(Offset(w * 0.60, h * 0.25), w * 0.08, paint);

    // Colorful Andes poncho
    paint.color = ponchoTeal;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.20, h * 0.67)
        ..quadraticBezierTo(w * 0.50, h * 0.61, w * 0.80, h * 0.67)
        ..lineTo(w * 0.83, h * 0.86)
        ..quadraticBezierTo(w * 0.50, h * 0.92, w * 0.17, h * 0.86)
        ..close(),
      paint,
    );
    paint.color = coralRed;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.74, w * 0.56, h * 0.06),
        Radius.circular(w * 0.03),
      ),
      paint,
    );

    // Rosy cheeks + cute snout
    paint.color = coralSoft.withValues(alpha: 0.6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.30, h * 0.51), width: w * 0.10, height: h * 0.06),
      paint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.70, h * 0.51), width: w * 0.10, height: h * 0.06),
      paint,
    );

    // Snout oval
    paint.color = const Color(0xFFFDE68A);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.50, h * 0.53), width: w * 0.24, height: h * 0.16),
      paint,
    );
    // Cute Y-smile & nose
    paint.color = woolDark;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.50, h * 0.50), width: w * 0.08, height: h * 0.05),
      paint,
    );
    _drawCuteSmile(canvas, Offset(w * 0.50, h * 0.55), w * 0.075, woolDark);

    // Expressive eyes
    _drawSingleEye(canvas, Offset(w * 0.38, h * 0.41), w * 0.095, woolDark);
    _drawSingleEye(canvas, Offset(w * 0.62, h * 0.41), w * 0.095, woolDark);
  }

  // =========================================================================
  // 4. ZORRO — Curious Terracotta Fox
  // =========================================================================
  void _paintFox(Canvas canvas, double w, double h, double wave) {
    const foxOrange = Color(0xFFF97316);
    const foxDeep = Color(0xFFC2410C);
    const cream = Color(0xFFFFF7ED);
    final paint = Paint()..isAntiAlias = true;

    // Fluffy waving tail
    canvas.save();
    canvas.translate(w * 0.78, h * 0.76);
    canvas.rotate(0.25 + wave * 0.14);
    paint.color = foxOrange;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(0, -h * 0.08), width: w * 0.22, height: h * 0.34),
      paint,
    );
    paint.color = cream;
    canvas.drawCircle(Offset(0, -h * 0.21), w * 0.07, paint);
    canvas.restore();

    // Big pointed fox ears
    paint.color = foxOrange;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.20, h * 0.38)
        ..lineTo(w * 0.16, h * 0.10)
        ..lineTo(w * 0.42, h * 0.24)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.80, h * 0.38)
        ..lineTo(w * 0.84, h * 0.10)
        ..lineTo(w * 0.58, h * 0.24)
        ..close(),
      paint,
    );
    // Inner dark ear tips
    paint.color = inkDark;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.22, h * 0.28)
        ..lineTo(w * 0.19, h * 0.14)
        ..lineTo(w * 0.33, h * 0.22)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.78, h * 0.28)
        ..lineTo(w * 0.81, h * 0.14)
        ..lineTo(w * 0.67, h * 0.22)
        ..close(),
      paint,
    );

    // Body
    paint.color = foxOrange;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.24, h * 0.56, w * 0.52, h * 0.32),
        Radius.circular(w * 0.20),
      ),
      paint,
    );
    paint.color = cream;
    canvas.drawOval(Rect.fromLTWH(w * 0.36, h * 0.62, w * 0.28, h * 0.24), paint);

    // Rounded fox head
    paint.color = foxOrange;
    canvas.drawOval(Rect.fromLTWH(w * 0.16, h * 0.20, w * 0.68, h * 0.48), paint);

    // Signature cream cheek mask
    paint.color = cream;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.17, h * 0.48)
        ..quadraticBezierTo(w * 0.34, h * 0.44, w * 0.50, h * 0.56)
        ..quadraticBezierTo(w * 0.66, h * 0.44, w * 0.83, h * 0.48)
        ..quadraticBezierTo(w * 0.76, h * 0.68, w * 0.50, h * 0.69)
        ..quadraticBezierTo(w * 0.24, h * 0.68, w * 0.17, h * 0.48)
        ..close(),
      paint,
    );

    // Nose & smile
    paint.color = inkDark;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.50, h * 0.56), width: w * 0.11, height: h * 0.075),
      paint,
    );
    _drawCuteSmile(canvas, Offset(w * 0.50, h * 0.61), w * 0.08, foxDeep);

    // Expressive eyes
    _drawSingleEye(canvas, Offset(w * 0.36, h * 0.41), w * 0.095, foxDeep);
    _drawSingleEye(canvas, Offset(w * 0.64, h * 0.41), w * 0.095, foxDeep);
  }

  // =========================================================================
  // 5. LUNA — Dramatic Violet Tuxedo Cat
  // =========================================================================
  void _paintCat(Canvas canvas, double w, double h, double wave) {
    const violetMain = Color(0xFF7C3AED);
    const violetDeep = Color(0xFF5B21B6);
    const lavender = Color(0xFFEDE9FE);
    final paint = Paint()..isAntiAlias = true;

    // Swishing curved tail
    final tailPaint = Paint()
      ..color = violetDeep
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.72, h * 0.80)
        ..quadraticBezierTo(w * 0.92, h * (0.76 - wave * 0.08), w * 0.85, h * 0.54),
      tailPaint,
    );

    // Pointed cat ears
    paint.color = violetMain;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.22, h * 0.36)
        ..lineTo(w * 0.20, h * 0.11)
        ..lineTo(w * 0.42, h * 0.24)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.78, h * 0.36)
        ..lineTo(w * 0.80, h * 0.11)
        ..lineTo(w * 0.58, h * 0.24)
        ..close(),
      paint,
    );
    paint.color = coralSoft;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.25, h * 0.31)
        ..lineTo(w * 0.24, h * 0.17)
        ..lineTo(w * 0.36, h * 0.25)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.75, h * 0.31)
        ..lineTo(w * 0.76, h * 0.17)
        ..lineTo(w * 0.64, h * 0.25)
        ..close(),
      paint,
    );

    // Plump cat body + tuxedo chest
    paint.color = violetMain;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.52, w * 0.56, h * 0.36),
        Radius.circular(w * 0.24),
      ),
      paint,
    );
    paint.color = lavender;
    canvas.drawOval(Rect.fromLTWH(w * 0.36, h * 0.59, w * 0.28, h * 0.25), paint);

    // Golden collar & bell charm
    paint.color = coralRed;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.30, h * 0.58, w * 0.40, h * 0.055),
        Radius.circular(w * 0.03),
      ),
      paint,
    );
    paint.color = sunYellow;
    canvas.drawCircle(Offset(w * 0.50, h * 0.64), w * 0.045, paint);

    // Head
    paint.color = violetMain;
    canvas.drawOval(Rect.fromLTWH(w * 0.18, h * 0.20, w * 0.64, h * 0.45), paint);

    // Whiskers
    final whiskerPaint = Paint()
      ..color = lavender.withValues(alpha: 0.85)
      ..strokeWidth = w * 0.022
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.12, h * 0.45), Offset(w * 0.27, h * 0.47), whiskerPaint);
    canvas.drawLine(Offset(w * 0.12, h * 0.52), Offset(w * 0.27, h * 0.51), whiskerPaint);
    canvas.drawLine(Offset(w * 0.88, h * 0.45), Offset(w * 0.73, h * 0.47), whiskerPaint);
    canvas.drawLine(Offset(w * 0.88, h * 0.52), Offset(w * 0.73, h * 0.51), whiskerPaint);

    // Cute pink nose & cat mouth
    paint.color = coralSoft;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.46, h * 0.48)
        ..lineTo(w * 0.54, h * 0.48)
        ..lineTo(w * 0.50, h * 0.53)
        ..close(),
      paint,
    );
    _drawCuteSmile(canvas, Offset(w * 0.50, h * 0.55), w * 0.075, lavender);

    // Expressive eyes
    _drawSingleEye(canvas, Offset(w * 0.37, h * 0.40), w * 0.10, violetDeep);
    _drawSingleEye(canvas, Offset(w * 0.63, h * 0.40), w * 0.10, violetDeep);
  }

  void _drawSingleEye(
    Canvas canvas,
    Offset center,
    double radius,
    Color browColor,
  ) {
    final paint = Paint()..isAntiAlias = true;
    paint.color = Colors.white;
    canvas.drawCircle(center, radius, paint);

    final isBlinking = _isNeutral && phase > 0.92;
    if (_isJoyful) {
      final arcPaint = Paint()
        ..color = inkDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.34
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;
      canvas.drawArc(
        Rect.fromCircle(center: center.translate(0, radius * 0.16), radius: radius * 0.56),
        math.pi * 1.12,
        math.pi * 0.76,
        false,
        arcPaint,
      );
    } else if (isBlinking) {
      final blinkPaint = Paint()
        ..color = inkDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.30
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        center.translate(-radius * 0.5, 0),
        center.translate(radius * 0.5, 0),
        blinkPaint,
      );
    } else {
      final pupilShift = mood == MascotMood.thinking
          ? Offset(radius * 0.22, -radius * 0.22)
          : (mood == MascotMood.encouraging
              ? Offset(radius * 0.08, -radius * 0.05)
              : Offset(radius * 0.10, 0));
      paint.color = inkDark;
      canvas.drawCircle(center + pupilShift, radius * 0.58, paint);

      paint.color = Colors.white;
      canvas.drawCircle(
        center + pupilShift + Offset(-radius * 0.20, -radius * 0.20),
        radius * 0.22,
        paint,
      );
      canvas.drawCircle(
        center + pupilShift + Offset(radius * 0.20, radius * 0.18),
        radius * 0.10,
        paint,
      );

      if (mood == MascotMood.encouraging) {
        final brow = Paint()
          ..color = browColor
          ..strokeWidth = radius * 0.26
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          center.translate(-radius * 0.85, -radius * 1.05),
          center.translate(radius * 0.45, -radius * 1.25),
          brow,
        );
      }
    }
  }

  void _drawCuteSmile(Canvas canvas, Offset center, double halfWidth, Color color) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = halfWidth * 0.32
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final bend = _isJoyful ? halfWidth * 0.65 : halfWidth * 0.35;
    canvas.drawPath(
      Path()
        ..moveTo(center.dx - halfWidth, center.dy)
        ..quadraticBezierTo(center.dx, center.dy + bend, center.dx + halfWidth, center.dy),
      p,
    );
  }

  void _paintMoodAccents(Canvas canvas, double w, double h, double wave) {
    final paint = Paint()..isAntiAlias = true;

    if (mood == MascotMood.thinking) {
      // Floating thought dots
      paint.color = const Color(0xFF38BDF8);
      canvas.drawCircle(Offset(w * 0.82, h * (0.24 - wave * 0.04)), w * 0.032, paint);
      canvas.drawCircle(Offset(w * 0.88, h * (0.15 - wave * 0.05)), w * 0.048, paint);
    }

    if (_isJoyful) {
      _drawSparkle(canvas, Offset(w * 0.13, h * (0.19 - wave * 0.05)), w * 0.065, sunYellow);
      _drawSparkle(canvas, Offset(w * 0.86, h * (0.18 - wave * 0.04)), w * 0.055, coralRed);
    }

    if (mood == MascotMood.celebrating) {
      // Golden celebration crown
      paint.color = sunYellow;
      canvas.drawPath(
        Path()
          ..moveTo(w * 0.35, h * 0.17)
          ..lineTo(w * 0.38, h * 0.04)
          ..lineTo(w * 0.45, h * 0.11)
          ..lineTo(w * 0.50, h * 0.01)
          ..lineTo(w * 0.55, h * 0.11)
          ..lineTo(w * 0.62, h * 0.05)
          ..lineTo(w * 0.64, h * 0.17)
          ..close(),
        paint,
      );
      _drawSparkle(
        canvas,
        Offset(w * 0.80, h * 0.74),
        w * 0.05,
        const Color(0xFF34D399),
      );
    }

    if (mood == MascotMood.encouraging) {
      final c = Offset(w * 0.83, h * 0.21 - wave * 2);
      final r = w * 0.048;
      paint.color = coralRed.withValues(alpha: 0.92);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy + r * 1.1)
          ..cubicTo(c.dx - r * 1.8, c.dy - r * 0.2, c.dx - r * 0.9, c.dy - r * 1.5, c.dx, c.dy - r * 0.4)
          ..cubicTo(c.dx + r * 0.9, c.dy - r * 1.5, c.dx + r * 1.8, c.dy - r * 0.2, c.dx, c.dy + r * 1.1)
          ..close(),
        paint,
      );
    }
  }

  void _drawSparkle(Canvas canvas, Offset center, double radius, Color color) {
    final p = Paint()
      ..color = color
      ..isAntiAlias = true;
    canvas.drawPath(
      Path()
        ..moveTo(center.dx, center.dy - radius)
        ..quadraticBezierTo(center.dx, center.dy, center.dx + radius, center.dy)
        ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + radius)
        ..quadraticBezierTo(center.dx, center.dy, center.dx - radius, center.dy)
        ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - radius)
        ..close(),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _CharacterCastPainter oldDelegate) =>
      oldDelegate.character != character ||
      oldDelegate.mood != mood ||
      oldDelegate.phase != phase;
}
