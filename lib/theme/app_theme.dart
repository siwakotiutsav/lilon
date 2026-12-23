import 'package:material_ui/material_ui.dart';

class AppColors {
  // Duolingo-inspired vibrant palette
  static const Color emerald = Color(0xFF58CC02);
  static const Color emeraldDark = Color(0xFF46A302);
  static const Color emeraldSoft = Color(0xFFD7FFB8);

  static const Color sky = Color(0xFF1CB0F6);
  static const Color skyDark = Color(0xFF1899D6);
  static const Color skySoft = Color(0xFFDDF4FF);

  static const Color gold = Color(0xFFFFC800);
  static const Color goldDark = Color(0xFFE5A400);
  static const Color goldSoft = Color(0xFFFFF5CC);

  static const Color streakOrange = Color(0xFFFF9600);
  static const Color streakOrangeDark = Color(0xFFCC7700);

  static const Color coral = Color(0xFFFF4B4B);
  static const Color coralDark = Color(0xFFEA2B2B);
  static const Color coralSoft = Color(0xFFFFDFE0);

  static const Color purple = Color(0xFFCE82FF);
  static const Color purpleDark = Color(0xFFA568CC);

  static const Color teal = Color(0xFF00CD9C);
  static const Color tealDark = Color(0xFF00A880);

  // Light surfaces
  static const Color lightBg = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFF7F7F7);
  static const Color lightBorder = Color(0xFFE5E5E5);
  static const Color lightText = Color(0xFF3C3C3C);
  static const Color lightSubtext = Color(0xFF777777);

  // Dark surfaces
  static const Color darkBg = Color(0xFF131F24);
  static const Color darkSurface = Color(0xFF1F2D36);
  static const Color darkBorder = Color(0xFF37464F);
  static const Color darkText = Color(0xFFF1F7FB);
  static const Color darkSubtext = Color(0xFFA3B5C0);

  static Color fromHex(String hex) {
    final cleaned = hex.replaceAll('#', '');
    final value = int.tryParse(
          cleaned.length == 6 ? 'FF$cleaned' : cleaned,
          radix: 16,
        ) ??
        0xFF58CC02;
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
      primary: AppColors.emerald,
      onPrimary: Colors.white,
      secondary: AppColors.sky,
      onSecondary: Colors.white,
      tertiary: AppColors.gold,
      error: AppColors.coral,
      onError: Colors.white,
      surface: AppColors.lightBg,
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
        color: AppColors.lightBg,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.lightBorder, width: 2),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightBg,
        foregroundColor: AppColors.lightText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontWeight: FontWeight.w800,
          color: AppColors.lightText,
          letterSpacing: -0.5,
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
        ),
        bodyMedium: TextStyle(
          color: AppColors.lightSubtext,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.lightSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.lightBorder, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.lightBorder, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.sky, width: 2.5),
        ),
      ),
    );
  }

  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      primary: AppColors.emerald,
      onPrimary: Colors.white,
      secondary: AppColors.sky,
      onSecondary: Colors.white,
      tertiary: AppColors.gold,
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
          side: const BorderSide(color: AppColors.darkBorder, width: 2),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBg,
        foregroundColor: AppColors.darkText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontWeight: FontWeight.w800,
          color: AppColors.darkText,
          letterSpacing: -0.5,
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
        ),
        bodyMedium: TextStyle(
          color: AppColors.darkSubtext,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.sky, width: 2.5),
        ),
      ),
    );
  }
}
