import 'package:flutter/material.dart';

/// Core high-contrast color tokens for EarnWell (Dark-first with Light support).
abstract final class EarnWellColors {
  static const Color darkBg = Color(0xFF09090B);
  static const Color darkSurface = Color(0xFF111827);
  static const Color darkSurfaceElevated = Color(0xFF0F172A);
  static const Color darkBorder = Color(0xFF27272A);
  static const Color darkTextPrimary = Color(0xFFFAFAFA);
  static const Color darkTextSecondary = Color(0xFFA1A1AA);

  static const Color lightBg = Color(0xFFF8FAFC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF475569);

  static const Color emerald = Color(0xFF10B981);
  static const Color amber = Color(0xFFF59E0B);
  static const Color rose = Color(0xFFF43F5E);
  static const Color indigo = Color(0xFF6366F1);
}

/// Material 3 theme definitions and typography helpers for EarnWell.
abstract final class EarnWellTheme {
  /// Returns a copy of [base] configured with tabular lining figures
  /// so currency columns align cleanly without layout jitter.
  static TextStyle tabularStyle(TextStyle base) {
    return base.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  /// High-contrast dark theme (default across EarnWell).
  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      primary: EarnWellColors.emerald,
      onPrimary: Color(0xFF042F2E),
      secondary: EarnWellColors.indigo,
      onSecondary: Colors.white,
      error: EarnWellColors.rose,
      onError: Colors.white,
      surface: EarnWellColors.darkSurface,
      onSurface: EarnWellColors.darkTextPrimary,
      onSurfaceVariant: EarnWellColors.darkTextSecondary,
      outline: EarnWellColors.darkBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: EarnWellColors.darkBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: EarnWellColors.darkBg,
        foregroundColor: EarnWellColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: EarnWellColors.darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: EarnWellColors.darkBorder, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: EarnWellColors.darkSurfaceElevated,
        indicatorColor: EarnWellColors.emerald.withAlpha(36),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected
                ? EarnWellColors.emerald
                : EarnWellColors.darkTextSecondary,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected
                ? EarnWellColors.darkTextPrimary
                : EarnWellColors.darkTextSecondary,
          );
        }),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: EarnWellColors.darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: EarnWellColors.darkSurfaceElevated,
        contentTextStyle: const TextStyle(
          color: EarnWellColors.darkTextPrimary,
          fontSize: 14,
        ),
        actionTextColor: EarnWellColors.emerald,
        closeIconColor: EarnWellColors.darkTextSecondary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: EarnWellColors.darkBorder),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: EarnWellColors.darkBorder,
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: EarnWellColors.darkSurfaceElevated,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: EarnWellColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: EarnWellColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: EarnWellColors.emerald, width: 1.5),
        ),
      ),
    );
  }

  /// Optional high-clarity light theme.
  static ThemeData light() {
    const colorScheme = ColorScheme.light(
      primary: EarnWellColors.emerald,
      onPrimary: Colors.white,
      secondary: EarnWellColors.indigo,
      onSecondary: Colors.white,
      error: EarnWellColors.rose,
      onError: Colors.white,
      surface: EarnWellColors.lightSurface,
      onSurface: EarnWellColors.lightTextPrimary,
      onSurfaceVariant: EarnWellColors.lightTextSecondary,
      outline: EarnWellColors.lightBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: EarnWellColors.lightBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: EarnWellColors.lightBg,
        foregroundColor: EarnWellColors.lightTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: EarnWellColors.lightSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: EarnWellColors.lightBorder, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: EarnWellColors.lightSurface,
        indicatorColor: EarnWellColors.emerald.withAlpha(32),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected
                ? EarnWellColors.emerald
                : EarnWellColors.lightTextSecondary,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected
                ? EarnWellColors.lightTextPrimary
                : EarnWellColors.lightTextSecondary,
          );
        }),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: EarnWellColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: EarnWellColors.lightTextPrimary,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 14,
        ),
        actionTextColor: EarnWellColors.emerald,
        closeIconColor: const Color(0xFFCBD5E1),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: EarnWellColors.lightBorder,
        thickness: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: EarnWellColors.lightSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: EarnWellColors.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: EarnWellColors.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: EarnWellColors.emerald, width: 1.5),
        ),
      ),
    );
  }
}
