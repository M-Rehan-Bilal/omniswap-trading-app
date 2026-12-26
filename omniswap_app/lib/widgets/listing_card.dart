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

/// The one card frame used for every listing (posts on Home, Browse and
/// All listings, and items on My Inventory), so the look is defined here.
class ListingFrame extends StatelessWidget {
  const ListingFrame({
    super.key,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.icon,
    required this.onTap,
    this.countLabel,
    this.width,
    this.topLeft,
    this.topRight,
    this.footer,
    this.note,
    this.reserveNote = false,
  });

  /// The main name. It is shortened with "..." when it is too long.
  final String title;

  /// Shown after the title, always in full, e.g. "+2 more". It is never cut.
  final String? countLabel;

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
    final count = countLabel;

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
                      // Badges share one row. Each one scales down to fit its
                      // share of the width, so two badges never overlap or
                      // overflow on a narrow card.
                      if (left != null || right != null)
                        Positioned(
                          top: AppSpacing.sm,
                          left: AppSpacing.sm,
                          right: AppSpacing.sm,
                          child: Row(
                            children: [
                              if (left != null)
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: left,
                                  ),
                                ),
                              const Spacer(),
                              if (right != null)
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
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
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: texts.titleSmall,
                            ),
                          ),
                          if (count != null) ...[
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              count,
                              maxLines: 1,
                              style: texts.labelMedium?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ],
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

/// A listing card for a post, used on Home, Browse and All listings.
///
/// [featured] is an item of the post that a search matched. When it is not
/// the cover, the card shows that item instead, so a match inside a bundle
/// is visible. [matchNote] explains why the post fits the user's items.
class ListingCard extends StatelessWidget {
  const ListingCard({
    super.key,
    required this.post,
    required this.imageUrl,
    required this.onTap,
    this.width,
    this.cycleLength,
    this.matchNote,
    this.featured,
  });

  final PostListing post;

  /// Signed URL of the photo shown, or null while loading or if none exists.
  final String? imageUrl;
  final VoidCallback onTap;

  /// Fixed width for horizontal rows. Null lets a grid size the card.
  final double? width;

  /// Number of traders in the cycle this post belongs to. Null for a
  /// direct trade or a plain listing.
  final int? cycleLength;

  /// Line under the wants, in the primary colour. Null uses the default.
  final String? matchNote;

  /// An item of this post that matched the search. Null for no search.
  final PostedItem? featured;

  /// "wants PS5", or "wants PS5, +1" when the poster lists more than one
  /// want. "Open to any item" when nothing is listed.
  String get _wantsLine {
    if (post.wants.isEmpty) {
      return post.acceptsOutsideWants ? 'Open to any item' : 'No wants listed';
    }
    final first = post.wants.first.label;
    final extra = post.extraWantCount;
    return extra > 0 ? 'wants $first, +$extra' : 'wants $first';
  }

  @override
  Widget build(BuildContext context) {
    final cycle = cycleLength;
    final count = post.items.length;
    final extra = post.extraItemCount;
    final hit = featured;

    // A match counts as "shown" only when it is not the cover item.
    final showsHit = hit != null && hit.id != post.cover?.id;

    final String title = hit?.title ?? post.coverTitle;
    final String? countLabel = showsHit
        ? (post.isBundle ? 'in bundle' : null)
        : (extra > 0 ? '+$extra more' : null);

    final note =
        matchNote ?? (post.acceptsOutsideWants ? 'Accepts any item' : null);

    return ListingFrame(
      title: title,
      countLabel: countLabel,
      subtitle: _wantsLine,
      imageUrl: imageUrl,
      icon: iconForModel(hit?.modelName ?? post.modelName),
      onTap: onTap,
      width: width,
      topLeft: cycle == null
          ? null
          : StatusChip(label: '$cycle-way cycle', tone: ChipTone.accent),
      topRight: post.isBundle
          ? StatusChip(
        label: '$count items',
        tone: ChipTone.primary,
        icon: Icons.layers_rounded,
      )
          : null,
      note: note,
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

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;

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
        child: ItemPhoto(
          url: url,
          iconSize: 44,
          // Shown while loading, when there is no photo, and on error. The
          // gradient behind it stays visible.
          placeholder: Center(
            child: Icon(
              icon,
              size: 44,
              color: semantic.photoPlaceholderIcon,
            ),
          ),
        ),
      ),
    );
  }
}