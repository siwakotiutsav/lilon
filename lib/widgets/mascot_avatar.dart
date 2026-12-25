import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/language_models.dart';

/// Four recurring original fictional human companions of LILON
/// (Learn Indigenous Languages of Nepal):
/// 1. Adult male (Bikram)
/// 2. Adult female (Sita)
/// 3. Young boy (Aarav)
/// 4. Young girl (Maya)
///
/// Base facial identity stays consistent across the entire app while modular
/// cultural clothing adapts cleanly to the active learning language/dialect.
enum CharacterType {
  adultMale(
    id: 'adult_male',
    name: 'Bikram',
    tagline: 'Warm Guide',
    isFemale: false,
    isChild: false,
    accentColor: Color(0xFF0EA5E9),
  ),
  adultFemale(
    id: 'adult_female',
    name: 'Sita',
    tagline: 'Kind Mentor',
    isFemale: true,
    isChild: false,
    accentColor: Color(0xFF10B981),
  ),
  boy(
    id: 'boy',
    name: 'Aarav',
    tagline: 'Curious Learner',
    isFemale: false,
    isChild: true,
    accentColor: Color(0xFFF59E0B),
  ),
  girl(
    id: 'girl',
    name: 'Maya',
    tagline: 'Bright Explorer',
    isFemale: true,
    isChild: true,
    accentColor: Color(0xFF8B5CF6),
  );

  final String id;
  final String name;
  final String tagline;
  final bool isFemale;
  final bool isChild;
  final Color accentColor;

  const CharacterType({
    required this.id,
    required this.name,
    required this.tagline,
    required this.isFemale,
    required this.isChild,
    required this.accentColor,
  });

  /// Maps both LILON IDs and legacy v2.x avatar IDs cleanly so existing
  /// user profiles never break on upgrade.
  static CharacterType fromId(String id) {
    for (final c in values) {
      if (c.id == id) return c;
    }
    switch (id) {
      case 'toucan':
        return CharacterType.adultFemale;
      case 'owl':
        return CharacterType.adultMale;
      case 'llama':
      case 'fox':
        return CharacterType.boy;
      case 'cat':
        return CharacterType.girl;
      default:
        return CharacterType.adultFemale;
    }
  }
}

/// Expressive animation states tied naturally to lesson & speaking events.
enum MascotMood {
  neutral,
  idle,
  happy,
  thinking,
  speaking,
  listening,
  encouraging,
  celebrating,
}

/// Reusable, lightweight animated vector LILON mascot widget combining:
/// 1. Consistent base character identity (Bikram, Sita, Aarav, or Maya)
/// 2. Modular verified cultural clothing layer ([clothingPack])
/// 3. Smooth reactive expressions ([mood])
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
        return const Duration(milliseconds: 2100);
      case MascotMood.thinking:
      case MascotMood.listening:
        return const Duration(milliseconds: 1450);
      case MascotMood.speaking:
        return const Duration(milliseconds: 620);
      case MascotMood.happy:
        return const Duration(milliseconds: 760);
      case MascotMood.encouraging:
        return const Duration(milliseconds: 1650);
      case MascotMood.celebrating:
        return const Duration(milliseconds: 640);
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
            dy = -2.2 * wave;
            scaleX = 1.0 + 0.012 * wave;
            scaleY = 1.0 - 0.008 * wave;
            break;
          case MascotMood.thinking:
            dy = -1.5 * wave;
            tilt = -0.06 + 0.03 * wave;
            break;
          case MascotMood.listening:
            dy = -1.8 * wave;
            tilt = 0.05 * wave;
            scaleX = 1.0 + 0.02 * wave;
            break;
          case MascotMood.speaking:
            dy = -2.8 * wave;
            scaleY = 1.0 + 0.025 * wave;
            break;
          case MascotMood.happy:
            dy = -6.5 * wave;
            scaleY = 1.0 + 0.04 * wave;
            scaleX = 1.0 - 0.02 * wave;
            tilt = 0.03 * math.sin(t * math.pi * 2);
            break;
          case MascotMood.encouraging:
            dy = -1.2 * wave;
            tilt = -0.055 + 0.025 * wave;
            break;
          case MascotMood.celebrating:
            dy = -8.5 * wave;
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
                  painter: _LilonHumanMascotPainter(
                    character: widget.character,
                    mood: widget.mood,
                    clothingPack: widget.clothingPack,
                    animValue: t,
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

    // 1. Soft circular badge backdrop (subtle warm Himalayan tint)
    final bgColor = character.accentColor.withValues(alpha: 0.13);
    canvas.drawCircle(
      Offset(cx, h * 0.52),
      w * 0.45,
      Paint()..color = bgColor,
    );

    // Clip gracefully inside circular portrait medallion for crisp edges
    final clipPath = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, h * 0.52), radius: w * 0.46));
    canvas.save();
    canvas.clipPath(clipPath);

    // 2. Back Hair layer (for adult female & girl)
    _paintBackHair(canvas, w, h, cx);

    // 3. Modular Cultural Clothing Torso & Shoulders layer
    _paintCulturalClothingBody(canvas, w, h, cx);

    // 4. Neck & Base Character Head / Facial Identity
    _paintHeadAndFace(canvas, w, h, cx);

    // 5. Front Hair layer
    _paintFrontHair(canvas, w, h, cx);

    // 6. Modular Cultural Headwear / Accessories layer (only verified items)
    _paintCulturalHeadwear(canvas, w, h, cx);

    canvas.restore();

    // Subtle crisp portrait ring
    canvas.drawCircle(
      Offset(cx, h * 0.52),
      w * 0.455,
      Paint()
        ..color = character.accentColor.withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025,
    );

    // 7. Mood-reactive floating accents (sparkles / listening waves / thought dots)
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
    }
  }

  void _paintBackHair(Canvas canvas, double w, double h, double cx) {
    final hairPaint = Paint()..color = _hairColor;
    if (character == CharacterType.adultFemale) {
      // Soft shoulder-length dark hair with traditional low bun behind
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
      // Twin neat braids/pigtails with colorful ties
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

    // Base tunic/blouse/shirt color per verified clothing pack
    Color baseGarment;
    Color accentGarment;
    switch (clothingPack) {
      case CulturalClothingPack.neutral:
        baseGarment = character.accentColor;
        accentGarment = Colors.white.withValues(alpha: 0.85);
        break;
      case CulturalClothingPack.newar:
        // Haku Patasi (black with crimson kaacha border) & red Cholo; Tapalan dark vest
        baseGarment = isFem ? const Color(0xFFB91C1C) : const Color(0xFFF3F4F6);
        accentGarment = const Color(0xFF18181B);
        break;
      case CulturalClothingPack.tamang:
        // Cholo + Syama striped apron / Hangpa shawl; Bhangra cross-wrap
        baseGarment = isFem ? const Color(0xFFBE185D) : const Color(0xFF1E293B);
        accentGarment = const Color(0xFFF59E0B);
        break;
      case CulturalClothingPack.gurung:
        // Chaubandi Cholo + diagonal Ghalek shawl; Bhangra cross-wrap over Bhoto
        baseGarment = isFem ? const Color(0xFF991B1B) : const Color(0xFFF8FAFC);
        accentGarment = const Color(0xFFD97706);
        break;
      case CulturalClothingPack.magar:
        // Gunyo Cholo + Ghalek + Patuka; Bhangra over dark vest & Bhoto
        baseGarment = isFem ? const Color(0xFFDC2626) : const Color(0xFF334155);
        accentGarment = const Color(0xFF047857);
        break;
      case CulturalClothingPack.limbu:
        // Dhaka-trimmed Mekhli & Phai sash; Taga tunic
        baseGarment = isFem ? const Color(0xFF1E3A8A) : const Color(0xFF1F2937);
        accentGarment = const Color(0xFFDC2626);
        break;
      case CulturalClothingPack.maithili:
        // Maithili sari with crimson-gold border; ivory Kurta
        baseGarment = isFem ? const Color(0xFFF59E0B) : const Color(0xFFFEF3C7);
        accentGarment = const Color(0xFFB91C1C);
        break;
      case CulturalClothingPack.tharuDangaura:
        // Embroidered Choliya & Lehenga; white Kurta/Dhoti
        baseGarment = isFem ? const Color(0xFF1D4ED8) : const Color(0xFFF8FAFC);
        accentGarment = const Color(0xFFEF4444);
        break;
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.24)),
      Paint()..color = baseGarment,
    );

    // Draw authentic garment details per verified clothing pack
    switch (clothingPack) {
      case CulturalClothingPack.neutral:
        // Clean collar trim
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
          // Iconic Haku Patasi black wrap with crimson kaacha border draped across shoulder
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
          // Traditional dark waistcoat over white Tapalan tunic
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
          // Horizontal colorful Syama / Pangden stripes + silver coin medallion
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
          // Traditional necklace accent
          canvas.drawCircle(
            Offset(cx, h * 0.74),
            w * 0.035,
            Paint()..color = const Color(0xFFFCD34D),
          );
        } else {
          // Traditional Bhangra cream cross-body wrap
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
          // Signature Ghalek diagonal shawl across one shoulder with gold trim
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
          // Traditional Gurung/Magar white Bhangra cross-chest wrap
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
        // Geometric Dhaka woven panel & crimson Phai sash
        canvas.drawRect(
          Rect.fromLTWH(cx - w * 0.14, h * 0.71, w * 0.28, h * 0.26),
          Paint()..color = const Color(0xFFDC2626),
        );
        // Subtle diamond Dhaka motif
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
          // Maithili sari pallu with crimson & gold border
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
          // Kurta placket trim + saffron shawl accent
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
          // Embroidered Choliya geometric trim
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

    // Neck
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

    // Ears
    final headR = character.isChild ? w * 0.235 : w * 0.225;
    final headCy = character.isChild ? h * 0.45 : h * 0.44;
    canvas.drawCircle(Offset(cx - headR, headCy + h * 0.02), w * 0.048, skinPaint);
    canvas.drawCircle(Offset(cx + headR, headCy + h * 0.02), w * 0.048, skinPaint);

    // Head oval
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, headCy),
        width: headR * 2.02,
        height: headR * 2.15,
      ),
      skinPaint,
    );

    // Soft blush cheeks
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

    // Subtle red tika for adult female when wearing traditional Nepal packs
    if (character == CharacterType.adultFemale &&
        clothingPack != CulturalClothingPack.neutral) {
      canvas.drawCircle(
        Offset(cx, headCy - h * 0.075),
        w * 0.020,
        Paint()..color = const Color(0xFFDC2626),
      );
    }

    // Eyes & Eyebrows
    final eyeY = headCy + h * 0.005;
    final eyeDx = w * 0.088;
    final eyePaint = Paint()..color = const Color(0xFF1F2937);
    final browPaint = Paint()
      ..color = _hairColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.024
      ..strokeCap = StrokeCap.round;

    if (mood == MascotMood.happy || mood == MascotMood.celebrating) {
      // Joyful curved laughing eyes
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
      // Warm eye highlights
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

    // Eyebrows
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

    // Subtle friendly moustache for Bikram (Adult Male) so silhouettes are distinct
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

    // Mouth per mood
    final mouthY = headCy + h * 0.108;
    final mouthPaint = Paint()
      ..color = const Color(0xFF7C2D12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.026
      ..strokeCap = StrokeCap.round;

    switch (mood) {
      case MascotMood.happy:
      case MascotMood.celebrating:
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
      // Neat parted fringe for Sita & Maya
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
      // Bhadgaunle black topi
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
      // Woven Dhaka / hill topi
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
      // Iconic ceremonial Mithila Paag headgear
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
      // Golden Samyangfung sun-motif crest
      canvas.drawCircle(
        Offset(cx, topY + h * 0.04),
        w * 0.048,
        Paint()..color = const Color(0xFFF59E0B),
      );
    }
  }

  void _paintMoodAccents(Canvas canvas, double w, double h) {
    if (mood == MascotMood.happy || mood == MascotMood.celebrating) {
      final spark = Paint()..color = const Color(0xFFFBBF24);
      _drawStar(canvas, Offset(w * 0.16, h * 0.20), w * 0.055, spark);
      _drawStar(canvas, Offset(w * 0.84, h * 0.18), w * 0.048, spark);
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

  void _drawStar(Canvas canvas, Offset center, double r, Paint paint) {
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

  @override
  bool shouldRepaint(covariant _LilonHumanMascotPainter oldDelegate) =>
      oldDelegate.character != character ||
      oldDelegate.mood != mood ||
      oldDelegate.clothingPack != clothingPack ||
      oldDelegate.animValue != animValue;
}
