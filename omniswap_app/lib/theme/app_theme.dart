import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Corner radii used across the app.
abstract final class AppRadius {
  static const double field = 14;
  static const double button = 16;
  static const double card = 20;
  static const double chip = 20;
  static const double hero = 28;
}

/// Spacing scale. Use these instead of raw numbers in screens.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class AppShadows {
  static const List<BoxShadow> card = [
    BoxShadow(color: AppColors.shadow, blurRadius: 16, offset: Offset(0, 6)),
  ];

  static const List<BoxShadow> bar = [
    BoxShadow(color: AppColors.shadow, blurRadius: 16, offset: Offset(0, -4)),
  ];
}

abstract final class AppTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      primaryContainer: AppColors.primaryTint,
      onPrimaryContainer: AppColors.primary,
      secondary: AppColors.accent,
      onSecondary: AppColors.ink,
      secondaryContainer: AppColors.accentSoft,
      onSecondaryContainer: AppColors.ink,
      error: AppColors.error,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.muted,
      outline: AppColors.border,
      outlineVariant: AppColors.divider,
    );

    OutlineInputBorder outline(Color color, {double width = 1}) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.onPrimary,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          disabledBackgroundColor: AppColors.primaryDisabled,
          disabledForegroundColor: AppColors.onPrimary,
          elevation: 0,
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary, width: 1.5),
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(6),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.button),
            ),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.primary,
        contentTextStyle: const TextStyle(color: AppColors.onPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        labelStyle: const TextStyle(color: AppColors.muted),
        floatingLabelStyle: const TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w600,
        ),
        hintStyle: const TextStyle(color: AppColors.mutedLight),
        helperStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
        counterStyle: const TextStyle(color: AppColors.muted, fontSize: 12),
        errorStyle: const TextStyle(color: AppColors.error, fontSize: 12),
        border: outline(AppColors.border),
        enabledBorder: outline(AppColors.border),
        disabledBorder: outline(AppColors.divider),
        focusedBorder: outline(AppColors.primary, width: 2),
        errorBorder: outline(AppColors.error),
        focusedErrorBorder: outline(AppColors.error, width: 2),
      ),
    );
  }
}

/// Short access to the theme: `context.colors.primary`, `context.texts.caption`.
extension AppThemeContext on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get texts => Theme.of(this).textTheme;
}

/// Named text styles built on the theme's text scale.
extension AppTextStyles on TextTheme {
  TextStyle get pageTitle => (headlineSmall ?? const TextStyle()).copyWith(
    fontWeight: FontWeight.w800,
    color: AppColors.ink,
  );

  TextStyle get sectionTitle => (titleMedium ?? const TextStyle()).copyWith(
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );

  TextStyle get bodyStrong => (bodyLarge ?? const TextStyle()).copyWith(
    fontWeight: FontWeight.w600,
    color: AppColors.ink,
  );

  TextStyle get caption => (bodyMedium ?? const TextStyle()).copyWith(
    color: AppColors.muted,
  );

  TextStyle get dialCode => (bodyLarge ?? const TextStyle()).copyWith(
    fontWeight: FontWeight.w700,
    color: AppColors.primary,
  );

  TextStyle get heroTitle => (headlineMedium ?? const TextStyle()).copyWith(
    fontWeight: FontWeight.w800,
    color: AppColors.onPrimary,
  );

  TextStyle get heroSubtitle => (bodyMedium ?? const TextStyle()).copyWith(
    color: AppColors.onPrimaryMuted,
  );
}