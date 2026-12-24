import 'package:flutter/material.dart';

import '../models/post_details.dart';
import '../models/post_listing.dart';
import '../services/cycle_service.dart';
import '../services/post_details_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/contact_section.dart';
import 'offer_item_detail_screen.dart';
import '../navigation/omni_nav.dart';

/// The Trade Chain page for one cycle, shown before the proposal is sent.
///
/// Each step is one person's post: their details, every item they give
/// (tap to open the item page), and their contact. The chain order starts
/// with the signed-in user's own post, as propose_cycle needs.
class TradeChainScreen extends StatefulWidget {
  const TradeChainScreen({
    super.key,
    required this.ring,
    required this.fromSearch,
    this.wantKey,
    this.postService,
    this.cycleService,
  });

  /// Every post in the ring, the user's own post first.
  final List<PostListing> ring;

  /// True for Find Trade cycles. See TradeMatch.fromSearch.
  final bool fromSearch;

  /// The normalised searched item. Needed for Find Trade cycles.
  final String? wantKey;

  /// Optional, so tests can inject fake services.
  final PostDetailsService? postService;
  final CycleService? cycleService;

  @override
  State<TradeChainScreen> createState() => _TradeChainScreenState();
}

class _TradeChainScreenState extends State<TradeChainScreen> {
  late final PostDetailsService _posts;
  late final CycleService _cycles;

  /// Full details of each post, in ring order. Null until loaded.
  List<PostDetails>? _details;
  bool _loading = true;
  String? _error;
  bool _proposing = false;

  @override
  void initState() {
    super.initState();
    _posts = widget.postService ?? PostDetailsService();
    _cycles = widget.cycleService ?? CycleService();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final loaded = await Future.wait([
        for (final post in widget.ring) _posts.fetchPost(post.postId),
      ]);
      if (!mounted) return;

      if (loaded.any((d) => d == null)) {
        setState(() {
          _details = null;
          _error = 'One of these posts is no longer available. '
              'Go back and search again.';
        });
      } else {
        setState(() => _details = [for (final d in loaded) d!]);
      }
    } catch (e) {
      debugPrint('Trade chain load failed: $e');
      if (!mounted) return;
      setState(() {
        _details = null;
        _error = 'Could not load this trade chain.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Proposes the cycle, then goes to the Trades tab, where the proposal
  /// waits for everyone's answer.
  Future<void> _propose() async {
    if (_proposing) return;
    setState(() => _proposing = true);

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await _cycles.proposeCycle(
        ring: widget.ring,
        fromSearch: widget.fromSearch,
        wantedKey: widget.wantKey,
      );
      messenger.showSnackBar(const SnackBar(
        content: Text('Trade proposed. Everyone in the chain must accept it.'),
      ));
      navigator.pushNamedAndRemoveUntil<Object?>(
        '/trades',
            (route) => route.isFirst,
        arguments: OmniNav.tabArgument,
      );
    } on CycleException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
        content: Text('Could not propose the trade. Please try again.'),
      ));
    } finally {
      if (mounted) setState(() => _proposing = false);
    }
  }

  /// Opens one item's full page. Previous and Next move through that post's items.
  void _openItem(PostDetails post, int index, String? myId) {
    final mine = post.ownerId == myId;
    final fromInventory = post.postId.startsWith(PostListing.inventoryLegPrefix);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OfferItemDetailScreen(
          items: post.items,
          initialIndex: index,
          subtitle: mine
              ? (fromInventory ? 'Your item' : 'Your post')
              : "From ${post.owner.name}'s post",
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.ring.length;

    return OmniScaffold(
      appBar: OmniAppBar(title: Text('$count-way trade')),
      body: _buildBody(),
      bottomNavigationBar: _buildBar(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null) {
      return ErrorState(message: error, onRetry: _load);
    }
    final details = _details;
    if (details == null) return const SizedBox.shrink();

    final myId = _posts.currentUserId;
    final n = details.length;
    final itemTotal = details.fold<int>(0, (sum, d) => sum + d.items.length);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const InfoBanner(
          icon: Icons.info_outline_rounded,
          message: 'Each person gives their post to the next person in the '
              'chain. Everyone must accept before any item moves.',
        ),
        if (widget.fromSearch) ...[
          const SizedBox(height: AppSpacing.md),
          const InfoBanner(
            icon: Icons.search_rounded,
            message: 'You searched for an item in the last post of this '
                'chain, so you accept that post.',
            highlighted: true,
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Text(
          '$n people · $itemTotal ${itemTotal == 1 ? 'item' : 'items'} in total',
          style: context.texts.labelMedium
              ?.copyWith(color: context.colors.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.md),
        for (var i = 0; i < n; i++) ...[
          _ChainStep(
            details: details[i],
            giveLabel: details[(i + 1) % n].ownerId == myId
                ? 'Gives to you'
                : 'Gives to ${details[(i + 1) % n].owner.name}',
            isMine: details[i].ownerId == myId,
            onOpenItem: (index) => _openItem(details[i], index, myId),
          ),
          if (i < n - 1) const _Connector(),
        ],
        const SizedBox(height: AppSpacing.lg),
        Text(
          'The chain closes back to ${details.first.owner.name}, so every '
              'person gives and receives once.',
          textAlign: TextAlign.center,
          style: context.texts.bodySmall,
        ),
      ],
    );
  }

  Widget _buildBar() {
    final colors = context.colors;
    final ready = !_loading && _details != null && !_proposing;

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
          child: ElevatedButton(
            onPressed: ready ? _propose : null,
            child: _proposing
                ? SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colors.onSecondary,
              ),
            )
                : Text('Propose trade (${widget.ring.length} people)'),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Widgets
// -----------------------------------------------------------------------------

/// One person's step in the chain: who they are, what they give, and how to
/// reach them. The step for the signed-in user has no contact section.
class _ChainStep extends StatelessWidget {
  const _ChainStep({
    required this.details,
    required this.giveLabel,
    required this.isMine,
    required this.onOpenItem,
  });

  final PostDetails details;

  /// "Gives to Ali" or "Gives to you".
  final String giveLabel;
  final bool isMine;

  /// Called with the index of the tapped item in [details.items].
  final ValueChanged<int> onOpenItem;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final items = details.items;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _OwnerHeader(owner: details.owner, isMine: isMine),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(child: SectionLabel(giveLabel)),
              Text(
                '${items.length} ${items.length == 1 ? 'item' : 'items'} · '
                    '${details.conditionSummary}',
                style: texts.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _ItemRow(
                item: items[i],
                onTap: () => onOpenItem(i),
              ),
            ),
          if (!isMine) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.lg),
            const SectionLabel('Contact'),
            const SizedBox(height: AppSpacing.md),
            _ContactBlock(owner: details.owner),
          ],
        ],
      ),
    );
  }
}

/// Avatar, name, location, and rating (or a "Your post" chip).
class _OwnerHeader extends StatelessWidget {
  const _OwnerHeader({required this.owner, required this.isMine});

  final PostOwner owner;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;

    return Row(
      children: [
        AppAvatar(
          name: owner.name,
          url: owner.avatarUrl,
          radius: 24,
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
        const SizedBox(width: AppSpacing.sm),
        isMine
            ? const StatusChip(label: 'Yours', tone: ChipTone.accent)
            : RatingChip(rating: owner.rating),
      ],
    );
  }
}

/// One item of a post: photo, title, condition and photo count. Tapping it
/// opens the full item page, the same as in offers.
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

/// The owner's WhatsApp number, with copy, call and WhatsApp buttons.
class _ContactBlock extends StatelessWidget {
  const _ContactBlock({required this.owner});

  final PostOwner owner;

  @override
  Widget build(BuildContext context) {
    final phone = owner.phone;
    if (phone == null || phone.isEmpty) {
      return const InfoBanner(
        icon: Icons.lock_outline_rounded,
        message: 'Contact details are not available right now.',
      );
    }
    return ContactSection(
      number: phone,
      whatsappMessage:
      'Hi ${owner.name}, I am contacting you about our OmniSwap trade.',
    );
  }
}

/// The arrow between two steps.
class _Connector extends StatelessWidget {
  const _Connector();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Center(
        child: Icon(
          Icons.arrow_downward_rounded,
          color: context.colors.primary,
        ),
      ),
    );
  }
}