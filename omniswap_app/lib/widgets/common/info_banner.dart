import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// A short, non-interactive note. Use [highlighted] for a warning that
/// the user must notice, such as a locked item.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.icon,
    required this.message,
    this.highlighted = false,
  });

  final IconData icon;
  final String message;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: highlighted ? colors.secondary : colors.outlineVariant,
          width: highlighted ? 1.5 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: colors.onSurfaceVariant),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(message, style: context.texts.bodySmall),
          ),
        ],
      ),
    );
  }
}