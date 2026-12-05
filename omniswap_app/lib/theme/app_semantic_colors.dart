import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Custom roles that ColorScheme does not cover. Read them with
/// context.semantic.success, never with a hex value.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.success,
    required this.successContainer,
    required this.photoPlaceholderStart,
    required this.photoPlaceholderEnd,
    required this.photoPlaceholderIcon,
    required this.onMedia,
    required this.heroStart,
    required this.heroEnd,
  });

  static const AppSemanticColors light = AppSemanticColors(
    success: AppColors.success,
    successContainer: AppColors.successContainer,
    photoPlaceholderStart: AppColors.blueSoft,
    photoPlaceholderEnd: AppColors.gold,
    photoPlaceholderIcon: AppColors.ink,
    onMedia: AppColors.white,
    heroStart: AppColors.heroStart,
    heroEnd: AppColors.heroEnd,
  );

  static const AppSemanticColors dark = AppSemanticColors(
    success: AppColors.darkSuccess,
    successContainer: AppColors.darkSuccessContainer,
    // Placeholders stay bright in both modes, so the dark icon reads on them.
    photoPlaceholderStart: AppColors.blueSoft,
    photoPlaceholderEnd: AppColors.gold,
    photoPlaceholderIcon: AppColors.ink,
    // Photos and dark scrims look the same in both modes, so this stays white.
    onMedia: AppColors.white,
    heroStart: AppColors.darkHeroStart,
    heroEnd: AppColors.darkHeroEnd,
  );

  final Color success;
  final Color successContainer;
  final Color photoPlaceholderStart;
  final Color photoPlaceholderEnd;

  /// Icon drawn on the gradient placeholder shown when a photo is missing.
  final Color photoPlaceholderIcon;

  /// Text and icons drawn over photos, dark scrims and the hero header.
  /// Never use onPrimary there, because it changes by mode.
  final Color onMedia;

  /// Top and bottom colour of the hero header gradient. The app bar on
  /// Home uses [heroStart], so the bar and the header read as one block.
  final Color heroStart;
  final Color heroEnd;

  @override
  AppSemanticColors copyWith({
    Color? success,
    Color? successContainer,
    Color? photoPlaceholderStart,
    Color? photoPlaceholderEnd,
    Color? photoPlaceholderIcon,
    Color? onMedia,
    Color? heroStart,
    Color? heroEnd,
  }) {
    return AppSemanticColors(
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      photoPlaceholderStart:
      photoPlaceholderStart ?? this.photoPlaceholderStart,
      photoPlaceholderEnd: photoPlaceholderEnd ?? this.photoPlaceholderEnd,
      photoPlaceholderIcon: photoPlaceholderIcon ?? this.photoPlaceholderIcon,
      onMedia: onMedia ?? this.onMedia,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
    );
  }

  @override
  AppSemanticColors lerp(
      ThemeExtension<AppSemanticColors>? other,
      double t,
      ) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      success: Color.lerp(success, other.success, t)!,
      successContainer:
      Color.lerp(successContainer, other.successContainer, t)!,
      photoPlaceholderStart:
      Color.lerp(photoPlaceholderStart, other.photoPlaceholderStart, t)!,
      photoPlaceholderEnd:
      Color.lerp(photoPlaceholderEnd, other.photoPlaceholderEnd, t)!,
      photoPlaceholderIcon:
      Color.lerp(photoPlaceholderIcon, other.photoPlaceholderIcon, t)!,
      onMedia: Color.lerp(onMedia, other.onMedia, t)!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
    );
  }
}
