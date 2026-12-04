import 'package:flutter/material.dart';

import '../../models/item_condition.dart';
import '../../theme/theme.dart';

/// Single choice from the item conditions. The selected chip uses the
/// yellow accent. Pass a null [onChanged] to disable the picker.
class ConditionPicker extends StatelessWidget {
  const ConditionPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final ItemCondition? value;
  final ValueChanged<ItemCondition>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final condition in ItemCondition.values)
          ChoiceChip(
            label: Text(condition.label),
            selected: value == condition,
            onSelected: onChanged == null
                ? null
                : (_) => onChanged?.call(condition),
            showCheckmark: false,
            selectedColor: colors.secondary,
            backgroundColor: colors.surface,
            side: BorderSide(
              color: value == condition ? colors.secondary : colors.outline,
            ),
            labelStyle: texts.bodyMedium?.copyWith(
              color: colors.onSurface,
              fontWeight:
              value == condition ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
      ],
    );
  }
}