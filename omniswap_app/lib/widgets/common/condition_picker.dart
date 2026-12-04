import 'package:flutter/material.dart';

import '../../models/item_condition.dart';
import '../../theme/theme.dart';

/// Single choice from the item conditions. The selected chip uses the
/// yellow accent, with the paired on-secondary text. Pass a null
/// [onChanged] to disable the picker.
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
          _buildChip(condition, colors, texts),
      ],
    );
  }

  Widget _buildChip(
      ItemCondition condition,
      ColorScheme colors,
      TextTheme texts,
      ) {
    final selected = value == condition;

    return ChoiceChip(
      label: Text(condition.label),
      selected: selected,
      onSelected:
      onChanged == null ? null : (_) => onChanged?.call(condition),
      showCheckmark: false,
      selectedColor: colors.secondary,
      backgroundColor: colors.surface,
      side: BorderSide(
        color: selected ? colors.secondary : colors.outline,
      ),
      // Selected text uses onSecondary (dark ink in both modes), so it
      // stays readable on the yellow fill.
      labelStyle: texts.bodyMedium?.copyWith(
        color: selected ? colors.onSecondary : colors.onSurface,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
      ),
    );
  }
}