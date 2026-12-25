import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/language_models.dart';

/// Six recurring original fictional companions of LILON
/// (Learn Indigenous Languages of Nepal):
/// 1. Bikram — Adult male guide
/// 2. Sita — Adult female mentor
/// 3. Ram — Young boy learner (migrated safely from legacy 'Aarav')
/// 4. Maya — Young girl explorer
/// 5. Kale — Friendly, loyal black dog companion (Nepal-inspired collar)
/// 6. Gopi — Cheerful, curious green parrot (pronunciation & speaking guide)
enum CharacterType {
  adultMale(
    id: 'adult_male',
    name: 'Bikram',
    tagline: 'Warm Guide',
    isFemale: false,
    isChild: false,
    isAnimal: false,
    accentColor: Color(0xFF0EA5E9),
  ),
  adultFemale(
    id: 'adult_female',
    name: 'Sita',
    tagline: 'Kind Mentor',
    isFemale: true,
    isChild: false,
    isAnimal: false,
    accentColor: Color(0xFF10B981),
  ),
  boy(
    id: 'boy',
    name: 'Ram',
    tagline: 'Curious Learner',
    isFemale: false,
    isChild: true,
    isAnimal: false,
    accentColor: Color(0xFFF59E0B),
  ),
  girl(
    id: 'girl',
    name: 'Maya',
    tagline: 'Bright Explorer',
    isFemale: true,
    isChild: true,
    isAnimal: false,
    accentColor: Color(0xFF8B5CF6),
  ),
  dog(
    id: 'dog',
    name: 'Kale',
    tagline: 'Loyal Dog',
    isFemale: false,
    isChild: false,
    isAnimal: true,
    accentColor: Color(0xFFDC2626),
  ),
  parrot(
    id: 'parrot',
    name: 'Gopi',
    tagline: 'Speaking Parrot',
    isFemale: false,
    isChild: false,
    isAnimal: true,
    accentColor: Color(0xFF16A34A),
  );

  final String id;
  final String name;
  final String tagline;
  final bool isFemale;
  final bool isChild;
  final bool isAnimal;
  final Color accentColor;

  const CharacterType({
    required this.id,
    required this.name,
    required this.tagline,
    required this.isFemale,
    required this.isChild,
    required this.isAnimal,
    required this.accentColor,
  });

  /// Human companions that wear modular verified cultural clothing packs.
  static List<CharacterType> get humanCompanions =>
      const [adultMale, adultFemale, boy, girl];

  /// Safely maps current IDs, legacy v2 IDs, and legacy 'aarav' -> Ram.
  static CharacterType fromId(String id) {
    final lower = id.trim().toLowerCase();
    for (final c in values) {
      if (c.id == lower || c.name.toLowerCase() == lower) return c;
    }
    switch (lower) {
      case 'aarav':
      case 'llama':
      case 'fox':
        return CharacterType.boy; // Ram
      case 'toucan':
      case 'parrot':
        return CharacterType.parrot; // Gopi
      case 'owl':
        return CharacterType.adultMale; // Bikram
      case 'cat':
        return CharacterType.girl; // Maya
      case 'kale':
        return CharacterType.dog; // Kale
      case 'gopi':
        return CharacterType.parrot; // Gopi
      default:
        return CharacterType.adultFemale; // Sita
    }
  }
}

/// Expressive animation states shared across human mascots, Kale & Gopi.
enum MascotMood {
  neutral,
  idle,
  happy,
  thinking,
  speaking,
  listening,
  encouraging,
  celebrating,
  sleeping,
  excited,
}

/// Reusable, lightweight animated vector LILON mascot widget supporting all 6
/// LILON companions (Bikram, Sita, Ram, Maya, Kale, Gopi), modular cultural
/// clothing for human mascots, and smooth mood-reactive animations.
class MascotAvatar extends StatefulWidget {
  final CharacterType character;
  final MascotMood mood;
  final CulturalClothingPack clothingPack;
  final double size;

  const MascotAvatar({
    super.key,
    this.character = CharacterType.adultFemale,
    this.mood = MascotMood.neutral,
    this.clothingPack = CulturalClothingPack.neutral,
    this.size = 84,
  });

  factory MascotAvatar.fromId({
    Key? key,
    required String avatarId,
    MascotMood mood = MascotMood.neutral,
    CulturalClothingPack clothingPack = CulturalClothingPack.neutral,
    double size = 84,
  }) {
    return MascotAvatar(
      key: key,
      character: CharacterType.fromId(avatarId),
      mood: mood,
      clothingPack: clothingPack,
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
        return const Duration(milliseconds: 2000);
      case MascotMood.sleeping:
        return const Duration(milliseconds: 2600);
      case MascotMood.thinking:
      case MascotMood.listening:
        return const Duration(milliseconds: 1400);
      case MascotMood.speaking:
        return const Duration(milliseconds: 560);
      case MascotMood.happy:
        return const Duration(milliseconds: 740);
      case MascotMood.encouraging:
        return const Duration(milliseconds: 1600);
      case MascotMood.celebrating:
      case MascotMood.excited:
        return const Duration(milliseconds: 580);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${widget.character.name}, ${widget.character.tagline}',
      child: AnimatedBuilder(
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
              dy = -2.2 * wave;
              scaleX = 1.0 + 0.012 * wave;
              scaleY = 1.0 - 0.008 * wave;
              break;
            case MascotMood.sleeping:
              dy = 1.2 * wave;
              scaleX = 1.0 + 0.02 * wave;
              scaleY = 1.0 - 0.02 * wave;
              break;
            case MascotMood.thinking:
              dy = -1.5 * wave;
              tilt = -0.06 + 0.03 * wave;
              break;
            case MascotMood.listening:
              dy = -1.8 * wave;
              tilt = 0.06 * wave;
              scaleX = 1.0 + 0.02 * wave;
              break;
            case MascotMood.speaking:
              dy = -2.8 * wave;
              scaleY = 1.0 + 0.03 * wave;
              break;
            case MascotMood.happy:
              dy = -6.2 * wave;
              scaleY = 1.0 + 0.04 * wave;
              scaleX = 1.0 - 0.02 * wave;
              tilt = 0.03 * math.sin(t * math.pi * 2);
              break;
            case MascotMood.encouraging:
              dy = -1.2 * wave;
              tilt = -0.055 + 0.025 * wave;
              break;
            case MascotMood.celebrating:
            case MascotMood.excited:
              dy = -8.2 * wave;
              scaleY = 1.0 + 0.05 * wave;
              scaleX = 1.0 - 0.025 * wave;
              tilt = 0.05 * math.sin(t * math.pi * 2);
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
                    painter: switch (widget.character) {
                      CharacterType.dog => _KaleDogPainter(
                          mood: widget.mood,
                          animValue: t,
                        ),
                      CharacterType.parrot => _GopiParrotPainter(
                          mood: widget.mood,
                          animValue: t,
                        ),
                      _ => _LilonHumanMascotPainter(
                          character: widget.character,
                          mood: widget.mood,
                          clothingPack: widget.clothingPack,
                          animValue: t,
                        ),
                    },
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ============================================================================
// KALE — FRIENDLY LOYAL BLACK NEPAL DOG COMPANION
// ============================================================================
class _KaleDogPainter extends CustomPainter {
  final MascotMood mood;
  final double animValue;

  const _KaleDogPainter({required this.mood, required this.animValue});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.50;

    // Soft circular portrait backdrop
    canvas.drawCircle(
      Offset(cx, h * 0.52),
      w * 0.45,
      Paint()..color = const Color(0xFFDC2626).withValues(alpha: 0.12),
    );

    final clipPath = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, h * 0.52), radius: w * 0.46));
    canvas.save();
    canvas.clipPath(clipPath);

    // Animated wagging tail behind body!
    final wagAngle = (mood == MascotMood.celebrating ||
            mood == MascotMood.happy ||
            mood == MascotMood.excited)
        ? math.sin(animValue * math.pi * 4) * 0.45
        : (mood == MascotMood.sleeping
            ? 0.0
            : math.sin(animValue * math.pi * 2) * 0.16);
    canvas.save();
    canvas.translate(cx + w * 0.22, h * 0.78);
    canvas.rotate(wagAngle);
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(w * 0.14, -h * 0.12, w * 0.08, -h * 0.24),
      Paint()
        ..color = const Color(0xFF1F242D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.075
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();

    // Soft rounded black-fur shoulders/chest
    final furDark = Paint()..color = const Color(0xFF1E232B);
    final furMid = Paint()..color = const Color(0xFF2D3440);
    final tanAccent = Paint()..color = const Color(0xFFE2A76F);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.86),
        width: w * 0.58,
        height: h * 0.44,
      ),
      furDark,
    );
    // Warm soft chest patch
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.85),
        width: w * 0.24,
        height: h * 0.24,
      ),
      Paint()..color = const Color(0xFF475569).withValues(alpha: 0.45),
    );

    // Nepal-inspired crimson & gold woven collar with small brass bell
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(cx, h * 0.65),
        width: w * 0.40,
        height: h * 0.22,
      ),
      0.22,
      math.pi - 0.44,
      false,
      Paint()
        ..color = const Color(0xFFB91C1C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.072
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(cx, h * 0.655),
        width: w * 0.36,
        height: h * 0.20,
      ),
      0.34,
      math.pi - 0.68,
      false,
      Paint()
        ..color = const Color(0xFFFBBF24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.018
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      Offset(cx, h * 0.775),
      w * 0.044,
      Paint()..color = const Color(0xFFF59E0B),
    );

    // Floppy expressive ears
    final earBounce = mood == MascotMood.excited || mood == MascotMood.celebrating
        ? -h * 0.03 * math.sin(animValue * math.pi * 2)
        : 0.0;
    final leftEar = Path()
      ..moveTo(cx - w * 0.20, h * 0.32)
      ..quadraticBezierTo(
        cx - w * 0.36,
        h * 0.36 + earBounce,
        cx - w * 0.31,
        h * 0.57 + earBounce,
      )
      ..quadraticBezierTo(
        cx - w * 0.22,
        h * 0.56 + earBounce,
        cx - w * 0.19,
        h * 0.43,
      )
      ..close();
    final rightEar = Path()
      ..moveTo(cx + w * 0.20, h * 0.32)
      ..quadraticBezierTo(
        cx + w * 0.36,
        h * 0.36 + earBounce,
        cx + w * 0.31,
        h * 0.57 + earBounce,
      )
      ..quadraticBezierTo(
        cx + w * 0.22,
        h * 0.56 + earBounce,
        cx + w * 0.19,
        h * 0.43,
      )
      ..close();
    canvas.drawPath(leftEar, furDark);
    canvas.drawPath(rightEar, furDark);

    // Friendly rounded dog head
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.46),
        width: w * 0.50,
        height: h * 0.44,
      ),
      furMid,
    );

    // Classic Nepali black-dog warm tan eyebrow dots ("chār-ānkhe" / friendly brow pips)
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx - w * 0.095, h * 0.365),
        width: w * 0.062,
        height: h * 0.036,
      ),
      tanAccent,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx + w * 0.095, h * 0.365),
        width: w * 0.062,
        height: h * 0.036,
      ),
      tanAccent,
    );

    // Soft warm muzzle
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.555),
        width: w * 0.28,
        height: h * 0.19,
      ),
      Paint()..color = const Color(0xFFD6A06E),
    );

    // Eyes
    final eyeY = h * 0.445;
    if (mood == MascotMood.sleeping) {
      final sleepPen = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx - w * 0.10, eyeY),
          width: w * 0.09,
          height: h * 0.05,
        ),
        0.2,
        math.pi - 0.4,
        false,
        sleepPen,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx + w * 0.10, eyeY),
          width: w * 0.09,
          height: h * 0.05,
        ),
        0.2,
        math.pi - 0.4,
        false,
        sleepPen,
      );
    } else if (mood == MascotMood.happy ||
        mood == MascotMood.celebrating ||
        mood == MascotMood.excited) {
      final happyPen = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.028
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx - w * 0.10, eyeY),
          width: w * 0.09,
          height: h * 0.06,
        ),
        math.pi * 1.15,
        math.pi * 0.70,
        false,
        happyPen,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx + w * 0.10, eyeY),
          width: w * 0.09,
          height: h * 0.06,
        ),
        math.pi * 1.15,
        math.pi * 0.70,
        false,
        happyPen,
      );
    } else {
      canvas.drawCircle(
        Offset(cx - w * 0.10, eyeY),
        w * 0.044,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        Offset(cx + w * 0.10, eyeY),
        w * 0.044,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        Offset(cx - w * 0.095, eyeY),
        w * 0.028,
        Paint()..color = const Color(0xFF111827),
      );
      canvas.drawCircle(
        Offset(cx + w * 0.095, eyeY),
        w * 0.028,
        Paint()..color = const Color(0xFF111827),
      );
      canvas.drawCircle(
        Offset(cx - w * 0.105, eyeY - h * 0.01),
        w * 0.011,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        Offset(cx + w * 0.085, eyeY - h * 0.01),
        w * 0.011,
        Paint()..color = Colors.white,
      );
    }

    // Shiny dark button nose
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.515),
        width: w * 0.11,
        height: h * 0.072,
      ),
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx - w * 0.018, h * 0.502),
        width: w * 0.032,
        height: h * 0.016,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.65),
    );

    // Friendly smile & playful tongue on happy/celebrating/excited
    final mouthPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.022
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(cx, h * 0.55),
      Offset(cx, h * 0.585),
      mouthPaint,
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(cx - w * 0.04, h * 0.58),
        width: w * 0.08,
        height: h * 0.045,
      ),
      0.1,
      math.pi - 0.2,
      false,
      mouthPaint,
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(cx + w * 0.04, h * 0.58),
        width: w * 0.08,
        height: h * 0.045,
      ),
      0.1,
      math.pi - 0.2,
      false,
      mouthPaint,
    );

    if (mood == MascotMood.happy ||
        mood == MascotMood.celebrating ||
        mood == MascotMood.excited) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, h * 0.625),
            width: w * 0.072,
            height: h * 0.068,
          ),
          Radius.circular(w * 0.036),
        ),
        Paint()..color = const Color(0xFFF43F5E),
      );
    }

    canvas.restore();

    // Portrait border
    canvas.drawCircle(
      Offset(cx, h * 0.52),
      w * 0.455,
      Paint()
        ..color = const Color(0xFFDC2626).withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025,
    );

    if (mood == MascotMood.celebrating ||
        mood == MascotMood.happy ||
        mood == MascotMood.excited) {
      _drawSparkle(canvas, Offset(w * 0.16, h * 0.20), w * 0.055);
      _drawSparkle(canvas, Offset(w * 0.84, h * 0.18), w * 0.048);
    } else if (mood == MascotMood.sleeping) {
      final tp = TextPainter(
        text: TextSpan(
          text: 'zZ',
          style: TextStyle(
            color: const Color(0xFF64748B),
            fontSize: w * 0.14,
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(w * 0.72, h * 0.14 - h * 0.03 * animValue));
    }
  }

  @override
  bool shouldRepaint(covariant _KaleDogPainter old) =>
      old.mood != mood || old.animValue != animValue;
}

// ============================================================================
// GOPI — CHEERFUL GREEN NEPAL PARROT (PRONUNCIATION & SPEAKING COMPANION)
// ============================================================================
class _GopiParrotPainter extends CustomPainter {
  final MascotMood mood;
  final double animValue;

  const _GopiParrotPainter({required this.mood, required this.animValue});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.50;

    // Soft circular portrait backdrop
    canvas.drawCircle(
      Offset(cx, h * 0.52),
      w * 0.45,
      Paint()..color = const Color(0xFF16A34A).withValues(alpha: 0.13),
    );

    final clipPath = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, h * 0.52), radius: w * 0.46));
    canvas.save();
    canvas.clipPath(clipPath);

    final greenMain = Paint()..color = const Color(0xFF22C55E);
    final greenDeep = Paint()..color = const Color(0xFF15803D);
    final limeGlow = Paint()..color = const Color(0xFF86EFAC);

    // Subtle fluttering wings on left & right
    final flutter = (mood == MascotMood.celebrating ||
            mood == MascotMood.happy ||
            mood == MascotMood.speaking ||
            mood == MascotMood.excited)
        ? math.sin(animValue * math.pi * 2) * 0.18
        : math.sin(animValue * math.pi) * 0.04;

    canvas.save();
    canvas.translate(cx - w * 0.18, h * 0.72);
    canvas.rotate(-flutter);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(-w * 0.08, h * 0.06), width: w * 0.22, height: h * 0.34),
      greenDeep,
    );
    // Colorful wing tip detail (Himalayan sky blue + gold feather)
    canvas.drawOval(
      Rect.fromCenter(center: Offset(-w * 0.10, h * 0.15), width: w * 0.12, height: h * 0.12),
      Paint()..color = const Color(0xFF0EA5E9),
    );
    canvas.restore();

    canvas.save();
    canvas.translate(cx + w * 0.18, h * 0.72);
    canvas.rotate(flutter);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.08, h * 0.06), width: w * 0.22, height: h * 0.34),
      greenDeep,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.10, h * 0.15), width: w * 0.12, height: h * 0.12),
      Paint()..color = const Color(0xFFF59E0B),
    );
    canvas.restore();

    // Rounded parrot body
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.80),
        width: w * 0.50,
        height: h * 0.46,
      ),
      greenMain,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.84),
        width: w * 0.30,
        height: h * 0.30,
      ),
      limeGlow,
    );

    // Subtle rose-ringed parakeet crimson neck ring (inspired by Nepal's green parrots!)
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(cx, h * 0.62),
        width: w * 0.34,
        height: h * 0.16,
      ),
      0.22,
      math.pi - 0.44,
      false,
      Paint()
        ..color = const Color(0xFFEF4444)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.036
        ..strokeCap = StrokeCap.round,
    );

    // Cheerful feather crest tufts at crown
    final tuft = Path()
      ..moveTo(cx - w * 0.04, h * 0.24)
      ..quadraticBezierTo(cx - w * 0.08, h * 0.13, cx + w * 0.02, h * 0.17)
      ..quadraticBezierTo(cx + w * 0.08, h * 0.12, cx + w * 0.06, h * 0.24)
      ..close();
    canvas.drawPath(tuft, greenDeep);

    // Rounded parrot head
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.43),
        width: w * 0.46,
        height: h * 0.42,
      ),
      greenMain,
    );

    // Bright eye patches & expressive eyes
    final eyeY = h * 0.41;
    canvas.drawCircle(
      Offset(cx - w * 0.11, eyeY),
      w * 0.072,
      Paint()..color = const Color(0xFFECFDF5),
    );
    canvas.drawCircle(
      Offset(cx + w * 0.11, eyeY),
      w * 0.072,
      Paint()..color = const Color(0xFFECFDF5),
    );

    if (mood == MascotMood.happy || mood == MascotMood.celebrating) {
      final arcPen = Paint()
        ..color = const Color(0xFF0F172A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.028
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx - w * 0.11, eyeY + h * 0.01),
          width: w * 0.085,
          height: h * 0.055,
        ),
        math.pi * 1.12,
        math.pi * 0.76,
        false,
        arcPen,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx + w * 0.11, eyeY + h * 0.01),
          width: w * 0.085,
          height: h * 0.055,
        ),
        math.pi * 1.12,
        math.pi * 0.76,
        false,
        arcPen,
      );
    } else {
      final lookShift = mood == MascotMood.thinking ? w * 0.014 : 0.0;
      canvas.drawCircle(
        Offset(cx - w * 0.105 + lookShift, eyeY),
        w * 0.036,
        Paint()..color = const Color(0xFF0F172A),
      );
      canvas.drawCircle(
        Offset(cx + w * 0.105 + lookShift, eyeY),
        w * 0.036,
        Paint()..color = const Color(0xFF0F172A),
      );
      canvas.drawCircle(
        Offset(cx - w * 0.115 + lookShift, eyeY - h * 0.012),
        w * 0.013,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        Offset(cx + w * 0.095 + lookShift, eyeY - h * 0.012),
        w * 0.013,
        Paint()..color = Colors.white,
      );
    }

    // Distinctive Coral-Red Curved Parrot Beak (animates when speaking!)
    final beakOpen = mood == MascotMood.speaking
        ? h * 0.035 * math.sin(animValue * math.pi)
        : 0.0;
    // Lower mandible
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.545 + beakOpen),
        width: w * 0.12,
        height: h * 0.065,
      ),
      Paint()..color = const Color(0xFFDC2626),
    );
    // Curved upper coral beak
    final upperBeak = Path()
      ..moveTo(cx - w * 0.09, h * 0.48)
      ..quadraticBezierTo(cx, h * 0.43, cx + w * 0.09, h * 0.48)
      ..quadraticBezierTo(cx + w * 0.08, h * 0.57, cx, h * 0.59)
      ..quadraticBezierTo(cx - w * 0.08, h * 0.57, cx - w * 0.09, h * 0.48)
      ..close();
    canvas.drawPath(upperBeak, Paint()..color = const Color(0xFFF97316));
    canvas.drawPath(
      upperBeak,
      Paint()
        ..color = const Color(0xFFEF4444).withValues(alpha: 0.65),
    );
    // Beak shine
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx - w * 0.022, h * 0.485),
        width: w * 0.032,
        height: h * 0.018,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );

    canvas.restore();

    // Portrait border
    canvas.drawCircle(
      Offset(cx, h * 0.52),
      w * 0.455,
      Paint()
        ..color = const Color(0xFF16A34A).withValues(alpha: 0.44)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025,
    );

    // Audio wave arcs when Gopi is listening or speaking!
    if (mood == MascotMood.listening || mood == MascotMood.speaking) {
      final wavePaint = Paint()
        ..color = const Color(0xFF0EA5E9).withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.024
        ..strokeCap = StrokeCap.round;
      final r1 = w * (0.065 + 0.025 * animValue);
      final r2 = w * (0.115 + 0.03 * animValue);
      canvas.drawArc(
        Rect.fromCircle(center: Offset(w * 0.84, h * 0.44), radius: r1),
        -0.75,
        1.5,
        false,
        wavePaint,
      );
      canvas.drawArc(
        Rect.fromCircle(center: Offset(w * 0.84, h * 0.44), radius: r2),
        -0.65,
        1.3,
        false,
        wavePaint..color = const Color(0xFF0EA5E9).withValues(alpha: 0.45),
      );
    } else if (mood == MascotMood.celebrating || mood == MascotMood.happy) {
      _drawSparkle(canvas, Offset(w * 0.16, h * 0.20), w * 0.055);
      _drawSparkle(canvas, Offset(w * 0.84, h * 0.18), w * 0.048);
    }
  }

  @override
  bool shouldRepaint(covariant _GopiParrotPainter old) =>
      old.mood != mood || old.animValue != animValue;
}

void _drawSparkle(Canvas canvas, Offset center, double r) {
  final paint = Paint()..color = const Color(0xFFFBBF24);
  final path = Path();
  for (int i = 0; i < 4; i++) {
    final angle = i * math.pi / 2;
    final outer = Offset(
      center.dx + math.cos(angle) * r,
      center.dy + math.sin(angle) * r,
    );
    final innerAngle = angle + math.pi / 4;
    final inner = Offset(
      center.dx + math.cos(innerAngle) * r * 0.35,
      center.dy + math.sin(innerAngle) * r * 0.35,
    );
    if (i == 0) {
      path.moveTo(outer.dx, outer.dy);
    } else {
      path.lineTo(outer.dx, outer.dy);
    }
    path.lineTo(inner.dx, inner.dy);
  }
  path.close();
  canvas.drawPath(path, paint);
}

// ============================================================================
// HUMAN LILON COMPANIONS (BIKRAM, SITA, RAM, MAYA) WITH CULTURAL ATTIRE
// ============================================================================
class _LilonHumanMascotPainter extends CustomPainter {
  final CharacterType character;
  final MascotMood mood;
  final CulturalClothingPack clothingPack;
  final double animValue;

  const _LilonHumanMascotPainter({
    required this.character,
    required this.mood,
    required this.clothingPack,
    required this.animValue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;

    final bgColor = character.accentColor.withValues(alpha: 0.13);
    canvas.drawCircle(
      Offset(cx, h * 0.52),
      w * 0.45,
      Paint()..color = bgColor,
    );

    final clipPath = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, h * 0.52), radius: w * 0.46));
    canvas.save();
    canvas.clipPath(clipPath);

    _paintBackHair(canvas, w, h, cx);
    _paintCulturalClothingBody(canvas, w, h, cx);
    _paintHeadAndFace(canvas, w, h, cx);
    _paintFrontHair(canvas, w, h, cx);
    _paintCulturalHeadwear(canvas, w, h, cx);

    canvas.restore();

    canvas.drawCircle(
      Offset(cx, h * 0.52),
      w * 0.455,
      Paint()
        ..color = character.accentColor.withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025,
    );

    _paintMoodAccents(canvas, w, h);
  }

  Color get _skinTone {
    switch (character) {
      case CharacterType.adultMale:
        return const Color(0xFFD99B6C);
      case CharacterType.adultFemale:
        return const Color(0xFFE5AE80);
      case CharacterType.boy:
        return const Color(0xFFE0A373);
      case CharacterType.girl:
        return const Color(0xFFEAB88E);
      default:
        return const Color(0xFFE5AE80);
    }
  }

  Color get _hairColor {
    switch (character) {
      case CharacterType.adultMale:
        return const Color(0xFF1F2430);
      case CharacterType.adultFemale:
        return const Color(0xFF1C1B24);
      case CharacterType.boy:
        return const Color(0xFF282220);
      case CharacterType.girl:
        return const Color(0xFF231D1B);
      default:
        return const Color(0xFF1C1B24);
    }
  }

  void _paintBackHair(Canvas canvas, double w, double h, double cx) {
    final hairPaint = Paint()..color = _hairColor;
    if (character == CharacterType.adultFemale) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, h * 0.48),
          width: w * 0.54,
          height: h * 0.46,
        ),
        hairPaint,
      );
      canvas.drawCircle(Offset(cx + w * 0.21, h * 0.50), w * 0.11, hairPaint);
    } else if (character == CharacterType.girl) {
      canvas.drawCircle(Offset(cx - w * 0.24, h * 0.50), w * 0.095, hairPaint);
      canvas.drawCircle(Offset(cx + w * 0.24, h * 0.50), w * 0.095, hairPaint);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx - w * 0.26, h * 0.62),
          width: w * 0.10,
          height: h * 0.20,
        ),
        hairPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx + w * 0.26, h * 0.62),
          width: w * 0.10,
          height: h * 0.20,
        ),
        hairPaint,
      );
      final tiePaint = Paint()..color = const Color(0xFFEF4444);
      canvas.drawCircle(Offset(cx - w * 0.24, h * 0.54), w * 0.028, tiePaint);
      canvas.drawCircle(Offset(cx + w * 0.24, h * 0.54), w * 0.028, tiePaint);
    }
  }

  void _paintCulturalClothingBody(
    Canvas canvas,
    double w,
    double h,
    double cx,
  ) {
    final shoulderW = character.isChild ? w * 0.62 : w * 0.72;
    final bodyRect = Rect.fromCenter(
      center: Offset(cx, h * 0.89),
      width: shoulderW,
      height: h * 0.44,
    );
    final isFem = character.isFemale;

    Color baseGarment;
    Color accentGarment;
    switch (clothingPack) {
      case CulturalClothingPack.neutral:
        baseGarment = character.accentColor;
        accentGarment = Colors.white.withValues(alpha: 0.85);
        break;
      case CulturalClothingPack.newar:
        baseGarment = isFem ? const Color(0xFFB91C1C) : const Color(0xFFF3F4F6);
        accentGarment = const Color(0xFF18181B);
        break;
      case CulturalClothingPack.tamang:
        baseGarment = isFem ? const Color(0xFFBE185D) : const Color(0xFF1E293B);
        accentGarment = const Color(0xFFF59E0B);
        break;
      case CulturalClothingPack.gurung:
        baseGarment = isFem ? const Color(0xFF991B1B) : const Color(0xFFF8FAFC);
        accentGarment = const Color(0xFFD97706);
        break;
      case CulturalClothingPack.magar:
        baseGarment = isFem ? const Color(0xFFDC2626) : const Color(0xFF334155);
        accentGarment = const Color(0xFF047857);
        break;
      case CulturalClothingPack.limbu:
        baseGarment = isFem ? const Color(0xFF1E3A8A) : const Color(0xFF1F2937);
        accentGarment = const Color(0xFFDC2626);
        break;
      case CulturalClothingPack.maithili:
        baseGarment = isFem ? const Color(0xFFF59E0B) : const Color(0xFFFEF3C7);
        accentGarment = const Color(0xFFB91C1C);
        break;
      case CulturalClothingPack.tharuDangaura:
        baseGarment = isFem ? const Color(0xFF1D4ED8) : const Color(0xFFF8FAFC);
        accentGarment = const Color(0xFFEF4444);
        break;
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.24)),
      Paint()..color = baseGarment,
    );

    switch (clothingPack) {
      case CulturalClothingPack.neutral:
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(cx, h * 0.69),
            width: w * 0.24,
            height: h * 0.14,
          ),
          0.1,
          math.pi - 0.2,
          false,
          Paint()
            ..color = accentGarment
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.032
            ..strokeCap = StrokeCap.round,
        );
        break;
      case CulturalClothingPack.newar:
        if (isFem) {
          final sash = Path()
            ..moveTo(cx - w * 0.26, h * 0.72)
            ..lineTo(cx + w * 0.28, h * 0.96)
            ..lineTo(cx + w * 0.16, h * 1.02)
            ..lineTo(cx - w * 0.32, h * 0.80)
            ..close();
          canvas.drawPath(sash, Paint()..color = const Color(0xFF18181B));
          canvas.drawLine(
            Offset(cx - w * 0.26, h * 0.73),
            Offset(cx + w * 0.26, h * 0.96),
            Paint()
              ..color = const Color(0xFFDC2626)
              ..strokeWidth = w * 0.034,
          );
        } else {
          canvas.drawRect(
            Rect.fromLTWH(cx - w * 0.24, h * 0.70, w * 0.17, h * 0.30),
            Paint()..color = const Color(0xFF1F2937),
          );
          canvas.drawRect(
            Rect.fromLTWH(cx + w * 0.07, h * 0.70, w * 0.17, h * 0.30),
            Paint()..color = const Color(0xFF1F2937),
          );
        }
        break;
      case CulturalClothingPack.tamang:
        if (isFem) {
          const stripeColors = [
            Color(0xFFEF4444),
            Color(0xFFF59E0B),
            Color(0xFF10B981),
            Color(0xFF2563EB),
          ];
          for (int i = 0; i < stripeColors.length; i++) {
            canvas.drawRect(
              Rect.fromLTWH(
                cx - w * 0.18,
                h * (0.78 + i * 0.045),
                w * 0.36,
                h * 0.032,
              ),
              Paint()..color = stripeColors[i],
            );
          }
          canvas.drawCircle(
            Offset(cx, h * 0.74),
            w * 0.035,
            Paint()..color = const Color(0xFFFCD34D),
          );
        } else {
          final bhangraPaint = Paint()
            ..color = const Color(0xFFF5F5F4)
            ..strokeWidth = w * 0.11
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(
            Offset(cx - w * 0.22, h * 0.73),
            Offset(cx + w * 0.20, h * 0.98),
            bhangraPaint,
          );
          canvas.drawLine(
            Offset(cx + w * 0.22, h * 0.73),
            Offset(cx - w * 0.20, h * 0.98),
            bhangraPaint,
          );
        }
        break;
      case CulturalClothingPack.gurung:
      case CulturalClothingPack.magar:
        if (isFem) {
          final ghalek = Path()
            ..moveTo(cx - w * 0.26, h * 0.71)
            ..lineTo(cx + w * 0.28, h * 0.94)
            ..lineTo(cx + w * 0.16, h * 1.03)
            ..lineTo(cx - w * 0.32, h * 0.84)
            ..close();
          canvas.drawPath(
            ghalek,
            Paint()
              ..color = clothingPack == CulturalClothingPack.gurung
                  ? const Color(0xFF1E293B)
                  : const Color(0xFF065F46),
          );
          canvas.drawLine(
            Offset(cx - w * 0.26, h * 0.72),
            Offset(cx + w * 0.27, h * 0.95),
            Paint()
              ..color = const Color(0xFFFBBF24)
              ..strokeWidth = w * 0.028,
          );
        } else {
          final bhangra = Paint()
            ..color = const Color(0xFFE7E5E4)
            ..strokeWidth = w * 0.105
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(
            Offset(cx - w * 0.21, h * 0.73),
            Offset(cx + w * 0.18, h * 0.98),
            bhangra,
          );
          canvas.drawLine(
            Offset(cx + w * 0.21, h * 0.73),
            Offset(cx - w * 0.18, h * 0.98),
            bhangra,
          );
        }
        break;
      case CulturalClothingPack.limbu:
        canvas.drawRect(
          Rect.fromLTWH(cx - w * 0.14, h * 0.71, w * 0.28, h * 0.26),
          Paint()..color = const Color(0xFFDC2626),
        );
        final diamond = Path()
          ..moveTo(cx, h * 0.75)
          ..lineTo(cx + w * 0.07, h * 0.81)
          ..lineTo(cx, h * 0.87)
          ..lineTo(cx - w * 0.07, h * 0.81)
          ..close();
        canvas.drawPath(diamond, Paint()..color = const Color(0xFFFBBF24));
        break;
      case CulturalClothingPack.maithili:
        if (isFem) {
          final pallu = Path()
            ..moveTo(cx - w * 0.24, h * 0.72)
            ..lineTo(cx + w * 0.28, h * 0.95)
            ..lineTo(cx + w * 0.18, h * 1.02)
            ..lineTo(cx - w * 0.30, h * 0.82)
            ..close();
          canvas.drawPath(pallu, Paint()..color = const Color(0xFFB91C1C));
          canvas.drawLine(
            Offset(cx - w * 0.24, h * 0.73),
            Offset(cx + w * 0.26, h * 0.95),
            Paint()
              ..color = const Color(0xFFFDE047)
              ..strokeWidth = w * 0.025,
          );
        } else {
          canvas.drawLine(
            Offset(cx, h * 0.71),
            Offset(cx, h * 0.92),
            Paint()
              ..color = const Color(0xFFB91C1C)
              ..strokeWidth = w * 0.032,
          );
        }
        break;
      case CulturalClothingPack.tharuDangaura:
        if (isFem) {
          canvas.drawArc(
            Rect.fromCenter(
              center: Offset(cx, h * 0.72),
              width: w * 0.30,
              height: h * 0.16,
            ),
            0.1,
            math.pi - 0.2,
            false,
            Paint()
              ..color = const Color(0xFFFBBF24)
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * 0.032,
          );
          canvas.drawCircle(
            Offset(cx, h * 0.82),
            w * 0.026,
            Paint()..color = const Color(0xFFEF4444),
          );
        } else {
          canvas.drawLine(
            Offset(cx - w * 0.10, h * 0.72),
            Offset(cx + w * 0.10, h * 0.72),
            Paint()
              ..color = const Color(0xFFEF4444)
              ..strokeWidth = w * 0.03,
          );
        }
        break;
    }
  }

  void _paintHeadAndFace(Canvas canvas, double w, double h, double cx) {
    final skinPaint = Paint()..color = _skinTone;
    final shadowSkin = Paint()
      ..color = Color.lerp(_skinTone, const Color(0xFF6B3E26), 0.18)!;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, h * 0.67),
          width: w * 0.16,
          height: h * 0.15,
        ),
        Radius.circular(w * 0.06),
      ),
      shadowSkin,
    );

    final headR = character.isChild ? w * 0.235 : w * 0.225;
    final headCy = character.isChild ? h * 0.45 : h * 0.44;
    canvas.drawCircle(Offset(cx - headR, headCy + h * 0.02), w * 0.048, skinPaint);
    canvas.drawCircle(Offset(cx + headR, headCy + h * 0.02), w * 0.048, skinPaint);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, headCy),
        width: headR * 2.02,
        height: headR * 2.15,
      ),
      skinPaint,
    );

    final cheekPaint = Paint()
      ..color = const Color(0xFFF87171).withValues(alpha: 0.25);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx - w * 0.125, headCy + h * 0.065),
        width: w * 0.085,
        height: h * 0.045,
      ),
      cheekPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx + w * 0.125, headCy + h * 0.065),
        width: w * 0.085,
        height: h * 0.045,
      ),
      cheekPaint,
    );

    if (character == CharacterType.adultFemale &&
        clothingPack != CulturalClothingPack.neutral) {
      canvas.drawCircle(
        Offset(cx, headCy - h * 0.075),
        w * 0.020,
        Paint()..color = const Color(0xFFDC2626),
      );
    }

    final eyeY = headCy + h * 0.005;
    final eyeDx = w * 0.088;
    final eyePaint = Paint()..color = const Color(0xFF1F2937);
    final browPaint = Paint()
      ..color = _hairColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.024
      ..strokeCap = StrokeCap.round;

    if (mood == MascotMood.happy ||
        mood == MascotMood.celebrating ||
        mood == MascotMood.excited) {
      final arcPaint = Paint()
        ..color = const Color(0xFF1F2937)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.028
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx - eyeDx, eyeY + h * 0.01),
          width: w * 0.085,
          height: h * 0.06,
        ),
        math.pi * 1.12,
        math.pi * 0.76,
        false,
        arcPaint,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx + eyeDx, eyeY + h * 0.01),
          width: w * 0.085,
          height: h * 0.06,
        ),
        math.pi * 1.12,
        math.pi * 0.76,
        false,
        arcPaint,
      );
    } else {
      final pupilOffsetX = mood == MascotMood.thinking ? w * 0.012 : 0.0;
      canvas.drawCircle(Offset(cx - eyeDx, eyeY), w * 0.036, eyePaint);
      canvas.drawCircle(Offset(cx + eyeDx, eyeY), w * 0.036, eyePaint);
      final shine = Paint()..color = Colors.white;
      canvas.drawCircle(
        Offset(cx - eyeDx - w * 0.01 + pupilOffsetX, eyeY - h * 0.01),
        w * 0.013,
        shine,
      );
      canvas.drawCircle(
        Offset(cx + eyeDx - w * 0.01 + pupilOffsetX, eyeY - h * 0.01),
        w * 0.013,
        shine,
      );
    }

    final browY = eyeY - h * 0.055;
    final leftLift = mood == MascotMood.thinking ? -h * 0.014 : 0.0;
    canvas.drawLine(
      Offset(cx - eyeDx - w * 0.038, browY + leftLift),
      Offset(cx - eyeDx + w * 0.035, browY),
      browPaint,
    );
    canvas.drawLine(
      Offset(cx + eyeDx - w * 0.035, browY),
      Offset(cx + eyeDx + w * 0.038, browY),
      browPaint,
    );

    if (character == CharacterType.adultMale) {
      final stachePaint = Paint()
        ..color = _hairColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx, headCy + h * 0.095),
          width: w * 0.14,
          height: h * 0.04,
        ),
        math.pi * 1.15,
        math.pi * 0.70,
        false,
        stachePaint,
      );
    }

    final mouthY = headCy + h * 0.108;
    final mouthPaint = Paint()
      ..color = const Color(0xFF7C2D12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.026
      ..strokeCap = StrokeCap.round;

    switch (mood) {
      case MascotMood.happy:
      case MascotMood.celebrating:
      case MascotMood.excited:
        final smile = Path()
          ..moveTo(cx - w * 0.07, mouthY - h * 0.005)
          ..quadraticBezierTo(cx, mouthY + h * 0.07, cx + w * 0.07, mouthY - h * 0.005)
          ..close();
        canvas.drawPath(smile, Paint()..color = const Color(0xFF991B1B));
        break;
      case MascotMood.speaking:
        final openH = h * (0.025 + 0.025 * math.sin(animValue * math.pi));
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(cx, mouthY + h * 0.01),
            width: w * 0.07,
            height: openH,
          ),
          Paint()..color = const Color(0xFF991B1B),
        );
        break;
      case MascotMood.thinking:
      case MascotMood.sleeping:
        canvas.drawLine(
          Offset(cx - w * 0.04, mouthY + h * 0.01),
          Offset(cx + w * 0.04, mouthY),
          mouthPaint,
        );
        break;
      case MascotMood.encouraging:
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(cx, mouthY - h * 0.005),
            width: w * 0.10,
            height: h * 0.045,
          ),
          0.18,
          math.pi - 0.36,
          false,
          mouthPaint,
        );
        break;
      case MascotMood.neutral:
      case MascotMood.idle:
      case MascotMood.listening:
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(cx, mouthY - h * 0.01),
            width: w * 0.115,
            height: h * 0.055,
          ),
          0.12,
          math.pi - 0.24,
          false,
          mouthPaint,
        );
        break;
    }
  }

  void _paintFrontHair(Canvas canvas, double w, double h, double cx) {
    final hairPaint = Paint()..color = _hairColor;
    final headCy = character.isChild ? h * 0.45 : h * 0.44;

    if (character == CharacterType.adultMale || character == CharacterType.boy) {
      final cap = Path()
        ..moveTo(cx - w * 0.23, headCy - h * 0.03)
        ..quadraticBezierTo(cx - w * 0.22, headCy - h * 0.26, cx, headCy - h * 0.25)
        ..quadraticBezierTo(cx + w * 0.23, headCy - h * 0.25, cx + w * 0.23, headCy - h * 0.03)
        ..quadraticBezierTo(cx + w * 0.08, headCy - h * 0.14, cx - w * 0.08, headCy - h * 0.11)
        ..quadraticBezierTo(cx - w * 0.17, headCy - h * 0.10, cx - w * 0.23, headCy - h * 0.03)
        ..close();
      canvas.drawPath(cap, hairPaint);
    } else {
      final leftPart = Path()
        ..moveTo(cx - w * 0.24, headCy - h * 0.01)
        ..quadraticBezierTo(cx - w * 0.23, headCy - h * 0.25, cx + w * 0.02, headCy - h * 0.24)
        ..quadraticBezierTo(cx - w * 0.08, headCy - h * 0.10, cx - w * 0.24, headCy - h * 0.01)
        ..close();
      final rightPart = Path()
        ..moveTo(cx + w * 0.24, headCy - h * 0.01)
        ..quadraticBezierTo(cx + w * 0.23, headCy - h * 0.25, cx - w * 0.02, headCy - h * 0.24)
        ..quadraticBezierTo(cx + w * 0.08, headCy - h * 0.10, cx + w * 0.24, headCy - h * 0.01)
        ..close();
      canvas.drawPath(leftPart, hairPaint);
      canvas.drawPath(rightPart, hairPaint);
    }
  }

  void _paintCulturalHeadwear(Canvas canvas, double w, double h, double cx) {
    final isFem = character.isFemale;
    final topY = character.isChild ? h * 0.23 : h * 0.22;

    if (!isFem && clothingPack == CulturalClothingPack.newar) {
      final topi = Path()
        ..moveTo(cx - w * 0.19, topY + h * 0.06)
        ..lineTo(cx - w * 0.15, topY - h * 0.06)
        ..lineTo(cx + w * 0.12, topY - h * 0.08)
        ..lineTo(cx + w * 0.19, topY + h * 0.06)
        ..close();
      canvas.drawPath(topi, Paint()..color = const Color(0xFF18181B));
    } else if (!isFem &&
        (clothingPack == CulturalClothingPack.limbu ||
            clothingPack == CulturalClothingPack.tamang ||
            clothingPack == CulturalClothingPack.gurung ||
            clothingPack == CulturalClothingPack.magar)) {
      final topi = Path()
        ..moveTo(cx - w * 0.19, topY + h * 0.06)
        ..lineTo(cx - w * 0.15, topY - h * 0.06)
        ..lineTo(cx + w * 0.12, topY - h * 0.08)
        ..lineTo(cx + w * 0.19, topY + h * 0.06)
        ..close();
      canvas.drawPath(
        topi,
        Paint()
          ..color = clothingPack == CulturalClothingPack.limbu
              ? const Color(0xFFB91C1C)
              : const Color(0xFF334155),
      );
      canvas.drawLine(
        Offset(cx - w * 0.14, topY + h * 0.01),
        Offset(cx + w * 0.14, topY + h * 0.01),
        Paint()
          ..color = const Color(0xFFFBBF24)
          ..strokeWidth = w * 0.025,
      );
    } else if (!isFem && clothingPack == CulturalClothingPack.maithili) {
      final paag = Path()
        ..moveTo(cx - w * 0.21, topY + h * 0.06)
        ..quadraticBezierTo(cx - w * 0.18, topY - h * 0.10, cx, topY - h * 0.06)
        ..quadraticBezierTo(cx + w * 0.18, topY - h * 0.12, cx + w * 0.21, topY + h * 0.06)
        ..close();
      canvas.drawPath(paag, Paint()..color = const Color(0xFFDC2626));
      canvas.drawLine(
        Offset(cx - w * 0.18, topY + h * 0.03),
        Offset(cx + w * 0.18, topY + h * 0.03),
        Paint()
          ..color = const Color(0xFFFDE047)
          ..strokeWidth = w * 0.028,
      );
    } else if (isFem && clothingPack == CulturalClothingPack.limbu) {
      canvas.drawCircle(
        Offset(cx, topY + h * 0.04),
        w * 0.048,
        Paint()..color = const Color(0xFFF59E0B),
      );
    }
  }

  void _paintMoodAccents(Canvas canvas, double w, double h) {
    if (mood == MascotMood.happy ||
        mood == MascotMood.celebrating ||
        mood == MascotMood.excited) {
      _drawSparkle(canvas, Offset(w * 0.16, h * 0.20), w * 0.055);
      _drawSparkle(canvas, Offset(w * 0.84, h * 0.18), w * 0.048);
    } else if (mood == MascotMood.thinking) {
      final dotPaint = Paint()
        ..color = character.accentColor.withValues(alpha: 0.85);
      canvas.drawCircle(Offset(w * 0.82, h * 0.28), w * 0.026, dotPaint);
      canvas.drawCircle(Offset(w * 0.89, h * 0.19), w * 0.040, dotPaint);
    } else if (mood == MascotMood.listening || mood == MascotMood.speaking) {
      final wavePaint = Paint()
        ..color = character.accentColor.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.022
        ..strokeCap = StrokeCap.round;
      final r = w * (0.06 + 0.03 * animValue);
      canvas.drawArc(
        Rect.fromCircle(center: Offset(w * 0.84, h * 0.44), radius: r),
        -0.7,
        1.4,
        false,
        wavePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LilonHumanMascotPainter oldDelegate) =>
      oldDelegate.character != character ||
      oldDelegate.mood != mood ||
      oldDelegate.clothingPack != clothingPack ||
      oldDelegate.animValue != animValue;
}
