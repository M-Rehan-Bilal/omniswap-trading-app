import 'package:flutter/material.dart';

import 'app_colors.dart';

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class AppRadius {
  static const double sm = 8; // thumbnails inside cards
  static const double md = 12; // small tiles, snack bars
  static const double lg = 16; // cards, inputs, buttons
  static const double xl = 24; // sheets, hero
  static const double pill = 999;
}

abstract final class AppSizes {
  static const double buttonHeight = 52;
  static const double listingCardWidth = 165;
  static const double gridAspectRatio = 0.78;
}

abstract final class AppShadows {
  static final List<BoxShadow> card = [
    BoxShadow(
      color: AppColors.blue.withValues(alpha: 0.08),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];

  static final List<BoxShadow> bar = [
    BoxShadow(
      color: AppColors.blue.withValues(alpha: 0.08),
      blurRadius: 16,
      offset: const Offset(0, -4),
    ),
  ];
}