import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// Title, optional subtitle, and an optional action on the right.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final sub = subtitle;
    final label = actionLabel;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: texts.titleMedium),
              if (sub != null && sub.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.bodySmall,
                ),
              ],
            ],
          ),
        ),
        if (label != null && onAction != null)
          TextButton(onPressed: onAction, child: Text(label)),
      ],
    );
  }
}