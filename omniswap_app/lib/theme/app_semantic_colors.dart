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
  });

  static const AppSemanticColors light = AppSemanticColors(
    success: AppColors.success,
    successContainer: AppColors.successContainer,
    photoPlaceholderStart: AppColors.blueSoft,
    photoPlaceholderEnd: AppColors.gold,
  );

  static const AppSemanticColors dark = AppSemanticColors(
    success: AppColors.darkSuccess,
    successContainer: AppColors.darkSuccessContainer,
    // Placeholder photos stay bright in both modes, so the white icon reads.
    photoPlaceholderStart: AppColors.blueSoft,
    photoPlaceholderEnd: AppColors.gold,
  );

  final Color success;
  final Color successContainer;
  final Color photoPlaceholderStart;
  final Color photoPlaceholderEnd;

  @override
  AppSemanticColors copyWith({
    Color? success,
    Color? successContainer,
    Color? photoPlaceholderStart,
    Color? photoPlaceholderEnd,
  }) {
    return AppSemanticColors(
      success: success ?? this.success,
      successContainer: successContainer ?? this.successContainer,
      photoPlaceholderStart:
      photoPlaceholderStart ?? this.photoPlaceholderStart,
      photoPlaceholderEnd: photoPlaceholderEnd ?? this.photoPlaceholderEnd,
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
    );
  }
}