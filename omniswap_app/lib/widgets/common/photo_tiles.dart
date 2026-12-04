import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// A photo in an editable strip, with a remove button on its top-right
/// corner. The button is hidden when [onRemove] is null, such as while saving.
class RemovablePhotoTile extends StatelessWidget {
  const RemovablePhotoTile({
    super.key,
    required this.child,
    this.onRemove,
    this.size = 80,
  });

  final Widget child;
  final VoidCallback? onRemove;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final remove = onRemove;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: child,
            ),
          ),
          if (remove != null)
            Positioned(
              top: -6,
              right: -6,
              child: GestureDetector(
                onTap: remove,
                child: CircleAvatar(
                  radius: 11,
                  backgroundColor: colors.onSurface,
                  child: Icon(Icons.close, size: 14, color: colors.surface),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The "add photo" tile at the end of a photo strip.
class AddPhotoTile extends StatelessWidget {
  const AddPhotoTile({super.key, required this.onTap, this.size = 80});

  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: colors.outline, width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_a_photo_outlined, color: colors.onSurface),
            const SizedBox(height: AppSpacing.xs),
            Text('Add photo', style: context.texts.labelSmall),
          ],
        ),
      ),
    );
  }
}