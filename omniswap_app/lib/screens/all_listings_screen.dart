import 'package:flutter/material.dart';

import '../models/post_listing.dart';
import '../models/trade_match.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/listing_card.dart';

/// Full list for one home section ("Matches for you").
class AllListingsScreen extends StatelessWidget {
  const AllListingsScreen({
    super.key,
    required this.title,
    required this.matches,
    required this.urlFor,
    required this.onMatchTap,
  });

  final String title;
  final List<TradeMatch> matches;

  /// Looks up the signed URL for a post's cover photo.
  final String? Function(PostListing post) urlFor;

  /// Called with the tapped match. A cycle match opens the Trade Chain
  /// screen, and a direct match opens the post.
  final ValueChanged<TradeMatch> onMatchTap;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final muted = context.colors.onSurfaceVariant;
    final count = matches.length;

    return OmniScaffold(
      appBar: OmniAppBar(title: Text(title)),
      body: matches.isEmpty
          ? const Center(
        child: EmptyState(
          icon: Icons.inbox_outlined,
          message: 'Nothing to show yet.',
        ),
      )
          : CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.xs,
            ),
            sliver: SliverToBoxAdapter(
              child: Text(
                '$count ${count == 1 ? 'listing' : 'listings'}',
                style: texts.labelMedium?.copyWith(color: muted),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            sliver: SliverGrid.builder(
              gridDelegate:
              const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: AppSpacing.md,
                crossAxisSpacing: AppSpacing.md,
                childAspectRatio: AppSizes.gridAspectRatio,
              ),
              itemCount: matches.length,
              itemBuilder: (context, index) {
                final match = matches[index];
                final post = match.post;
                return ListingCard(
                  post: post,
                  imageUrl: urlFor(post),
                  cycleLength: match.cycleLength,
                  onTap: () => onMatchTap(match),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}