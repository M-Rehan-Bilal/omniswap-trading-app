import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// A photo in an editable grid, with a remove button in its top-right corner.
/// The button is hidden when [onRemove] is null, such as while saving.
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

  /// Size of the tappable area. Material recommends at least 48.
  static const double _touchSize = 48;

  /// Size of the visible round badge.
  static const double _badgeSize = 30;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final remove = onRemove;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: child,
            ),
          ),
          if (remove != null)
            Positioned(
              top: 0,
              right: 0,
              child: Tooltip(
                message: 'Remove photo',
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: remove,
                    child: SizedBox(
                      width: _touchSize,
                      height: _touchSize,
                      child: Center(
                        child: Container(
                          width: _badgeSize,
                          height: _badgeSize,
                          decoration: BoxDecoration(
                            color: colors.onSurface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colors.surface,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: colors.surface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The "add photo" tile. It is dimmed when [onTap] is null.
class AddPhotoTile extends StatelessWidget {
  const AddPhotoTile({super.key, required this.onTap, this.size = 80});

  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = onTap != null;
    final tint = enabled ? colors.primary : colors.onSurfaceVariant;

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.add_a_photo_outlined,
                      size: 18, color: tint),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Add photo',
                  style: context.texts.labelMedium?.copyWith(color: tint),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Every photo in a grid, with the add tile at the end. Unlike a horizontal
/// strip, all slots are visible at once. Holds up to [maxPhotos] photos.
class PhotoGrid extends StatelessWidget {
  const PhotoGrid({
    super.key,
    required this.photoCount,
    required this.maxPhotos,
    required this.photoBuilder,
    this.onAdd,
    this.onRemove,
    this.columns = 3,
  });

  /// Number of photos currently in the grid.
  final int photoCount;

  /// Photo limit. The add tile is hidden once it is reached.
  final int maxPhotos;

  /// Builds the image for the photo at [index].
  final Widget Function(BuildContext context, int index) photoBuilder;

  /// Null hides the add tile (for example, while saving).
  final VoidCallback? onAdd;

  /// Null hides the remove buttons.
  final ValueChanged<int>? onRemove;

  final int columns;

  static const double _gap = AppSpacing.md;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final canAdd = onAdd != null && photoCount < maxPhotos;

    final String hint;
    if (photoCount == 0) {
      hint = 'Add at least one photo. The first photo becomes the cover.';
    } else if (photoCount >= maxPhotos) {
      hint = 'Limit reached. Remove a photo to add another.';
    } else {
      hint = 'The first photo is the cover. Tap × to remove a photo.';
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = (constraints.maxWidth - _gap * (columns - 1)) / columns;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: _gap,
              runSpacing: _gap,
              children: [
                for (var i = 0; i < photoCount; i++)
                  _slot(context, i, size),
                if (canAdd) AddPhotoTile(size: size, onTap: onAdd),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(hint, style: texts.bodySmall),
          ],
        );
      },
    );
  }

  Widget _slot(BuildContext context, int index, double size) {
    final texts = context.texts;
    final colors = context.colors;
    final remove = onRemove;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        RemovablePhotoTile(
          size: size,
          onRemove: remove == null ? null : () => remove(index),
          child: photoBuilder(context, index),
        ),
        if (index == 0)
          Positioned(
            left: AppSpacing.xs,
            bottom: AppSpacing.xs,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: colors.secondary,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                'Cover',
                style: texts.labelMedium?.copyWith(color: colors.onSecondary),
              ),
            ),
          ),
      ],
    );
  }
}