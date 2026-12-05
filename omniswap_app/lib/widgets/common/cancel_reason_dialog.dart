import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// Reasons for cancelling a trade or declining a proposal. The keys match
/// the cancel_reason enum in the database.
const Map<String, String> kCancelReasons = {
  'changed_mind': 'Changed my mind',
  'item_unavailable': 'Item not available',
  'no_show': 'Other person did not show up',
  'verification_failed': 'Code or item did not match',
  'other': 'Other',
};

/// Readable text for a stored cancel reason key.
String cancelReasonText(String key) => kCancelReasons[key] ?? 'Other';

/// Asks for one cancel reason. A reason is required.
/// Returns the reason key, or null if the user backs out.
Future<String?> showCancelReasonDialog(
    BuildContext context, {
      required String title,
    }) {
  String? reason;

  return showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (innerContext, setDialogState) {
        final colors = innerContext.colors;

        return AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose a reason. It is required.',
                style: innerContext.texts.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final entry in kCancelReasons.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(entry.value),
                  trailing: reason == entry.key
                      ? Icon(Icons.check_circle, color: colors.primary)
                      : Icon(Icons.circle_outlined, color: colors.outline),
                  onTap: () => setDialogState(() => reason = entry.key),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Back'),
            ),
            TextButton(
              onPressed: reason == null
                  ? null
                  : () => Navigator.pop(dialogContext, reason),
              style: TextButton.styleFrom(foregroundColor: colors.error),
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    ),
  );
}