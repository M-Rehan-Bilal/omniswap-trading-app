import 'package:flutter/material.dart';

import '../models/post_details.dart';
import '../models/post_offer.dart';
import '../models/trade_summary.dart';
import '../theme/theme.dart';
import 'common/common.dart';

/// The offers on a post. Each card can expand to show its items.
/// The owner reviews offers here, and other traders can compare them.
class PostOffersSection extends StatelessWidget {
  const PostOffersSection({
    super.key,
    required this.offers,
    required this.isOwner,
    required this.failed,
    required this.onRetry,
    required this.onManage,
    required this.onOpenItem,
  });

  final List<PostOffer> offers;
  final bool isOwner;
  final bool failed;
  final VoidCallback onRetry;

  /// Opens the owner's review screen, or the user's own offer.
  final ValueChanged<PostOffer> onManage;

  /// Opens one item of an offer.
  final void Function(PostOffer offer, int index) onOpenItem;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final count = offers.length;
    final itemTotal = offers.fold<int>(0, (sum, o) => sum + o.itemCount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: SectionLabel('Offers on this post')),
            if (count > 0) StatusChip(label: '$count', tone: ChipTone.accent),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          isOwner
              ? 'Compare what traders offer, then accept the best one.'
              : 'See what others are offering, then make yours.',
          style: texts.bodySmall,
        ),
        if (count > 0) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            '$count ${count == 1 ? 'offer' : 'offers'} · '
                '$itemTotal ${itemTotal == 1 ? 'item' : 'items'} offered so far',
            style: texts.labelMedium,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (failed)
          Row(
            children: [
              const Expanded(
                child: InfoBanner(
                  icon: Icons.cloud_off_rounded,
                  message: 'Could not load offers.',
                ),
              ),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          )
        else if (offers.isEmpty)
          InfoBanner(
            icon: Icons.inbox_outlined,
            message: isOwner
                ? 'No offers on this post yet. They will appear here.'
                : 'No offers yet. Be the first to make one.',
          )
        else
          ...[
            for (final offer in offers)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: _OfferTile(
                  offer: offer,
                  isOwner: isOwner,
                  onManage: () => onManage(offer),
                  onOpenItem: (index) => onOpenItem(offer, index),
                ),
              ),
          ],
      ],
    );
  }
}

/// One offer: who made it, when, a row of photos, and an expandable list
/// of its items. The owner and the offerer also get an action button, while
/// the offer can still be acted on.
class _OfferTile extends StatefulWidget {
  const _OfferTile({
    required this.offer,
    required this.isOwner,
    required this.onManage,
    required this.onOpenItem,
  });

  final PostOffer offer;
  final bool isOwner;
  final VoidCallback onManage;
  final ValueChanged<int> onOpenItem;

  @override
  State<_OfferTile> createState() => _OfferTileState();
}

class _OfferTileState extends State<_OfferTile> {
  bool _expanded = false;

  /// The status chip for the header row. Null when there is nothing to show.
  Widget? _statusChip(PostOffer offer) {
    if (!offer.isPending) {
      return const StatusChip(label: 'In trade', tone: ChipTone.accent);
    }
    if (offer.isBlocked) {
      return const StatusChip(
        label: 'Items in a trade',
        icon: Icons.lock_outline_rounded,
      );
    }
    if (offer.isMine) {
      return const StatusChip(label: 'Your offer', tone: ChipTone.primary);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final offerer = offer.offerer;
    final rating = offerer.rating;
    final texts = context.texts;
    final colors = context.colors;
    final canManage = offer.isPending && (widget.isOwner || offer.isMine);
    final chip = _statusChip(offer);

    return AppCard(
      highlighted: offer.isMine,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppAvatar(
                name: offerer.name,
                url: offerer.avatarUrl,
                radius: 20,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      offerer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: texts.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (rating != null) ...[
                          Icon(Icons.star_rounded,
                              size: 14, color: colors.primary),
                          const SizedBox(width: 2),
                          Text(rating.toStringAsFixed(1),
                              style: texts.bodySmall),
                          const SizedBox(width: AppSpacing.sm),
                        ],
                        Flexible(
                          child: Text(
                            _timeAgo(offer.createdAt),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: texts.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (chip != null) ...[
                const SizedBox(width: AppSpacing.sm),
                chip,
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Tap the summary row to show or hide the items.
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Row(
              children: [
                _ThumbStrip(items: offer.items),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        offer.itemsLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: texts.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${offer.itemCount} '
                            '${offer.itemCount == 1 ? 'item' : 'items'}',
                        style: texts.bodySmall,
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    Icons.expand_more_rounded,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.md),
                for (var i = 0; i < offer.items.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _ItemRow(
                      item: offer.items[i],
                      onTap: () => widget.onOpenItem(i),
                    ),
                  ),
              ],
            )
                : const SizedBox.shrink(),
          ),

          // Explains a blocked offer, so the owner knows why Accept is off.
          if (offer.isPending && offer.isBlocked) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline_rounded,
                    size: 14, color: colors.onSurfaceVariant),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    widget.isOwner
                        ? 'One of these items, or an item in your post, is in '
                        'a trade. You can accept this offer once it ends.'
                        : 'The items are in a trade right now. The owner can '
                        'accept this offer once it ends.',
                    style: texts.bodySmall,
                  ),
                ),
              ],
            ),
          ],

          if (canManage) ...[
            const SizedBox(height: AppSpacing.md),
            widget.isOwner
                ? ElevatedButton.icon(
              onPressed: widget.onManage,
              icon: const Icon(Icons.rate_review_outlined, size: 18),
              label: const Text('Review offer'),
            )
                : OutlinedButton.icon(
              onPressed: widget.onManage,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Manage my offer'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Up to three small photos. A "+N" tile stands in for the rest.
class _ThumbStrip extends StatelessWidget {
  const _ThumbStrip({required this.items});

  final List<PostDetailItem> items;

  static const int _maxTiles = 3;
  static const double _size = 44;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    // With more than three items, show two photos and a "+N" tile.
    final visible =
    items.length > _maxTiles ? _maxTiles - 1 : items.length;
    final extra = items.length - visible;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in items.take(visible))
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs),
            child: SizedBox(
              width: _size,
              height: _size,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: ItemPhoto(url: item.coverUrl, iconSize: 18),
              ),
            ),
          ),
        if (extra > 0)
          Container(
            width: _size,
            height: _size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Text(
              '+$extra',
              style: texts.labelMedium?.copyWith(color: colors.primary),
            ),
          ),
      ],
    );
  }
}

/// One item of an offer: photo, title, condition and photo count.
class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.onTap});

  final PostDetailItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final photos = item.photoCount;

    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadius.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                height: 52,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: ItemPhoto(url: item.coverUrl, iconSize: 20),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: texts.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        StatusChip(label: item.condition.label),
                        if (photos > 0) ...[
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            '$photos ${photos == 1 ? 'photo' : 'photos'}',
                            style: texts.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// "5m ago", "3h ago", "2d ago", or the date after a week.
String _timeAgo(DateTime value) {
  final diff = DateTime.now().difference(value.toLocal());
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return shortDate(value);
}