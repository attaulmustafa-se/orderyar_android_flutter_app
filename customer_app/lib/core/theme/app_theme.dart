import 'package:flutter/material.dart';

/// Material 3 theme faithfully matching the Google Stitch "Orderyar Bistro" design system.
///
/// Palette:
/// - Light: Warm Cream `#F7F1E9` ground, crisp White `#FFFFFF` cards, Burgundy `#681C32` CTAs,
///   Blush `#F2DFDF` soft containers, Crimson `#A8324A` prices, Gold `#E8B85D` discount badges.
/// - Dark: Evening Dining `#1A1518` ground, `#251E22` cards, `#F2B8C6` rose accents, `#681C32` CTAs.
class AppTheme {
  const AppTheme._();

  // Stitch Light Tokens
  static const Color cream = Color(0xFFF7F1E9);
  static const Color surface = Colors.white;
  static const Color sandBorder = Color(0xFFE3DAD0);
  static const Color sandSoft = Color(0xFFF2DFDF); // Stitch Blush secondary
  static const Color espresso = Color(0xFF252329); // Stitch Heading Ink
  static const Color muted = Color(0xFF5A555E); // Stitch On-Surface Variant
  static const Color saffron = Color(0xFF681C32); // Stitch Burgundy CTA primary
  static const Color saffronDark = Color(0xFF4D1223);
  static const Color saffronSoft = Color(0xFFF2DFDF); // Stitch Blush container
  static const Color crimsonPrice = Color(0xFFA8324A); // Stitch Crimson price text
  static const Color herb = Color(0xFF2E6F4E); // Stitch Herb Green
  static const Color herbSoft = Color(0xFFC0FFD7); // Stitch Mint In-Stock pill
  static const Color amberWarm = Color(0xFFE8B85D); // Stitch Discount Gold
  static const Color amberSoft = Color(0xFFFDF2DA);
  static const Color goldAccent = Color(0xFFE8B85D);

  // Stitch Evening Dark Mode Tokens
  static const Color darkBg = Color(0xFF1A1518);
  static const Color darkSurface = Color(0xFF251E22);
  static const Color darkContainer = Color(0xFF2D2429);
  static const Color darkBorder = Color(0xFF3D3238);
  static const Color darkText = Color(0xFFF7F1E9);
  static const Color darkMuted = Color(0xFFD3C8CD);
  static const Color darkPrimary = Color(0xFFF2B8C6);

  static List<BoxShadow> softShadow(bool isDark) => <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.06),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ];

  static ThemeData get light {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: saffron,
      primary: saffron,
      onPrimary: Colors.white,
      primaryContainer: sandSoft,
      onPrimaryContainer: saffron,
      secondary: crimsonPrice,
      onSecondary: Colors.white,
      secondaryContainer: amberWarm,
      onSecondaryContainer: espresso,
      tertiary: herb,
      onTertiary: Colors.white,
      tertiaryContainer: herbSoft,
      onTertiaryContainer: const Color(0xFF002112),
      surface: surface,
      onSurface: espresso,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: cream,
      appBarTheme: const AppBarTheme(
        backgroundColor: cream,
        foregroundColor: espresso,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: espresso,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: sandBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: Color(0xFF8B848E), fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: sandBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: sandBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: saffron, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Colors.redAccent),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: saffron,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: sandSoft.withValues(alpha: 0.45),
          foregroundColor: saffron,
          side: const BorderSide(color: sandBorder),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const BorderSide(color: saffron, width: 1.2);
          }
          return const BorderSide(color: sandBorder, width: 1);
        }),
        backgroundColor: surface,
        selectedColor: saffron,
        disabledColor: const Color(0xFFEAE3DA),
        checkmarkColor: Colors.white,
        showCheckmark: false,
        labelStyle: WidgetStateTextStyle.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: isSelected ? Colors.white : espresso,
          );
        }),
        secondaryLabelStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return saffron;
            return surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return Colors.white;
            return espresso;
          }),
          side: WidgetStateProperty.all(const BorderSide(color: sandBorder)),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: saffron,
          textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: espresso,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  static ThemeData get dark {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: saffron,
      primary: darkPrimary,
      onPrimary: const Color(0xFF4B0C20),
      primaryContainer: saffron,
      onPrimaryContainer: Colors.white,
      secondary: amberWarm,
      onSecondary: espresso,
      tertiary: const Color(0xFF92D5AD),
      surface: darkSurface,
      onSurface: darkText,
      brightness: Brightness.dark,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: darkBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: darkBg,
        foregroundColor: darkText,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: darkText,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: darkBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: Color(0xFF9D9197), fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: darkPrimary, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: saffron,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: darkPrimary,
          side: const BorderSide(color: darkBorder),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const BorderSide(color: darkPrimary, width: 1.2);
          }
          return const BorderSide(color: darkBorder, width: 1);
        }),
        backgroundColor: darkContainer,
        selectedColor: saffron,
        disabledColor: darkSurface,
        checkmarkColor: Colors.white,
        showCheckmark: false,
        labelStyle: WidgetStateTextStyle.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: isSelected ? Colors.white : darkText,
          );
        }),
        secondaryLabelStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return saffron;
            return darkContainer;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return Colors.white;
            return darkText;
          }),
          side: WidgetStateProperty.all(const BorderSide(color: darkBorder)),
          textStyle: WidgetStateProperty.all(
            const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: darkPrimary,
          textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: darkContainer,
        contentTextStyle: const TextStyle(color: darkText, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
