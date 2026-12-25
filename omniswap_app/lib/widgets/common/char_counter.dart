// lib/widgets/common/char_counter.dart
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// Live "used / limit" counter for a text field.
///
/// It sits in the label row above the field, so it stays visible while the
/// keyboard is open. The count uses code points, which is how the database
/// counts characters. The colours change in three steps: normal, near the
/// limit (90% or more), and at the limit.
class CharacterCounter extends StatelessWidget {
  const CharacterCounter({
    super.key,
    required this.controller,
    required this.maxLength,
  });

  final TextEditingController controller;
  final int maxLength;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final used = controller.text.runes.length;
        final ratio = (used / maxLength).clamp(0.0, 1.0);
        final atLimit = used >= maxLength;
        final nearLimit = !atLimit && ratio >= 0.9;

        final Color background;
        final Color foreground;
        final Color ring;
        if (atLimit) {
          background = colors.errorContainer;
          foreground = colors.error;
          ring = colors.error;
        } else if (nearLimit) {
          background = colors.secondaryContainer;
          foreground = colors.onSecondaryContainer;
          ring = colors.onSecondaryContainer;
        } else {
          background = colors.surfaceContainerHighest;
          foreground = colors.onSurfaceVariant;
          ring = colors.primary;
        }

        return Semantics(
          label: '$used of $maxLength characters used',
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 3,
            ),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    value: ratio,
                    strokeWidth: 2,
                    color: ring,
                    backgroundColor: foreground.withValues(alpha: 0.2),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '$used/$maxLength',
                  style: texts.labelMedium?.copyWith(
                    color: foreground,
                    fontWeight:
                    atLimit ? FontWeight.w800 : FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Hides the built-in counter that TextField draws below the field. Use it
/// as buildCounter. The limit is still enforced by maxLength, and the live
/// count comes from CharacterCounter in the label row.
Widget? hideCharCounter(
    BuildContext context, {
      required int currentLength,
      required int? maxLength,
      required bool isFocused,
    }) =>
    null;