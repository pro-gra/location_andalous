import 'package:flutter/material.dart';

/// A restrained premium palette: warm cream and limestone, deep forest green
/// and muted brass. Orange accents and near-black blocks are intentionally
/// avoided.
abstract final class AppColors {
  // --- Original tokens (used across the booking, bookings and admin pages) ---
  static const ink = Color(0xFF172521);
  static const navy = Color(0xFF173C35);
  static const gold = Color(0xFFB58A4A);
  static const goldLight = Color(0xFFD4B77D);
  static const canvas = Color(0xFFF6F4EF);
  static const surface = Color(0xFFFFFFFF);
  static const muted = Color(0xFF718079);
  static const border = Color(0xFFE6E8E2);
  static const green = Color(0xFF245B4B);
  static const paleGreen = Color(0xFFEAF1EC);

  // --- Homepage identity tokens ---
  /// Lightest warm background (navigation, alternating sections).
  static const cream = Color(0xFFFBF8F1);

  /// Warm limestone used for alternating sections and image backdrops.
  static const stone = Color(0xFFEFE9DC);

  /// Slightly deeper limestone for gradients and image backdrops.
  static const stoneDeep = Color(0xFFE2D9C6);

  /// Deep forest green used for hero, call-to-action bands and the footer.
  static const forest = Color(0xFF1B4A3D);
  static const forestDeep = Color(0xFF0F2B24);

  /// Muted brass accent: eyebrows, rules, icons. Never used as a fill for
  /// large areas.
  static const brass = Color(0xFFB58A4A);
  static const brassDeep = Color(0xFF8A6735);
  static const brassSoft = Color(0xFFF1E8D3);

  /// Thin warm divider lines.
  static const hairline = Color(0xFFE3DCCC);
}

/// Letter-spacing breaks the joining of Arabic letters, so it is dropped in
/// right-to-left layouts (the homepage is RTL only when Arabic is selected).
double tracking(BuildContext context, double value) =>
    Directionality.of(context) == TextDirection.rtl ? 0 : value;

abstract final class AppTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.green,
      brightness: Brightness.light,
      surface: AppColors.surface,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme.copyWith(
        primary: AppColors.green,
        secondary: AppColors.gold,
        surface: AppColors.surface,
      ),
      scaffoldBackgroundColor: AppColors.canvas,
      fontFamily: 'Arial',
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.canvas,
        foregroundColor: AppColors.ink,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.green, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.green,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
