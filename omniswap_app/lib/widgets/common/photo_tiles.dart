import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// A photo in an editable grid. The remove button sits in the top-right
/// corner, and [badge] (optional) in the bottom-left. The remove button is
/// hidden when [onRemove] is null, such as while saving. [onTap] makes the
/// whole photo tappable.
class RemovablePhotoTile extends StatelessWidget {
  const RemovablePhotoTile({
    super.key,
    required this.child,
    this.onRemove,
    this.onTap,
    this.badge,
    this.size = 80,
  });

  final Widget child;
  final VoidCallback? onRemove;
  final VoidCallback? onTap;
  final Widget? badge;
  final double size;

  /// Size of the tappable area. Material recommends at least 48.
  static const double _touchSize = 48;

  /// Size of the visible round badge.
  static const double _badgeSize = 30;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final remove = onRemove;
    final tap = onTap;
    final corner = badge;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: tap == null
                  ? child
                  : Material(
                color: Colors.transparent,
                child: InkWell(onTap: tap, child: child),
              ),
            ),
          ),
          if (corner != null)
            Positioned(
              left: AppSpacing.xs,
              bottom: AppSpacing.xs,
              child: corner,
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
///
/// The first photo is the cover. When [onSetCover] is given, every other
/// photo shows a "Set cover" badge and can be tapped to become the cover.
class PhotoGrid extends StatelessWidget {
  const PhotoGrid({
    super.key,
    required this.photoCount,
    required this.maxPhotos,
    required this.photoBuilder,
    this.keyFor,
    this.onAdd,
    this.onRemove,
    this.onSetCover,
    this.columns = 3,
  });

  /// Number of photos currently in the grid.
  final int photoCount;

  /// Photo limit. The add tile is hidden once it is reached.
  final int maxPhotos;

  /// Builds the image for the photo at [index].
  final Widget Function(BuildContext context, int index) photoBuilder;

  /// Stable key for the photo at [index]. It must stay with the photo when
  /// the list is reordered, so each image keeps its own tile and does not
  /// flicker or show another photo for a moment.
  final Key Function(int index)? keyFor;

  /// Null hides the add tile (for example, while saving).
  final VoidCallback? onAdd;

  /// Null hides the remove buttons.
  final ValueChanged<int>? onRemove;

  /// Makes the photo at [index] the cover. Null hides the "Set cover" action.
  final ValueChanged<int>? onSetCover;

  final int columns;

  static const double _gap = AppSpacing.md;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final canAdd = onAdd != null && photoCount < maxPhotos;
    final canSetCover = onSetCover != null && photoCount > 1;

    final String hint;
    if (photoCount == 0) {
      hint = 'Add at least one photo. The first photo becomes the cover.';
    } else if (canSetCover) {
      hint = 'The first photo is the cover. Tap a photo to make it the cover, '
          'or × to remove it.';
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
                for (var i = 0; i < photoCount; i++) _slot(context, i, size),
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
    final remove = onRemove;
    final setCover = onSetCover;
    final isCover = index == 0;

    final Widget? badge;
    if (isCover) {
      badge = const _TileBadge(label: 'Cover', filled: true);
    } else if (setCover != null) {
      badge = const _TileBadge(
        label: 'Set cover',
        icon: Icons.star_outline_rounded,
      );
    } else {
      badge = null;
    }

    return RemovablePhotoTile(
      key: keyFor?.call(index),
      size: size,
      onRemove: remove == null ? null : () => remove(index),
      onTap: !isCover && setCover != null ? () => setCover(index) : null,
      badge: badge,
      child: photoBuilder(context, index),
    );
  }
}

/// A small pill in the corner of a photo tile. The filled one marks the cover.
class _TileBadge extends StatelessWidget {
  const _TileBadge({required this.label, this.icon, this.filled = false});

  final String label;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final foreground = filled ? colors.onSecondary : colors.onSurface;
    final glyph = icon;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: filled
            ? colors.secondary
            : colors.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (glyph != null) ...[
              Icon(glyph, size: 12, color: foreground),
              const SizedBox(width: 2),
            ],
            Text(label, style: texts.labelMedium?.copyWith(color: foreground)),
          ],
        ),
      ),
    );
  }
}