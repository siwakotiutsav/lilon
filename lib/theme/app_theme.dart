import 'package:material_ui/material_ui.dart';

class AppColors {
  // Subtle Nepal-inspired multicolor palette (v4.1.0)
  // Restrained crimson & deep Himalayan blue anchors + muted prayer-flag accents
  static const Color nepalCrimson = Color(0xFFDC143C);
  static const Color nepalCrimsonSoft = Color(0xFFC81E45);
  static const Color nepalCrimsonDark = Color(0xFF9F1239);
  static const Color nepalCrimsonTint = Color(0xFFFDECEF);

  static const Color himalayanBlue = Color(0xFF003893);
  static const Color himalayanBlueLight = Color(0xFF4F83E8);
  static const Color himalayanBlueTint = Color(0xFFE8EFFB);

  static const Color marigold = Color(0xFFE59A00);
  static const Color marigoldSoft = Color(0xFFFFF4D6);
  static const Color saffron = Color(0xFFD97706);
  static const Color rhododendron = Color(0xFFB8336A);
  static const Color prayerTeal = Color(0xFF0D9488);

  // Semantic learning feedback & progression palette (harmonized with Nepal accents)
  static const Color emerald = Color(0xFF16A34A);
  static const Color emeraldDark = Color(0xFF15803D);
  static const Color emeraldSoft = Color(0xFFDCFCE7);

  static const Color sky = Color(0xFF0284C7);
  static const Color skyDark = Color(0xFF0369A1);
  static const Color skySoft = Color(0xFFE0F2FE);

  static const Color gold = Color(0xFFE59A00);
  static const Color goldDark = Color(0xFFB47200);
  static const Color goldSoft = Color(0xFFFFF4D6);

  static const Color streakOrange = Color(0xFFD97706);
  static const Color streakOrangeDark = Color(0xFFB45309);

  static const Color coral = Color(0xFFDC2626);
  static const Color coralDark = Color(0xFFB91C1C);
  static const Color coralSoft = Color(0xFFFEE2E2);

  static const Color purple = Color(0xFF9333EA);
  static const Color purpleDark = Color(0xFF7E22CE);

  static const Color teal = Color(0xFF0D9488);
  static const Color tealDark = Color(0xFF0F766E);

  // Clean high-contrast neutral surfaces (crisp Devanagari & Latin readability)
  static const Color lightBg = Color(0xFFFAF9F6);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFF2EFE9);
  static const Color lightBorder = Color(0xFFE4E0D8);
  static const Color lightText = Color(0xFF1F2937);
  static const Color lightSubtext = Color(0xFF5F6B7A);

  // Dark Himalayan night slate surfaces
  static const Color darkBg = Color(0xFF0F172A);
  static const Color darkSurface = Color(0xFF1A2538);
  static const Color darkBorder = Color(0xFF30415C);
  static const Color darkText = Color(0xFFF4F7FB);
  static const Color darkSubtext = Color(0xFFA7B7CB);

  static Color fromHex(String hex) {
    final cleaned = hex.replaceAll('#', '');
    final value = int.tryParse(
          cleaned.length == 6 ? 'FF$cleaned' : cleaned,
          radix: 16,
        ) ??
        0xFFC81E45;
    return Color(value);
  }

  static Color darken(Color color, [double amount = 0.16]) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .toColor();
  }
}

class AppTheme {
  static ThemeData light() {
    const colorScheme = ColorScheme.light(
      primary: AppColors.nepalCrimsonSoft,
      onPrimary: Colors.white,
      primaryContainer: AppColors.nepalCrimsonTint,
      onPrimaryContainer: AppColors.nepalCrimsonDark,
      secondary: AppColors.himalayanBlue,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.himalayanBlueTint,
      onSecondaryContainer: AppColors.himalayanBlue,
      tertiary: AppColors.marigold,
      onTertiary: Colors.white,
      tertiaryContainer: AppColors.marigoldSoft,
      error: AppColors.coral,
      onError: Colors.white,
      surface: AppColors.lightCard,
      onSurface: AppColors.lightText,
      surfaceContainerHighest: AppColors.lightSurface,
      outline: AppColors.lightBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.lightBg,
      cardTheme: CardThemeData(
        color: AppColors.lightCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.lightBorder, width: 1.5),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightBg,
        foregroundColor: AppColors.lightText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.lightCard,
        indicatorColor: AppColors.himalayanBlueTint,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? AppColors.himalayanBlue : AppColors.lightSubtext,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.lightSurface,
        selectedColor: AppColors.himalayanBlueTint,
        side: const BorderSide(color: AppColors.lightBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: const TextStyle(
          color: AppColors.lightText,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.himalayanBlue,
        linearTrackColor: AppColors.lightSurface,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontWeight: FontWeight.w800,
          color: AppColors.lightText,
          letterSpacing: -0.4,
        ),
        titleLarge: TextStyle(
          fontWeight: FontWeight.w800,
          color: AppColors.lightText,
        ),
        titleMedium: TextStyle(
          fontWeight: FontWeight.w700,
          color: AppColors.lightText,
        ),
        bodyLarge: TextStyle(
          fontWeight: FontWeight.w500,
          color: AppColors.lightText,
          height: 1.4,
        ),
        bodyMedium: TextStyle(
          color: AppColors.lightSubtext,
          height: 1.38,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightCard,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.lightBorder, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.lightBorder, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.himalayanBlue, width: 2.2),
        ),
      ),
    );
  }

  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      primary: Color(0xFFE54D6C),
      onPrimary: Colors.white,
      primaryContainer: Color(0xFF4A1926),
      onPrimaryContainer: Color(0xFFFFD9E0),
      secondary: AppColors.himalayanBlueLight,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFF172C54),
      onSecondaryContainer: Color(0xFFD8E5FF),
      tertiary: AppColors.marigold,
      onTertiary: Color(0xFF1E1400),
      tertiaryContainer: Color(0xFF3E2D08),
      error: AppColors.coral,
      onError: Colors.white,
      surface: AppColors.darkBg,
      onSurface: AppColors.darkText,
      surfaceContainerHighest: AppColors.darkSurface,
      outline: AppColors.darkBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.darkBg,
      cardTheme: CardThemeData(
        color: AppColors.darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.darkBorder, width: 1.5),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBg,
        foregroundColor: AppColors.darkText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.darkSurface,
        indicatorColor: const Color(0xFF1E345E),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected
                ? AppColors.himalayanBlueLight
                : AppColors.darkSubtext,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.darkSurface,
        selectedColor: const Color(0xFF1E345E),
        side: const BorderSide(color: AppColors.darkBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: const TextStyle(
          color: AppColors.darkText,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.himalayanBlueLight,
        linearTrackColor: AppColors.darkBorder,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontWeight: FontWeight.w800,
          color: AppColors.darkText,
          letterSpacing: -0.4,
        ),
        titleLarge: TextStyle(
          fontWeight: FontWeight.w800,
          color: AppColors.darkText,
        ),
        titleMedium: TextStyle(
          fontWeight: FontWeight.w700,
          color: AppColors.darkText,
        ),
        bodyLarge: TextStyle(
          fontWeight: FontWeight.w500,
          color: AppColors.darkText,
          height: 1.4,
        ),
        bodyMedium: TextStyle(
          color: AppColors.darkSubtext,
          height: 1.38,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: AppColors.himalayanBlueLight,
            width: 2.2,
          ),
        ),
      ),
    );
  }
}
