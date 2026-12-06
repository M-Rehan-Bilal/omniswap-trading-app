import 'package:flutter/material.dart';

import '../../models/trade_rating.dart';
import '../../theme/theme.dart';
import '../common/common.dart';

/// Unselected stars need a visible tone in both themes. The theme's outline
/// colour is too faint on the dark surface.
Color _emptyStarColor(BuildContext context) =>
    context.colors.onSurfaceVariant.withValues(alpha: 0.45);

/// Read-only stars. [value] is 0 to 5.
class StarDisplay extends StatelessWidget {
  const StarDisplay({super.key, required this.value, this.size = 20});

  final int value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
            size: size,
            color: i <= value ? colors.primary : _emptyStarColor(context),
          ),
      ],
    );
  }
}

/// Five tappable stars, with the word for the chosen value underneath.
class StarPicker extends StatelessWidget {
  const StarPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  /// Chosen stars, 0 when nothing is chosen yet.
  final int value;
  final ValueChanged<int> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final label = value == 0 ? 'Tap a star to rate' : kStarLabels[value - 1];

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: kStarLabels[i - 1],
                padding: EdgeInsets.zero,
                onPressed: enabled ? () => onChanged(i) : null,
                icon: AnimatedScale(
                  scale: i <= value ? 1.0 : 0.88,
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.easeOut,
                  child: Icon(
                    i <= value
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 44,
                    color: i <= value ? colors.primary : _emptyStarColor(context),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Text(
            label,
            key: ValueKey(label),
            style: texts.titleMedium?.copyWith(
              color: value == 0 ? colors.onSurfaceVariant : colors.primary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Optional feedback tags. Positive tags use the primary colour, and
/// negative tags use the error colour when selected.
class TagChoices extends StatelessWidget {
  const TagChoices({
    super.key,
    required this.selected,
    required this.onToggle,
    this.enabled = true,
  });

  final Set<String> selected;
  final ValueChanged<String> onToggle;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final tag in kRatingTags)
          _TagChip(
            tag: tag,
            on: selected.contains(tag.key),
            enabled: enabled,
            onTap: () => onToggle(tag.key),
          ),
      ],
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.tag,
    required this.on,
    required this.enabled,
    required this.onTap,
  });

  final RatingTag tag;
  final bool on;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final accent = tag.positive ? colors.primary : colors.error;
    final tint = tag.positive ? colors.primaryContainer : colors.errorContainer;

    return FilterChip(
      avatar: Icon(
        tag.icon,
        size: 16,
        color: on ? accent : colors.onSurfaceVariant,
      ),
      label: Text(tag.label),
      selected: on,
      showCheckmark: false,
      onSelected: enabled ? (_) => onTap() : null,
      selectedColor: tint,
      backgroundColor: colors.surface,
      side: BorderSide(color: on ? accent : colors.outline),
      labelStyle: texts.bodyMedium?.copyWith(
        color: on ? accent : colors.onSurface,
        fontWeight: on ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}

/// A saved rating: the stars, the word for them, the tags, and a note that
/// ratings cannot be changed.
class RatingSummary extends StatelessWidget {
  const RatingSummary({super.key, required this.state});

  final TradeRatingState state;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final stars = state.myStars ?? 0;
    final name = state.giver?.name ?? 'this trader';
    final tags = state.myTags
        .map(ratingTagByKey)
        .whereType<RatingTag>()
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            StarDisplay(value: stars, size: 26),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                stars == 0 ? '' : kStarLabels[stars - 1],
                style: texts.titleMedium,
              ),
            ),
          ],
        ),
        if (tags.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final tag in tags)
                StatusChip(
                  label: tag.label,
                  icon: tag.icon,
                  tone: tag.positive ? ChipTone.primary : ChipTone.danger,
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Text(
          "Ratings can't be changed once submitted. You rated $name.",
          style: texts.bodySmall,
        ),
      ],
    );
  }
}

/// The saved rating on the trade page. Only shown once a rating exists.
/// There is no other rating card: the prompt is answered once, on the spot.
class SavedRatingCard extends StatelessWidget {
  const SavedRatingCard({super.key, required this.state});

  final TradeRatingState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('Your rating'),
        const SizedBox(height: AppSpacing.md),
        AppCard(child: RatingSummary(state: state)),
      ],
    );
  }
}