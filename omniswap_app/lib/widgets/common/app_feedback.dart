import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// What a message is about. It only changes the icon.
enum AppMessageKind { info, success, error }

/// Shows a message at the bottom. The colours come from snackBarTheme, so
/// every snack bar in the app looks the same. Existing calls keep working;
/// pass [kind] to add a success or error icon.
void showAppMessage(
    BuildContext context,
    String message, {
      AppMessageKind kind = AppMessageKind.info,
    }) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  final semantic = context.semantic;
  final colors = context.colors;

  final (IconData icon, Color color) = switch (kind) {
    AppMessageKind.success => (Icons.check_circle_rounded, semantic.success),
    AppMessageKind.error => (Icons.error_rounded, colors.error),
    AppMessageKind.info => (Icons.info_rounded, colors.inversePrimary),
  };

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        content: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}

/// Asks the user to confirm. Returns true only if they confirm.
/// Set destructive for deletes, removals and cancellations.
Future<bool> showConfirmDialog(
    BuildContext context, {
      required String title,
      required String message,
      required String confirmLabel,
      String cancelLabel = 'Cancel',
      bool destructive = false,
    }) async {
  final errorColor = context.colors.error;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(cancelLabel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: destructive
              ? TextButton.styleFrom(foregroundColor: errorColor)
              : null,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
