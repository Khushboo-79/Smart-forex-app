import 'package:flutter/material.dart';
import 'sf_colors.dart';

/// Typography and dark-only Material 3 theme for Smart Forex.
abstract final class SFTypography {
  static const String fontFamily = 'Inter';
  static const List<FontFeature> tabularNums = [FontFeature.tabularFigures()];

  static TextStyle eyebrow({Color color = SFColors.accentCyan}) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.2,
        color: color,
      );

  static TextStyle h1() => const TextStyle(
        fontFamily: fontFamily,
        fontSize: 30,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.1,
        height: 1.1,
        color: SFColors.ink,
      );

  static TextStyle h2() => const TextStyle(
        fontFamily: fontFamily,
        fontSize: 21,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        height: 1.2,
        color: SFColors.ink,
      );

  static TextStyle h3() => const TextStyle(
        fontFamily: fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
        height: 1.3,
        color: SFColors.ink,
      );

  static TextStyle body({Color color = SFColors.inkSecondary}) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: color,
      );

  static TextStyle caption({Color color = SFColors.muted}) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.35,
        color: color,
      );

  static TextStyle numeric({
    double size = 14,
    FontWeight weight = FontWeight.w600,
    Color color = SFColors.ink,
  }) =>
      TextStyle(
        fontFamily: fontFamily,
        fontSize: size,
        fontWeight: weight,
        color: color,
        fontFeatures: tabularNums,
      );

  static ThemeData darkTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: SFColors.bg,
      textTheme: base.textTheme.apply(fontFamily: 'Inter'),
      primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Inter'),
      colorScheme: const ColorScheme.dark(
        primary: SFColors.accent,
        secondary: SFColors.accentCyan,
        surface: SFColors.surface,
        error: SFColors.critical,
        onPrimary: Colors.white,
        onSecondary: SFColors.bg,
        onSurface: SFColors.ink,
      ),
      dividerColor: SFColors.hairline,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: SFColors.ink,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: SFColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: SFColors.glassBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF0C0F17),
        hintStyle: const TextStyle(color: SFColors.muted, fontSize: 14),
        labelStyle: const TextStyle(color: SFColors.inkSecondary, fontSize: 13),
        floatingLabelStyle: const TextStyle(
          color: SFColors.accentCyan,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0x26FFFFFF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0x26FFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: SFColors.accent, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: SFColors.critical),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: SFColors.surfaceElevated,
        contentTextStyle: const TextStyle(color: SFColors.ink, fontSize: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: SFColors.glassBorder),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
