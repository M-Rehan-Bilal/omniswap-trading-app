import 'package:flutter/material.dart';

import '../models/offer_details.dart';
import '../theme/theme.dart';
import 'common/common.dart';
import 'contact_section.dart';

String _itemCount(int n) => '$n ${n == 1 ? 'item' : 'items'}';

/// The other person in the offer: identity, rating, then contact.
class OfferPersonCard extends StatelessWidget {
  const OfferPersonCard({
    super.key,
    required this.roleLabel,
    required this.name,
    required this.person,
    required this.whatsappNumber,
    required this.detailsLoading,
    required this.detailsFailed,
    required this.onRetry,
    this.unavailableMessage,
  });

  /// Small heading, e.g. "POST OWNER" or "OFFERED BY".
  final String roleLabel;

  /// Known from the offer list, so it shows before the details load.
  final String name;

  /// Null until the details load.
  final OfferPerson? person;

  /// Null when contact is not available for this offer.
  final String? whatsappNumber;

  final bool detailsLoading;
  final bool detailsFailed;
  final VoidCallback onRetry;

  /// Shown when no contact number is available. Null uses the offer wording.
  final String? unavailableMessage;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;
    final p = person;
    final displayName = (p?.name ?? name).trim();
    final location = p?.location ?? '';
    final rating = p?.rating;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(roleLabel),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              AppAvatar(
                name: displayName,
                url: p?.avatarUrl,
                radius: 26,
                ringed: true,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: texts.titleMedium,
                    ),
                    if (location.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Icon(Icons.place_rounded,
                              size: 14, color: colors.onSurfaceVariant),
                          const SizedBox(width: AppSpacing.xs),
                          Flexible(
                            child: Text(
                              location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: texts.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (rating != null) ...[
                const SizedBox(width: AppSpacing.md),
                RatingChip(rating: rating),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.lg),
          const SectionLabel('Contact'),
          const SizedBox(height: AppSpacing.md),
          _buildContact(displayName),
        ],
      ),
    );
  }

  Widget _buildContact(String displayName) {
    if (detailsLoading) {
      return const InfoBanner(
        icon: Icons.hourglass_top_rounded,
        message: 'Loading contact...',
      );
    }

    if (detailsFailed) {
      return Row(
        children: [
          const Expanded(
            child: InfoBanner(
              icon: Icons.cloud_off_rounded,
              message: 'Could not load contact details.',
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      );
    }

    final number = whatsappNumber;
    if (number == null) {
      return InfoBanner(
        icon: Icons.lock_outline_rounded,
        message: unavailableMessage ??
            'Contact is shared while the offer is pending or its '
                'trade is in progress.',
      );
    }

    return ContactSection(
      number: number,
      whatsappMessage:
      'Hi $displayName, I am contacting you about our OmniSwap trade.',
    );
  }
}

/// One item in an exchange lane. [onTap] is null while the details are
/// still loading, so the item is shown but cannot be opened yet.
class ExchangeItem {
  const ExchangeItem({
    required this.title,
    required this.url,
    this.condition,
    this.detail,
    this.onTap,
  });

  final String title;
  final String? url;

  /// e.g. "Like New".
  final String? condition;

  /// e.g. "Made 2021 · 2 photos".
  final String? detail;

  final VoidCallback? onTap;
}

/// The whole exchange: what goes out on top, what comes back below.
class OfferExchangeCard extends StatelessWidget {
  const OfferExchangeCard({
    super.key,
    required this.topHeading,
    required this.topIcon,
    required this.topItems,
    required this.topEmptyText,
    required this.bottomHeading,
    required this.bottomIcon,
    required this.bottomItems,
    required this.bottomEmptyText,
    required this.loading,
    required this.failed,
    required this.onRetry,
  });

  final String topHeading;
  final IconData topIcon;
  final List<ExchangeItem> topItems;
  final String topEmptyText;

  final String bottomHeading;
  final IconData bottomIcon;
  final List<ExchangeItem> bottomItems;
  final String bottomEmptyText;

  final bool loading;
  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Exchange', style: texts.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${_itemCount(topItems.length)} for '
                          '${_itemCount(bottomItems.length)}',
                      style: texts.bodySmall,
                    ),
                  ],
                ),
              ),
              if (loading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.primary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (failed) ...[
            Row(
              children: [
                const Expanded(
                  child: InfoBanner(
                    icon: Icons.error_outline_rounded,
                    message: 'Could not load item details.',
                    highlighted: true,
                  ),
                ),
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          ExchangeLane(
            heading: topHeading,
            icon: topIcon,
            items: topItems,
            emptyText: topEmptyText,
          ),
          const _SwapDivider(),
          ExchangeLane(
            heading: bottomHeading,
            icon: bottomIcon,
            items: bottomItems,
            emptyText: bottomEmptyText,
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Icon(Icons.touch_app_outlined,
                  size: 14, color: colors.onSurfaceVariant),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Tap an item to see its photos and full details',
                  style: texts.bodySmall,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One side of the exchange: a heading with a count, then one row per item.
class ExchangeLane extends StatelessWidget {
  const ExchangeLane({
    super.key,
    required this.heading,
    required this.icon,
    required this.items,
    required this.emptyText,
  });

  final String heading;
  final IconData icon;
  final List<ExchangeItem> items;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: colors.primary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: texts.titleSmall,
              ),
            ),
            StatusChip(label: _itemCount(items.length)),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Text(emptyText, style: texts.bodySmall),
          ),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _ExchangeRow(item: item),
          ),
      ],
    );
  }
}

/// One item as a row: photo, title, condition, detail, and a chevron when
/// the item can be opened.
class _ExchangeRow extends StatelessWidget {
  const _ExchangeRow({required this.item});

  final ExchangeItem item;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final condition = item.condition;
    final detail = item.detail;

    return AppCard(
      onTap: item.onTap,
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            height: 72,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: ItemPhoto(url: item.url, iconSize: 26),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleMedium,
                ),
                if (condition != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  StatusChip(label: condition),
                ],
                if (detail != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: texts.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          if (item.onTap != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SwapDivider extends StatelessWidget {
  const _SwapDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Row(
        children: [
          Expanded(child: Divider(height: 1)),
          SizedBox(width: AppSpacing.md),
          StatusChip(
            label: 'Swap',
            tone: ChipTone.primary,
            icon: Icons.swap_vert_rounded,
          ),
          SizedBox(width: AppSpacing.md),
          Expanded(child: Divider(height: 1)),
        ],
      ),
    );
  }
}