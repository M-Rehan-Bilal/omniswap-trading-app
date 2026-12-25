import 'package:flutter/material.dart';

import '../models/inventory_item.dart';
import '../models/post_listing.dart';
import '../services/trade_service.dart' show normalizeModelKey;
import '../theme/theme.dart';
import 'common/common.dart';

/// A fallback icon for an item with no photo, chosen from its model name.
IconData iconForModel(String modelName) {
  final key = normalizeModelKey(modelName);
  if (RegExp(r'^ps\d|playstation|xbox|nintendo|^switch$').hasMatch(key)) {
    return Icons.sports_esports_outlined;
  }
  if (key.contains('watch')) return Icons.watch_outlined;
  if (key.contains('iphone') ||
      key.contains('phone') ||
      key.contains('galaxy')) {
    return Icons.phone_iphone;
  }
  if (key.contains('ipad') || key.contains('tablet')) return Icons.tablet_mac;
  if (key.contains('laptop') || key.contains('macbook')) {
    return Icons.laptop_mac;
  }
  return Icons.inventory_2_outlined;
}

/// The one card frame used for every listing (posts on Home and Browse,
/// and items on My Inventory), so the look is defined in one place.
class ListingFrame extends StatelessWidget {
  const ListingFrame({
    super.key,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.icon,
    required this.onTap,
    this.width,
    this.topLeft,
    this.topRight,
    this.footer,
    this.note,
    this.reserveNote = false,
  });

  final String title;
  final String subtitle;

  /// Optional second line under the subtitle, such as "Open to other
  /// offers".
  final String? note;

  /// Keeps room for the [note] line when there is no note, so cards in the
  /// same grid row keep photos of the same size.
  final bool reserveNote;

  /// Signed URL of the photo, or null while loading or if none exists.
  final String? imageUrl;

  /// Shown on the placeholder when there is no photo.
  final IconData icon;
  final VoidCallback onTap;

  /// Fixed width for horizontal rows. Null lets a grid size the card.
  final double? width;

  /// Optional badge in the top-left corner of the photo.
  final Widget? topLeft;

  /// Optional badge in the top-right corner of the photo.
  final Widget? topRight;

  /// Optional widget under the subtitle, such as a button.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final left = topLeft;
    final right = topRight;
    final under = footer;
    final noteText = note;

    return Container(
      width: width,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.card,
      ),
      child: Material(
        color: colors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: _PhotoArea(url: imageUrl, icon: icon),
                      ),
                      // Badges share one row and are never positioned on top
                      // of each other. Each one is limited to its own share
                      // of the width, so a narrow card cannot overlap them.
                      if (left != null || right != null)
                        Positioned(
                          top: AppSpacing.sm,
                          left: AppSpacing.sm,
                          right: AppSpacing.sm,
                          child: Row(
                            children: [
                              if (left != null)
                                Flexible(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: left,
                                  ),
                                ),
                              if (left != null && right != null)
                                const SizedBox(width: AppSpacing.xs),
                              if (right != null)
                                Flexible(
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: right,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Padding(
                  padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: texts.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: texts.bodySmall,
                      ),
                      if (noteText != null || reserveNote) ...[
                        const SizedBox(height: 2),
                        Text(
                          noteText ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: texts.labelMedium?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      ],
                      if (under != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        under,
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A listing card for a post, used on Home and Browse.
/// Shows the post's cover photo, title, and what the poster wants.
/// [cycleLength] marks a post that is part of a trade cycle.
class ListingCard extends StatelessWidget {
  const ListingCard({
    super.key,
    required this.post,
    required this.imageUrl,
    required this.onTap,
    this.width,
    this.cycleLength,
  });

  final PostListing post;

  /// Signed URL of the cover photo, or null while loading or if none exists.
  final String? imageUrl;
  final VoidCallback onTap;

  /// Fixed width for horizontal rows. Null lets a grid size the card.
  final double? width;

  /// Number of traders in the cycle this post belongs to. Null for a
  /// direct trade or a plain listing.
  final int? cycleLength;

  /// "wants PS5 +1", or "Open to any item" when nothing is listed.
  String get _wantsLine {
    if (post.wants.isEmpty) {
      return post.acceptsOutsideWants ? 'Open to any item' : 'No wants listed';
    }
    final first = post.wants.first.label;
    final extra = post.wants.length - 1;
    return extra > 0 ? 'wants $first +$extra' : 'wants $first';
  }

  @override
  Widget build(BuildContext context) {
    final cycle = cycleLength;

    return ListingFrame(
      title: post.title,
      subtitle: _wantsLine,
      imageUrl: imageUrl,
      icon: iconForModel(post.modelName),
      onTap: onTap,
      width: width,
      topLeft: cycle == null
          ? null
          : StatusChip(label: '$cycle-way cycle', tone: ChipTone.accent),
      // Wants are listed AND other offers are welcome. When nothing is
      // listed, the subtitle already says "Open to any item".
      note: post.wants.isNotEmpty && post.acceptsOutsideWants
          ? 'Open to other offers'
          : null,
      reserveNote: true,
    );
  }
}

/// A listing card for one inventory item, used on My Inventory.
///
/// The photo carries at most one badge, and only when the item is in a post
/// or in a trade. The condition is shown under the title, so the two never
/// compete for the same corner. Items that can be posted get a "Post item"
/// button.
class ItemListingCard extends StatelessWidget {
  const ItemListingCard({
    super.key,
    required this.item,
    required this.onTap,
    required this.onPost,
  });

  final InventoryItem item;
  final VoidCallback onTap;
  final VoidCallback onPost;

  /// The single state badge for the photo, or null for an unposted item.
  Widget? _stateBadge() {
    if (item.inTrade) {
      return const StatusChip(
        label: 'In trade',
        tone: ChipTone.accent,
        icon: Icons.swap_horiz_rounded,
      );
    }
    if (item.isPosted) {
      return const StatusChip(
        label: 'Posted',
        tone: ChipTone.primary,
        icon: Icons.storefront_outlined,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return ListingFrame(
      title: item.title,
      subtitle: item.condition.label,
      imageUrl: item.coverUrl,
      icon: iconForModel(item.title),
      onTap: onTap,
      topLeft: _stateBadge(),
      footer: item.canPost
          ? SizedBox(
        width: double.infinity,
        height: 34,
        child: ElevatedButton.icon(
          onPressed: onPost,
          icon: const Icon(Icons.storefront_outlined, size: 16),
          label: const Text('Post item'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 34),
            padding: EdgeInsets.zero,
            textStyle: context.texts.labelMedium,
          ),
        ),
      )
          : null,
    );
  }
}

/// The photo area. Shows the cover photo, or a gradient placeholder with an
/// icon while the photo loads or when there is none.
class _PhotoArea extends StatelessWidget {
  const _PhotoArea({required this.url, required this.icon});

  final String? url;
  final IconData icon;

  Widget _placeholder(BuildContext context) => Center(
    child: Icon(
      icon,
      size: 44,
      color: context.semantic.photoPlaceholderIcon,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final photo = url;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              semantic.photoPlaceholderStart,
              semantic.photoPlaceholderEnd,
            ],
          ),
        ),
        child: photo == null
            ? _placeholder(context)
            : Image.network(
          photo,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          loadingBuilder: (context, child, progress) =>
          progress == null ? child : _placeholder(context),
          errorBuilder: (context, error, stackTrace) =>
              _placeholder(context),
        ),
      ),
    );
  }
}