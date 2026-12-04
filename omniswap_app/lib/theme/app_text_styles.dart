import 'package:flutter/material.dart';

/// The app's type scale. Screens use context.texts and never set
/// fontSize or fontWeight themselves.
abstract final class AppTextStyles {
  static TextTheme build(TextTheme base, ColorScheme colors) {
    // Colour every style first, including the ones overridden below and the
    // ones not overridden at all (displays, headlines such as the dialog
    // title). Without this, unoverridden styles keep the light default.
    final themed = base.apply(
      bodyColor: colors.onSurface,
      displayColor: colors.onSurface,
    );

    TextStyle style(
        TextStyle? from, {
          required double size,
          FontWeight weight = FontWeight.w400,
          Color? color,
          double? height,
          double? letterSpacing,
        }) {
      return (from ?? const TextStyle()).copyWith(
        fontSize: size,
        fontWeight: weight,
        color: color ?? colors.onSurface,
        height: height,
        letterSpacing: letterSpacing,
      );
    }

    final muted = colors.onSurfaceVariant;

    return themed.copyWith(
      displayLarge: style(themed.displayLarge, size: 32, weight: FontWeight.w800),
      displayMedium: style(themed.displayMedium, size: 28, weight: FontWeight.w800),
      displaySmall: style(themed.displaySmall, size: 24, weight: FontWeight.w800),
      headlineLarge: style(themed.headlineLarge, size: 26, weight: FontWeight.w800),
      headlineMedium: style(themed.headlineMedium,
          size: 24, weight: FontWeight.w800, height: 1.2), // page titles
      headlineSmall: style(themed.headlineSmall,
          size: 22, weight: FontWeight.w800, height: 1.2), // dialog titles
      titleLarge: style(themed.titleLarge,
          size: 20, weight: FontWeight.w800), // app bar, section headings
      titleMedium: style(themed.titleMedium,
          size: 17, weight: FontWeight.w700), // card titles
      titleSmall: style(themed.titleSmall,
          size: 15, weight: FontWeight.w700), // list item titles
      bodyLarge: style(themed.bodyLarge, size: 15, height: 1.4), // descriptions
      bodyMedium: style(themed.bodyMedium, size: 14, height: 1.35), // default
      bodySmall: style(themed.bodySmall,
          size: 13, color: muted, height: 1.35), // captions, helper text
      labelLarge: style(themed.labelLarge,
          size: 16, weight: FontWeight.w700), // buttons
      labelMedium: style(themed.labelMedium,
          size: 12, weight: FontWeight.w600), // chips, badges
      labelSmall: style(themed.labelSmall,
          size: 11,
          weight: FontWeight.w600,
          color: muted,
          letterSpacing: 0.8), // section labels
    );
  }
}