import 'package:flutter/material.dart';

/// Raw colour values. This is the only place colours are defined.
/// Screens never import this file; they read the theme instead.
abstract final class AppColors {
  // Brand
  static const Color blue = Color(0xFF0A27C8);
  static const Color blueTint = Color(0xFFE6E9F9);
  static const Color blueSoft = Color(0xFF8AA0EE);
  static const Color yellow = Color(0xFFFCF300);
  static const Color yellowSoft = Color(0xFFFFF7B3);
  static const Color gold = Color(0xFFF2C94C);

  // Hero gradient (header on Welcome, Home and Profile).
  // Deep navy at the top, cobalt at the bottom. Darker than the brand blue,
  // so the yellow logo mark and the white text stand out.
  static const Color heroStart = Color(0xFF0A1450);
  static const Color heroEnd = Color(0xFF1F3FD8);
  static const Color darkHeroStart = Color(0xFF121A3B);
  static const Color darkHeroEnd = Color(0xFF243A9A);

  // Neutrals (light)
  static const Color white = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF141B2D);
  static const Color inkMuted = Color(0xFF6B7385);
  static const Color background = Color(0xFFF4F6FA);
  static const Color surfaceMuted = Color(0xFFF1F3F7);
  static const Color chip = Color(0xFFE3EAF3);
  static const Color outline = Color(0xFFD5DBE5);
  static const Color divider = Color(0xFFE6EAF1);

  // Feedback (light)
  static const Color danger = Color(0xFFC62828);
  static const Color dangerContainer = Color(0xFFFDECEA);
  static const Color success = Color(0xFF1E7A46);
  static const Color successContainer = Color(0xFFD9F2E3);

  // Snack bars: dark in light mode, raised in dark mode, so they never
  // blend into the page or the blue header.
  static const Color snack = Color(0xFF1B2238);
  static const Color darkSnack = Color(0xFF2B3550);

  // Dark theme
  static const Color darkBackground = Color(0xFF0F1420);
  static const Color darkSurface = Color(0xFF171E2D);
  static const Color darkSurfaceHigh = Color(0xFF1F2739);
  static const Color darkChip = Color(0xFF263048);
  static const Color darkOutline = Color(0xFF3A4660);
  static const Color darkDivider = Color(0xFF2A3347);
  static const Color darkInk = Color(0xFFE9EDF5);
  static const Color darkInkMuted = Color(0xFF9BA5BA);
  static const Color darkPrimary = Color(0xFF6A88FA);
  static const Color darkPrimaryContainer = Color(0xFF1E2D66);
  static const Color darkYellowContainer = Color(0xFF3F3A0C);
  static const Color darkDanger = Color(0xFFFF8A80);
  static const Color darkDangerContainer = Color(0xFF4D1F22);
  static const Color darkSuccess = Color(0xFF7BD9A3);
  static const Color darkSuccessContainer = Color(0xFF1B3D2C);
}
