import 'package:flutter/material.dart';

import '../models/post_details.dart';
import '../models/post_listing.dart';
import '../services/cycle_service.dart';
import '../services/post_details_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';

/// The Trade Chain page for one cycle. Shows each person in the ring, what
/// they give, and who receives it. The button proposes the trade. Everyone
/// in the chain must accept it before any item moves.
///
/// [ring] starts with the signed-in user's own post, as propose_cycle needs.
class TradeChainScreen extends StatefulWidget {
  const TradeChainScreen({
    super.key,
    required this.ring,
    required this.fromSearch,
    this.postService,
    this.cycleService,
  });

  /// Every post in the ring, the user's own post first.
  final List<PostListing> ring;

  /// True for Find Trade cycles. See TradeMatch.fromSearch.
  final bool fromSearch;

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
      );
      messenger.showSnackBar(const SnackBar(
        content: Text('Trade proposed. Everyone in the chain must accept it.'),
      ));
      navigator.popUntil((route) => route.isFirst);
      navigator.pushNamed('/trades');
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

  @override
  Widget build(BuildContext context) {
    final count = widget.ring.length;

    return Scaffold(
      appBar: AppBar(title: Text('$count-way trade')),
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
        for (var i = 0; i < details.length; i++) ...[
          _ChainStep(
            details: details[i],
            isMine: details[i].ownerId == myId,
          ),
          _Connector(
            text: 'gives to ${details[(i + 1) % details.length].owner.name}',
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(
          'The chain closes back to ${details.first.owner.name}, '
              'so every person gives and receives once.',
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

/// One person's post in the chain: owner, location, and the items they give.
class _ChainStep extends StatelessWidget {
  const _ChainStep({required this.details, required this.isMine});

  final PostDetails details;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;
    final owner = details.owner;
    final items = details.items;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(
                name: owner.name,
                url: owner.avatarUrl,
                radius: 20,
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
                      style: texts.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      owner.location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: texts.bodySmall,
                    ),
                  ],
                ),
              ),
              if (isMine)
                const StatusChip(label: 'Your post', tone: ChipTone.accent),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
              itemBuilder: (_, i) => _ItemThumb(item: items[i]),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${items.length} ${items.length == 1 ? 'item' : 'items'} · '
                '${details.conditionSummary}',
            style: texts.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// One item in a chain step: its cover photo and title.
class _ItemThumb extends StatelessWidget {
  const _ItemThumb({required this.item});

  final PostDetailItem item;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: Column(
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: ItemPhoto(url: item.coverUrl, iconSize: 22),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: context.texts.labelMedium,
          ),
        ],
      ),
    );
  }
}

/// The arrow between two steps: who receives what from the step above.
class _Connector extends StatelessWidget {
  const _Connector({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        children: [
          Icon(Icons.arrow_downward_rounded, color: colors.primary),
          const SizedBox(height: AppSpacing.xs),
          Text(
            text,
            textAlign: TextAlign.center,
            style: context.texts.bodySmall,
          ),
        ],
      ),
    );
  }
}