import 'package:flutter/material.dart';

import '../../models/offer_summary.dart';
import '../../models/trade_summary.dart';
import '../../theme/theme.dart';

/// Meaning-based colours. accent = needs attention, success = done,
/// danger = failed, primary = informational, neutral = plain label.
enum ChipTone { neutral, primary, accent, success, danger }

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.tone = ChipTone.neutral,
    this.icon,
  });

  final String label;
  final ChipTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final semantic = context.semantic;

    final (background, foreground) = switch (tone) {
      ChipTone.neutral => (colors.surfaceContainerHighest, colors.onSurfaceVariant),
      ChipTone.primary => (colors.primaryContainer, colors.primary),
      ChipTone.accent => (colors.secondary, colors.onSecondary),
      ChipTone.success => (semantic.successContainer, semantic.success),
      ChipTone.danger => (colors.errorContainer, colors.error),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: AppSpacing.xs),
          ],
          Text(
            label,
            style: context.texts.labelMedium?.copyWith(color: foreground),
          ),
        ],
      ),
    );
  }
}

/// Offer status in the app's tones. Mapping lives here, in one place.
class OfferStatusChip extends StatelessWidget {
  const OfferStatusChip(this.status, {super.key});

  final OfferStatus status;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (status) {
      OfferStatus.pending => (ChipTone.accent, Icons.schedule_rounded),
      OfferStatus.accepted => (ChipTone.success, Icons.check_circle_outline_rounded),
      OfferStatus.declined => (ChipTone.danger, Icons.cancel_outlined),
      OfferStatus.cancelled => (ChipTone.neutral, Icons.remove_circle_outline_rounded),
    };
    return StatusChip(label: status.label, tone: tone, icon: icon);
  }
}

/// Trade status in the app's tones. "In progress" is always accent.
class TradeStatusChip extends StatelessWidget {
  const TradeStatusChip(this.status, {super.key});

  final TradeStatus status;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (status) {
      TradeStatus.proposed || TradeStatus.pending =>
      (ChipTone.accent, Icons.sync_rounded),
      TradeStatus.completed => (ChipTone.success, Icons.check_circle_outline_rounded),
      TradeStatus.cancelled => (ChipTone.neutral, Icons.remove_circle_outline_rounded),
      TradeStatus.expired => (ChipTone.danger, Icons.timer_off_outlined),
    };
    return StatusChip(label: status.label, tone: tone, icon: icon);
  }
}