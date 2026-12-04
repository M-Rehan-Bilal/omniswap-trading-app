import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// Item photo from a signed URL, or a placeholder when there is none.
/// It fills its parent, so wrap it in a box with a set size.
class ItemPhoto extends StatelessWidget {
  const ItemPhoto({super.key, required this.url, this.iconSize = 36});

  final String? url;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final placeholder = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.image_outlined,
            size: iconSize, color: colors.onSurfaceVariant),
      ),
    );

    final imageUrl = url;
    if (imageUrl == null) return placeholder;

    return Image.network(
      imageUrl,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      loadingBuilder: (context, child, progress) =>
      progress == null ? child : placeholder,
      errorBuilder: (context, error, stackTrace) => placeholder,
    );
  }
}