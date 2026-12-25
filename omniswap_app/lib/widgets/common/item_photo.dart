import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// Item photo from a signed URL, or a placeholder when there is none.
///
/// The image is decoded at the size it is drawn, not at full camera
/// resolution. A 1600 px photo shown in a 165 px card would otherwise take
/// about 10 MB of memory per image, which made grids slow.
///
/// It fills its parent, so wrap it in a box with a set size.
class ItemPhoto extends StatelessWidget {
  const ItemPhoto({
    super.key,
    required this.url,
    this.iconSize = 36,
    this.placeholder,
  });

  final String? url;
  final double iconSize;

  /// Shown while loading, when there is no URL, and on error. Null uses the
  /// default grey box with a photo icon.
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final fallback = placeholder ??
        ColoredBox(
          color: colors.surfaceContainerHighest,
          child: Center(
            child: Icon(
              Icons.image_outlined,
              size: iconSize,
              color: colors.onSurfaceVariant,
            ),
          ),
        );

    final imageUrl = url;
    if (imageUrl == null) return fallback;

    return LayoutBuilder(
      builder: (context, constraints) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final cacheWidth = constraints.hasBoundedWidth && constraints.maxWidth > 0
            ? (constraints.maxWidth * dpr).ceil()
            : null;

        return Image.network(
          imageUrl,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          cacheWidth: cacheWidth,
          // Keeps the old frame on screen while a new URL loads, so tiles
          // do not flicker when a list is reloaded.
          gaplessPlayback: true,
          loadingBuilder: (context, child, progress) =>
          progress == null ? child : fallback,
          errorBuilder: (context, error, stackTrace) => fallback,
        );
      },
    );
  }
}