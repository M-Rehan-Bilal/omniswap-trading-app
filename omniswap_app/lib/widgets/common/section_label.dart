import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// Small uppercase heading above a group of content.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text.toUpperCase(), style: context.texts.labelSmall);
  }
}

/// Heading above a form input.
///
/// When [optional] is true, a small "Optional" tag sits right after the label.
/// [counter] sits at the right end of the same row, for example a
/// CharacterCounter or a photo count. Because it sits above the field, it
/// stays visible while the user types.
class FieldLabel extends StatelessWidget {
  const FieldLabel(
      this.text, {
        super.key,
        this.optional = false,
        this.counter,
      });

  final String text;
  final bool optional;
  final Widget? counter;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;

    final label = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        Text(text, style: texts.titleSmall),
        if (optional)
          Semantics(
            label: '$text is optional',
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(color: colors.outline),
              ),
              child: Text(
                'Optional',
                style: texts.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    );

    final trailing = counter;
    if (trailing == null) return label;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: label),
        const SizedBox(width: AppSpacing.sm),
        trailing,
      ],
    );
  }
}