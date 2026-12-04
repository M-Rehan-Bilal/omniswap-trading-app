import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// Bottom "Make an offer" bar. Offers always cover the whole post, so a
/// bundle gets a note saying so.
class MakeOfferBar extends StatelessWidget {
  const MakeOfferBar({
    super.key,
    required this.itemCount,
    required this.onPressed,
  });

  final int itemCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isBundle = itemCount > 1;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        boxShadow: AppShadows.bar,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isBundle) ...[
                Text(
                  'Offers are for the whole bundle.',
                  style: context.texts.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              ElevatedButton(
                onPressed: onPressed,
                child: Text(
                  isBundle
                      ? 'Make an offer for all $itemCount items'
                      : 'Make an offer',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}