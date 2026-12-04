import 'package:flutter/material.dart';

/// The app's type scale. Screens use context.texts and never set
/// fontSize or fontWeight themselves.
abstract final class AppTextStyles {
  static TextTheme build(TextTheme base, ColorScheme colors) {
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

    return base.copyWith(
      headlineMedium: style(base.headlineMedium,
          size: 24, weight: FontWeight.w800, height: 1.2), // page titles
      titleLarge: style(base.titleLarge,
          size: 20, weight: FontWeight.w800), // app bar, section headings
      titleMedium: style(base.titleMedium,
          size: 17, weight: FontWeight.w700), // card titles
      titleSmall: style(base.titleSmall,
          size: 15, weight: FontWeight.w700), // list item titles
      bodyLarge: style(base.bodyLarge, size: 15, height: 1.4), // descriptions
      bodyMedium: style(base.bodyMedium, size: 14, height: 1.35), // default
      bodySmall: style(base.bodySmall,
          size: 13, color: muted, height: 1.35), // captions, helper text
      labelLarge: style(base.labelLarge,
          size: 16, weight: FontWeight.w700), // buttons
      labelMedium: style(base.labelMedium,
          size: 12, weight: FontWeight.w600), // chips, badges
      labelSmall: style(base.labelSmall,
          size: 11,
          weight: FontWeight.w600,
          color: muted,
          letterSpacing: 0.8), // section labels
    );
  }
}