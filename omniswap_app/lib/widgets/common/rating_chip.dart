import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// Star rating pill, e.g. "★ 4.5". Use decimals: 2 on profile screens.
class RatingChip extends StatelessWidget {
  const RatingChip({super.key, required this.rating, this.decimals = 1});

  final double rating;
  final int decimals;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ink = colors.onSecondaryContainer;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_rounded, size: 16, color: ink),
          const SizedBox(width: AppSpacing.xs),
          Text(
            rating.toStringAsFixed(decimals),
            style: context.texts.labelLarge?.copyWith(color: ink),
          ),
        ],
      ),
    );
  }
}