import 'package:flutter/material.dart';

import '../models/offer_summary.dart';
import '../models/post_details.dart';
import '../services/offers_service.dart';
import '../services/post_details_service.dart';
import '../services/post_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/contact_section.dart';
import 'item_detail_screen.dart';
import 'make_offer_screen.dart';
import 'offer_details_screen.dart';

/// The post page: a summary of the whole post. Tapping an item opens that
/// item's own page. Offers on the post are listed below the wants.
class PostDetailsScreen extends StatefulWidget {
  const PostDetailsScreen({super.key, required this.postId});

  /// The screen loads the rest of the post itself.
  final String postId;

  @override
  State<PostDetailsScreen> createState() => _PostDetailsScreenState();
}

class _PostDetailsScreenState extends State<PostDetailsScreen> {
  final PostDetailsService _service = PostDetailsService();
  final PostService _postService = PostService();
  final OffersService _offersService = OffersService();

  PostDetails? _post;

  /// Pending and accepted offers on this post. The owner sees all of them,
  /// and anyone else sees only the offers they made.
  List<OfferSummary> _offers = [];

  bool _loading = true;
  bool _removing = false;
  String? _error;

  /// Which cover is showing in the carousel. The heading follows it.
  int _coverIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final post = await _service.fetchPost(widget.postId);
      final offers = await _fetchOffers();
      if (!mounted) return;
      setState(() {
        _post = post;
        _offers = offers;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load this item.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Offers are secondary, so a failure here leaves the list empty
  /// instead of hiding the whole post.
  Future<List<OfferSummary>> _fetchOffers() async {
    try {
      return await _offersService.fetchOffersForPost(widget.postId);
    } catch (e) {
      debugPrint('Post offers load failed: $e');
      return const [];
    }
  }

  Future<void> _reloadOffers() async {
    final offers = await _fetchOffers();
    if (!mounted) return;
    setState(() => _offers = offers);
  }

  bool get _isOwner {
    final post = _post;
    return post != null && post.ownerId == _service.currentUserId;
  }

  void _openItem(PostDetails post, int index) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ItemDetailScreen(post: post, index: index),
      ),
    );
  }

  void _makeOffer(PostDetails post) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MakeOfferScreen(post: post)),
    );
  }

  /// Opens one offer. If it was declined or cancelled there, reload the list.
  Future<void> _openOffer(OfferSummary offer) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OfferDetailsScreen(
          offer: offer,
          service: _offersService,
        ),
      ),
    );
    if (changed == true) await _reloadOffers();
  }

  /// Owner only. Asks first, then removes the post and goes back.
  /// Pops with true so the Inventory screen reloads.
  Future<void> _confirmRemove(PostDetails post) async {
    final count = post.items.length;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Remove this post?',
      message: 'The post holds $count ${count == 1 ? 'item' : 'items'}. '
          'They become available again, and any pending offers on this '
          'post are cancelled.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _removing = true);
    try {
      await _postService.removePost(post.postId);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on PostException catch (e) {
      if (mounted) showAppMessage(context, e.message);
    } catch (_) {
      if (mounted) {
        showAppMessage(context, 'Could not remove the post. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    final isOwner = _isOwner;

    return Scaffold(
      appBar: AppBar(
        title: Text(post != null && post.isBundle ? 'Bundle' : 'Item'),
      ),
      body: _buildBody(post, isOwner),
      bottomNavigationBar: post == null
          ? null
          : isOwner
          ? _OwnerBar(
        removing: _removing,
        onRemove: () => _confirmRemove(post),
      )
          : MakeOfferBar(
        itemCount: post.items.length,
        onPressed: () => _makeOffer(post),
      ),
    );
  }

  Widget _buildBody(PostDetails? post, bool isOwner) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ErrorState(message: _error!, onRetry: _load);
    }
    if (post == null) {
      return const Center(
        child: EmptyState(
          icon: Icons.search_off_rounded,
          message: 'This post is no longer available.',
        ),
      );
    }

    final count = post.items.length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isOwner) ...[
            const InfoBanner(
              icon: Icons.visibility_outlined,
              message: 'This is your post. This is how other traders see it.',
              highlighted: true,
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          _CoverCarousel(
            items: post.items,
            onTap: (index) => _openItem(post, index),
            onPageChanged: (index) => setState(() => _coverIndex = index),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(post.titleFor(_coverIndex), style: context.texts.headlineMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '$count ${count == 1 ? 'item' : 'items'} · ${post.conditionSummary}',
            style: context.texts.bodyMedium
                ?.copyWith(color: context.colors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SellerCard(owner: post.owner, showContact: !isOwner),
          const SizedBox(height: AppSpacing.xl),
          SectionLabel(post.isBundle ? 'In this bundle' : 'Item'),
          const SizedBox(height: AppSpacing.sm),
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _BundleItemRow(
                item: post.items[i],
                onTap: () => _openItem(post, i),
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          const SectionLabel('Wants in return'),
          const SizedBox(height: AppSpacing.sm),
          _buildWants(post),
          const SizedBox(height: AppSpacing.xl),
          _buildOffers(isOwner),
        ],
      ),
    );
  }

  Widget _buildWants(PostDetails post) {
    if (post.wants.isEmpty) {
      return Text(
        post.acceptsOutsideWants ? 'Open to any item' : 'No wants listed',
        style: context.texts.bodySmall,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final want in post.wants) StatusChip(label: want),
          ],
        ),
        if (post.acceptsOutsideWants) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 16, color: context.colors.onSurfaceVariant),
              const SizedBox(width: AppSpacing.xs),
              Text('Also open to other offers', style: context.texts.bodySmall),
            ],
          ),
        ],
      ],
    );
  }

  /// The offers on this post. The owner sees every offer made to it.
  /// Anyone else sees only the offers they made.
  Widget _buildOffers(bool isOwner) {
    final count = _offers.length;
    final heading = isOwner ? 'Offers ($count)' : 'Your offers ($count)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(heading),
        const SizedBox(height: AppSpacing.sm),
        if (_offers.isEmpty)
          InfoBanner(
            icon: Icons.inbox_outlined,
            message: isOwner
                ? 'No offers on this post yet.'
                : "You haven't made an offer on this post.",
          ),
        for (final offer in _offers)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _OfferCard(offer: offer, onTap: () => _openOffer(offer)),
          ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Cover carousel: one page per item, showing its cover photo.
// Tapping a cover opens that item's page.
// -----------------------------------------------------------------------------

class _CoverCarousel extends StatefulWidget {
  const _CoverCarousel({
    required this.items,
    required this.onTap,
    required this.onPageChanged,
  });

  final List<PostDetailItem> items;
  final ValueChanged<int> onTap;

  /// Tells the parent which cover is showing, so it can update the heading.
  final ValueChanged<int> onPageChanged;

  @override
  State<_CoverCarousel> createState() => _CoverCarouselState();
}

class _CoverCarouselState extends State<_CoverCarousel> {
  int _index = 0;

  void _onPageChanged(int index) {
    setState(() => _index = index);
    widget.onPageChanged(index);
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final current = items[_index];

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: SizedBox(
            height: 240,
            width: double.infinity,
            child: Stack(
              children: [
                PageView.builder(
                  itemCount: items.length,
                  onPageChanged: _onPageChanged,
                  itemBuilder: (_, i) => GestureDetector(
                    onTap: () => widget.onTap(i),
                    child: ItemPhoto(url: items[i].coverUrl, iconSize: 56),
                  ),
                ),
                Positioned(
                  top: AppSpacing.md,
                  right: AppSpacing.md,
                  child: _OverlayLabel(current.condition.label),
                ),
                Positioned(
                  bottom: AppSpacing.md,
                  left: AppSpacing.md,
                  child: _OverlayLabel(current.title),
                ),
              ],
            ),
          ),
        ),
        if (items.length > 1) ...[
          const SizedBox(height: AppSpacing.sm),
          PageDots(count: items.length, index: _index),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${_index + 1}/${items.length}',
            style: context.texts.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _OverlayLabel extends StatelessWidget {
  const _OverlayLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    // Taps pass through to the photo underneath.
    return IgnorePointer(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: context.colors.surface,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.texts.labelMedium,
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Seller card: name, rating and location, then contact.
// -----------------------------------------------------------------------------

class _SellerCard extends StatelessWidget {
  const _SellerCard({required this.owner, required this.showContact});

  final PostOwner owner;

  /// False when the viewer owns the post, so they never see their own contact.
  final bool showContact;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SellerHeader(owner: owner),
          if (showContact) ...[
            const SizedBox(height: AppSpacing.lg),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.lg),
            const SectionLabel('Contact seller'),
            const SizedBox(height: AppSpacing.md),
            _ContactBlock(phone: owner.phone),
          ],
        ],
      ),
    );
  }
}

class _SellerHeader extends StatelessWidget {
  const _SellerHeader({required this.owner});

  final PostOwner owner;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;

    return Row(
      children: [
        AppAvatar(
          name: owner.name,
          url: owner.avatarUrl,
          radius: 26,
          ringed: true,
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                owner.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: texts.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Icon(Icons.place_rounded,
                      size: 14, color: colors.onSurfaceVariant),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      owner.location,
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
        const SizedBox(width: AppSpacing.md),
        RatingChip(rating: owner.rating),
      ],
    );
  }
}

class _ContactBlock extends StatelessWidget {
  const _ContactBlock({required this.phone});

  final String? phone;

  @override
  Widget build(BuildContext context) {
    final number = phone;
    if (number == null || number.isEmpty) {
      return const InfoBanner(
        icon: Icons.lock_outline_rounded,
        message: 'Contact details are not available right now.',
      );
    }
    return ContactSection(number: number);
  }
}

// -----------------------------------------------------------------------------
// Rows, labels and offers
// -----------------------------------------------------------------------------

/// One item in the post: cover, title, condition, photo count.
class _BundleItemRow extends StatelessWidget {
  const _BundleItemRow({required this.item, required this.onTap});

  final PostDetailItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final photos = item.photoCount;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: ItemPhoto(url: item.coverUrl, iconSize: 20),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  '$photos ${photos == 1 ? 'photo' : 'photos'}',
                  style: texts.bodySmall,
                ),
              ],
            ),
          ),
          StatusChip(label: item.condition.label),
          const SizedBox(width: AppSpacing.xs),
          Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

/// One offer on this post: who it is with, status, and up to three items.
class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, required this.onTap});

  final OfferSummary offer;
  final VoidCallback onTap;

  /// Items shown in full. Any more are counted in a line below.
  static const int _maxRows = 3;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final shown = offer.offered.take(_maxRows).toList();
    final hidden = offer.offered.length - shown.length;
    final who = offer.isSent
        ? 'Your offer to ${offer.otherName}'
        : 'From ${offer.otherName}';

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  who,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleSmall,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              OfferStatusChip(offer.status),
            ],
          ),
          const SizedBox(height: 2),
          Text('Sent ${offer.createdLabel}', style: texts.bodySmall),
          const SizedBox(height: AppSpacing.md),
          if (offer.offered.isEmpty)
            Text(
              'These items are no longer available.',
              style: texts.bodySmall,
            ),
          if (offer.offered.isNotEmpty) ...[
            for (final entry in shown)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: _OfferedItemLine(entry: entry),
              ),
            if (hidden > 0)
              Text(
                '+ $hidden more ${hidden == 1 ? 'item' : 'items'}',
                style: texts.bodySmall,
              ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'View offer',
              style: texts.labelMedium
                  ?.copyWith(color: context.colors.primary),
            ),
          ),
        ],
      ),
    );
  }
}

/// One offered item: photo, title and condition.
class _OfferedItemLine extends StatelessWidget {
  const _OfferedItemLine({required this.entry});

  final OfferEntry entry;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final condition = entry.conditionLabel;

    return Row(
      children: [
        SizedBox(
          width: 44,
          height: 44,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: ItemPhoto(url: entry.url, iconSize: 18),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: texts.titleSmall,
              ),
              if (condition != null) ...[
                const SizedBox(height: 2),
                Text(condition, style: texts.bodySmall),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Bottom bar for the owner. Replaces "Make an offer".
class _OwnerBar extends StatelessWidget {
  const _OwnerBar({required this.removing, required this.onRemove});

  final bool removing;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        boxShadow: AppShadows.bar,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: OutlinedButton.icon(
            onPressed: removing ? null : onRemove,
            icon: removing
                ? SizedBox(
              height: 18,
              width: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.error,
              ),
            )
                : const Icon(Icons.remove_circle_outline),
            label: const Text('Remove post'),
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.error,
              side: BorderSide(color: colors.error),
            ),
          ),
        ),
      ),
    );
  }
}