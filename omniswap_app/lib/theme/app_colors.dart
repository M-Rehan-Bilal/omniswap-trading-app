import 'package:flutter/material.dart';

/// Single source of truth for colours.
/// Screens never write a Color(0x...) literal. They read tokens from here,
/// or through the theme (context.colors / context.texts).
abstract final class AppColors {
  // Brand (Summer Sky palette)
  static const Color primary = Color(0xFF0A27C8);
  static const Color accent = Color(0xFFFCF300);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onPrimaryMuted = Color(0xD9FFFFFF);

  // Brand tints
  static const Color primaryTint = Color(0xFFE6E9F9);
  static const Color primaryDisabled = Color(0xFFA9B3ED);
  static const Color accentSoft = Color(0xFFFFF7B3);

  // Neutrals
  static const Color ink = Color(0xFF141B2D);
  static const Color muted = Color(0xFF6B7385);
  static const Color mutedLight = Color(0xFF9AA3B2);
  static const Color border = Color(0xFFD5DBE5);
  static const Color divider = Color(0xFFE6EAF1);
  static const Color background = Color(0xFFF4F6FA);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1F3F7);
  static const Color shadow = Color(0x140A27C8);

  // Feedback
  static const Color error = Color(0xFFC62828);
  static const Color success = Color(0xFF1E7A46);
  static const Color successSoft = Color(0xFFD9F2E3);
}