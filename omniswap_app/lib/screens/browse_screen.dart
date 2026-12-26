// lib/screens/browse_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';

import '../models/browse_filters.dart';
import '../models/item_condition.dart';
import '../models/post_listing.dart';
import '../navigation/omni_nav.dart';
import '../services/browse_service.dart';
import '../services/trade_service.dart' show normalizeModelKey;
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/listing_card.dart';
import '../widgets/omni_bottom_bar.dart';
import 'post_details_screen.dart';

/// Room under the grid, so the last row clears the bottom bar.
const double _bottomClearance = 110;

/// How close to the end of the grid (in pixels) the next page starts loading.
const double _loadAheadPx = 480;

/// Height of the floating controls: 32 top (clears the header curve), 52
/// search row, 12 gap, 36 pill row, 12 bottom.
const double _controlsHeight = 144;

/// Pages loaded automatically while filters hide most posts.
const int _maxAutoLoads = 6;

/// Minimum-condition choices. Null means any condition. "Poor" is left out,
/// because a minimum of Poor accepts everything, which is the same as Any.
const List<ItemCondition?> _conditionChoices = [
  null,
  ItemCondition.newItem,
  ItemCondition.likeNew,
  ItemCondition.good,
  ItemCondition.fair,
];

// -----------------------------------------------------------------------------
// Labels and icons
// -----------------------------------------------------------------------------

/// Chip label for a minimum condition, matching the item form.
String _minChipLabel(ItemCondition? c) => c == null ? 'Any' : c.label;

/// Pill label for an active minimum condition.
String _minPillLabel(ItemCondition c) =>
    c == ItemCondition.newItem ? 'New only' : 'Min: ${c.label}';

String _swapLabel(SwapMatch m) => switch (m) {
  SwapMatch.anything => 'Anything',
  SwapMatch.wantsMine => 'Wants my items',
  SwapMatch.acceptsAny => 'Accepts any item',
};

IconData _swapIcon(SwapMatch m) => switch (m) {
  SwapMatch.anything => Icons.apps_rounded,
  SwapMatch.wantsMine => Icons.favorite_border_rounded,
  SwapMatch.acceptsAny => Icons.all_inclusive_rounded,
};

String _shapeLabel(ListingShape s) => switch (s) {
  ListingShape.any => 'All',
  ListingShape.single => 'Single items',
  ListingShape.bundle => 'Bundles',
};

/// The line on a card that says which of the user's items this post takes.
String? _matchNote(SwapFit fit) =>
    fit.takes.isEmpty ? null : 'You can offer: ${fit.takes.join(' + ')}';

/// A text field with no outline, so it can sit inside a styled container.
InputDecoration _plainField({
  String? hintText,
  Widget? prefixIcon,
  Widget? suffixIcon,
  EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(vertical: 14),
}) {
  return InputDecoration(
    hintText: hintText,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 36),
    filled: false,
    isDense: true,
    contentPadding: contentPadding,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    disabledBorder: InputBorder.none,
    errorBorder: InputBorder.none,
    focusedErrorBorder: InputBorder.none,
  );
}

// -----------------------------------------------------------------------------
// Screen
// -----------------------------------------------------------------------------

class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen>
    with TabRefresh<BrowseScreen> {
  @override
  OmniTab get tab => OmniTab.browse;

  @override
  Future<void> reloadTab() => _reload();

  static const Duration _searchDelay = Duration(milliseconds: 400);

  final BrowseService _service = BrowseService();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scroll = ScrollController();

  /// Posts loaded so far, in database order. Filters are applied on top.
  final List<PostListing> _posts = [];

  /// Signed URLs for photos, keyed by storage path.
  final Map<String, String> _urlByPath = {};

  /// The search text the current results were fetched with. Highlights use
  /// this, so they always agree with the server.
  String _activeSearch = '';

  /// What the signed-in user can offer. Feeds the swap filter and the
  /// "You can offer" line on each card.
  MyStock _stock = MyStock.empty;
  bool _stockFailed = false;

  BrowseFilters _filters = const BrowseFilters();

  bool _loading = true;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  bool _hasMore = false;
  int _nextOffset = 0;
  String? _error;

  /// Automatic page loads since the last reload or filter change.
  int _autoLoads = 0;

  Timer? _debounce;

  /// Bumped on every fresh query, so late replies from an older query are ignored.
  int _requestId = 0;

  bool get _searching => _searchController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  /// Starts again from the first page. The list stays on screen until new
  /// results arrive. Your stock is read in parallel.
  Future<void> _reload() async {
    final id = ++_requestId;
    _activeSearch = _searchController.text.trim();
    _autoLoads = 0;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _loadMoreFailed = false;
      _error = null;
    });

    unawaited(_loadStock());

    try {
      final page = await _service.fetchPage(
        search: _searchController.text,
        newestFirst: _filters.newestFirst,
      );
      if (!mounted || id != _requestId) return;
      setState(() {
        _posts
          ..clear()
          ..addAll(page.posts);
        _urlByPath
          ..clear()
          ..addAll(page.urlByPath);
        _hasMore = page.hasMore;
        _nextOffset = page.nextOffset;
      });
      _fillIfShort();
    } catch (e) {
      debugPrint('Browse load failed: $e');
      if (!mounted || id != _requestId) return;
      if (_posts.isEmpty) {
        setState(() => _error = 'Could not load items.');
      } else {
        showAppMessage(
          context,
          'Could not refresh items. Pull down to try again.',
          kind: AppMessageKind.error,
        );
      }
    } finally {
      if (mounted && id == _requestId) setState(() => _loading = false);
    }
  }

  /// Reads the items the user can offer. A failure is remembered, so the
  /// screen can say so instead of claiming the user has no items.
  Future<void> _loadStock() async {
    try {
      final stock = await _service.fetchMyStock();
      if (!mounted) return;
      setState(() {
        _stock = stock;
        _stockFailed = false;
      });
    } catch (e) {
      debugPrint('Browse stock load failed: $e');
      if (mounted) setState(() => _stockFailed = true);
    }
  }

  /// Adds the next page to the end of the list.
  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;

    final id = _requestId;
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });

    try {
      final page = await _service.fetchPage(
        search: _searchController.text,
        newestFirst: _filters.newestFirst,
        offset: _nextOffset,
      );
      if (!mounted || id != _requestId) return;

      // A post can appear on two pages if it was added while scrolling.
      final known = {for (final post in _posts) post.postId};
      setState(() {
        for (final post in page.posts) {
          if (known.add(post.postId)) _posts.add(post);
        }
        _urlByPath.addAll(page.urlByPath);
        _hasMore = page.hasMore;
        _nextOffset = page.nextOffset;
      });
      _fillIfShort();
    } catch (e) {
      debugPrint('Browse load more failed: $e');
      if (!mounted || id != _requestId) return;
      setState(() => _loadMoreFailed = true);
    } finally {
      if (mounted && id == _requestId) {
        setState(() => _loadingMore = false);
      }
    }
  }

  /// When the grid is too short to scroll, the user cannot reach the next
  /// page. Filters often hide most posts, so this keeps loading, up to
  /// [_maxAutoLoads] times, before it shows a button instead.
  void _fillIfShort() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasMore || _loading || _loadingMore) return;
      if (_loadMoreFailed || !_scroll.hasClients) return;
      if (_autoLoads >= _maxAutoLoads) return;
      final short = _scroll.position.maxScrollExtent <= _loadAheadPx;
      if (!short) return;
      _autoLoads++;
      _loadMore();
    });
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - _loadAheadPx) {
      _loadMore();
    }
  }

  // ---------------------------------------------------------------------------
  // Search, filters and images
  // ---------------------------------------------------------------------------

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(_searchDelay, _reload);
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    _reload();
  }

  /// Applies new filters. A sort change needs a fresh query from the server.
  /// Everything else only changes which loaded posts are shown.
  void _applyFilters(BrowseFilters next) {
    final sortChanged = next.newestFirst != _filters.newestFirst;
    _autoLoads = 0;
    setState(() => _filters = next);
    if (sortChanged) {
      _reload();
    } else {
      _fillIfShort();
    }
  }

  Future<void> _openFilters() async {
    final next = await showModalBottomSheet<BrowseFilters>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => _FilterSheet(initial: _filters, stock: _stock),
    );
    if (next == null || !mounted) return;
    _applyFilters(next);
  }

  void _openPost(PostListing post) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PostDetailsScreen(postId: post.postId),
      ),
    );
  }

  void _onTab(OmniTab tab) {
    OmniNav.goToTab(context, tab, current: OmniTab.browse);
  }

  String? _urlFor(PostListing post) {
    final path = post.coverPath;
    return path == null ? null : _urlByPath[path];
  }

  /// The signed URL of one item's first photo.
  String? _imageFor(PostedItem item) {
    if (item.photos.isEmpty) return null;
    return _urlByPath[item.photos.first];
  }

  /// The item of [post] that the active search matched, or null. It uses the
  /// same two rules as browse_post_ids: the text, and the key without spaces
  /// or symbols. The first matching item wins.
  PostedItem? _matchedItem(PostListing post) {
    final term = _activeSearch.toLowerCase();
    if (term.isEmpty) return null;
    final key = normalizeModelKey(term);

    for (final item in post.items) {
      if (item.title.toLowerCase().contains(term) ||
          item.modelName.toLowerCase().contains(term) ||
          (key.isNotEmpty && item.modelKey.contains(key))) {
        return item;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final matches = applyBrowseFilters(_posts, _filters, _stock);

    return OmniScaffold(
      appBar: const OmniAppBar(title: Text('Browse'), isRoot: true),
      body: RefreshIndicator(
        onRefresh: _reload,
        edgeOffset: kHeaderCurveDepth + AppSpacing.sm,
        child: _buildScroll(matches),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.pushNamed(context, '/add-item'),
        child: const Icon(Icons.add, size: 30),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: OmniBottomBar(
        selected: OmniTab.browse,
        onSelect: _onTab,
      ),
    );
  }

  /// One scroll view. The controls form a floating app bar that slides away
  /// on scroll down and returns on scroll up.
  Widget _buildScroll(List<PostMatch> matches) {
    final colors = context.colors;

    return CustomScrollView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverAppBar(
          toolbarHeight: 0,
          automaticallyImplyLeading: false,
          primary: false,
          floating: true,
          snap: true,
          elevation: 0,
          scrolledUnderElevation: 4,
          backgroundColor: colors.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          shadowColor: colors.shadow.withValues(alpha: 0.18),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(_controlsHeight),
            child: _buildControls(matches.length),
          ),
        ),
        ..._contentSlivers(matches),
      ],
    );
  }

  Widget _buildControls(int shown) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xxl,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: _SearchBox(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    onSubmitted: (_) {
                      _debounce?.cancel();
                      _reload();
                    },
                    onClear: _clearSearch,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              _FilterButton(
                activeCount: _filters.activeCount,
                onTap: _openFilters,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: 36,
            child: _buildPills(shown),
          ),
        ],
      ),
    );
  }

  /// A horizontal row: the result count, the sort, one removable pill per
  /// active filter, and a Clear pill.
  Widget _buildPills(int shown) {
    final texts = context.texts;
    final colors = context.colors;
    final f = _filters;

    final chips = <Widget>[
      Center(
        child: Text(
          _countLabel(shown),
          style: texts.labelMedium?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      PopupMenuButton<bool>(
        tooltip: 'Sort posts',
        initialValue: f.newestFirst,
        onSelected: (value) =>
            _applyFilters(_filters.copyWith(newestFirst: value)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        itemBuilder: (_) => [
          _sortItem(true, 'Newest first'),
          _sortItem(false, 'Oldest first'),
        ],
        child: _FilterPill(
          label: f.newestFirst ? 'Newest first' : 'Oldest first',
          icon: Icons.swap_vert_rounded,
          trailingIcon: Icons.keyboard_arrow_down_rounded,
        ),
      ),
      if (f.swapMatch != SwapMatch.anything)
        _FilterPill(
          label: _swapLabel(f.swapMatch),
          icon: _swapIcon(f.swapMatch),
          active: true,
          onRemove: () =>
              _applyFilters(_filters.copyWith(swapMatch: SwapMatch.anything)),
        ),
      if (f.minCondition != null)
        _FilterPill(
          label: _minPillLabel(f.minCondition!),
          icon: Icons.verified_outlined,
          active: true,
          onRemove: () =>
              _applyFilters(_filters.copyWith(clearCondition: true)),
        ),
      if (f.shape != ListingShape.any)
        _FilterPill(
          label: _shapeLabel(f.shape),
          icon: f.shape == ListingShape.bundle
              ? Icons.layers_rounded
              : Icons.sell_outlined,
          active: true,
          onRemove: () =>
              _applyFilters(_filters.copyWith(shape: ListingShape.any)),
        ),
      if (f.hasActive)
        _FilterPill(
          label: 'Clear',
          icon: Icons.close_rounded,
          onTap: () => _applyFilters(f.cleared()),
        ),
    ];

    return ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: chips.length,
      separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
      itemBuilder: (_, i) => chips[i],
    );
  }

  PopupMenuItem<bool> _sortItem(bool value, String label) {
    final selected = _filters.newestFirst == value;
    return PopupMenuItem<bool>(
      value: value,
      child: Row(
        children: [
          SizedBox(
            width: 22,
            child: selected
                ? Icon(
              Icons.check_rounded,
              size: 18,
              color: context.colors.primary,
            )
                : null,
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(label),
        ],
      ),
    );
  }

  /// "24 posts", or "24+ posts" when more pages exist.
  String _countLabel(int shown) {
    if (_loading && _posts.isEmpty) return 'Loading...';
    final plus = _hasMore ? '+' : '';
    final noun = shown == 1 && !_hasMore ? 'post' : 'posts';
    return '$shown$plus $noun';
  }

  // ---------------------------------------------------------------------------
  // Content
  // ---------------------------------------------------------------------------

  List<Widget> _contentSlivers(List<PostMatch> matches) {
    // First load: skeleton cards that match the grid's shape.
    if (_loading && _posts.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            0,
          ),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: AppSpacing.md,
              crossAxisSpacing: AppSpacing.md,
              childAspectRatio: AppSizes.gridAspectRatio,
            ),
            itemCount: 6,
            itemBuilder: (_, __) => const _SkeletonCard(),
          ),
        ),
      ];
    }

    final error = _error;
    if (error != null && _posts.isEmpty) {
      return [_fill(ErrorState(message: error, onRetry: _reload))];
    }

    if (matches.isEmpty) {
      // Filters hid every loaded post. More pages may match, or the swap
      // filter is still waiting for the user's items. Keep looking instead
      // of showing an empty state too early.
      final waitingForStock = _filters.swapMatch == SwapMatch.wantsMine &&
          !_stock.loaded &&
          !_stockFailed;
      final morePagesMayMatch =
          _hasMore && _autoLoads < _maxAutoLoads && !_loadMoreFailed;

      if (_loadingMore || waitingForStock || morePagesMayMatch) {
        return [_fill(const _ScanningNotice())];
      }
      return [_fill(_emptyView())];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          0,
        ),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: AppSpacing.md,
            crossAxisSpacing: AppSpacing.md,
            childAspectRatio: AppSizes.gridAspectRatio,
          ),
          itemCount: matches.length,
          itemBuilder: (_, i) {
            final match = matches[i];
            final post = match.post;
            final hit = _matchedItem(post);
            return ListingCard(
              post: post,
              featured: hit,
              imageUrl: hit != null ? _imageFor(hit) : _urlFor(post),
              matchNote: _matchNote(match.fit),
              onTap: () => _openPost(post),
            );
          },
        ),
      ),
      SliverToBoxAdapter(child: _buildFooter()),
      const SliverToBoxAdapter(child: SizedBox(height: _bottomClearance)),
    ];
  }

  Widget _fill(Widget child) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(child: child),
    );
  }

  Widget _emptyView() {
    final f = _filters;
    final searching = _searching;
    final filtered = f.hasActive;
    final needsStock = f.swapMatch == SwapMatch.wantsMine;

    final String message;
    if (needsStock && _stockFailed) {
      message = 'Could not load your items. Pull down to try again.';
    } else if (needsStock && _stock.loaded && _stock.isEmpty) {
      message = 'Add an item to your inventory to see posts that want it.';
    } else if (searching && filtered) {
      message = 'No posts match this search and these filters.';
    } else if (searching) {
      message = 'No items match your search.';
    } else if (filtered) {
      message = 'No posts match these filters yet.';
    } else {
      message = 'No items posted yet.';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        EmptyState(
          icon: searching || filtered
              ? Icons.search_off_rounded
              : Icons.inventory_2_outlined,
          message: message,
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            if (needsStock && _stock.loaded && _stock.isEmpty && !_stockFailed)
              OutlinedButton(
                onPressed: () => Navigator.pushNamed(context, '/add-item'),
                child: const Text('Add an item'),
              ),
            if (searching)
              TextButton(
                onPressed: _clearSearch,
                child: const Text('Clear search'),
              ),
            if (filtered)
              TextButton(
                onPressed: () => _applyFilters(f.cleared()),
                child: const Text('Clear filters'),
              ),
            if (_hasMore)
              OutlinedButton(
                onPressed: _loadMore,
                child: const Text('Load more posts'),
              ),
          ],
        ),
      ],
    );
  }

  /// The end of the list: a spinner while a page loads, a retry when a page
  /// fails, a button once automatic loading stops, or a closing line.
  Widget _buildFooter() {
    final texts = context.texts;
    final muted = context.colors.onSurfaceVariant;

    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadMoreFailed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Column(
          children: [
            Text(
              'Could not load more posts.',
              style: texts.bodySmall?.copyWith(color: muted),
            ),
            TextButton(onPressed: _loadMore, child: const Text('Retry')),
          ],
        ),
      );
    }

    if (!_hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Text(
          "You've seen every post for now.",
          textAlign: TextAlign.center,
          style: texts.bodySmall?.copyWith(color: muted),
        ),
      );
    }

    if (_autoLoads >= _maxAutoLoads) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Center(
          child: OutlinedButton(
            onPressed: _loadMore,
            child: const Text('Load more posts'),
          ),
        ),
      );
    }

    return const SizedBox(height: AppSpacing.lg);
  }
}

// -----------------------------------------------------------------------------
// Search
// -----------------------------------------------------------------------------

/// A pill-shaped search field. A clear button appears once there is text.
class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hasText = controller.text.isNotEmpty;

        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: colors.outlineVariant),
            boxShadow: AppShadows.card,
          ),
          child: TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            cursorColor: colors.primary,
            style: texts.bodyLarge,
            decoration: _plainField(
              hintText: 'Search items or wants',
              prefixIcon: Padding(
                padding: const EdgeInsets.only(left: AppSpacing.md),
                child: Icon(Icons.search_rounded, color: colors.primary),
              ),
              suffixIcon: hasText
                  ? IconButton(
                tooltip: 'Clear search',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.close_rounded,
                  color: colors.onSurfaceVariant,
                ),
                onPressed: onClear,
              )
                  : null,
            ),
          ),
        );
      },
    );
  }
}

/// The filter button. Filled with the brand blue while filters are active,
/// with a yellow badge showing how many.
class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.activeCount, required this.onTap});

  final int activeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final active = activeCount > 0;

    return SizedBox(
      width: 52,
      height: 52,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Tooltip(
            message: 'Filters',
            child: Material(
              color: active ? colors.primary : colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                side: BorderSide(
                  color: active ? colors.primary : colors.outlineVariant,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Center(
                  child: Icon(
                    Icons.tune_rounded,
                    color: active ? colors.onPrimary : colors.primary,
                  ),
                ),
              ),
            ),
          ),
          if (active)
            Positioned(
              top: -6,
              right: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.secondary,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(color: colors.surface, width: 2),
                ),
                child: Text(
                  '$activeCount',
                  style: texts.labelMedium?.copyWith(
                    color: colors.onSecondary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A pill in the filter row. It can be a button, a removable filter (×), or
/// both.
class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    this.icon,
    this.trailingIcon,
    this.active = false,
    this.onTap,
    this.onRemove,
  });

  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool active;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final foreground = active ? colors.primary : colors.onSurface;
    final background = active ? colors.primaryContainer : colors.surface;
    final border = active
        ? colors.primary.withValues(alpha: 0.45)
        : colors.outlineVariant;
    final remove = onRemove;

    final content = Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.md,
        right: remove == null ? AppSpacing.md : AppSpacing.xs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: foreground),
            const SizedBox(width: AppSpacing.xs),
          ],
          Text(
            label,
            style: texts.labelMedium?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (trailingIcon != null) ...[
            const SizedBox(width: AppSpacing.xs),
            Icon(trailingIcon, size: 18, color: foreground),
          ],
          if (remove != null) ...[
            const SizedBox(width: AppSpacing.xs),
            InkResponse(
              onTap: remove,
              radius: 16,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: foreground.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.close_rounded, size: 12, color: foreground),
              ),
            ),
          ],
        ],
      ),
    );

    return Material(
      color: background,
      shape: StadiumBorder(side: BorderSide(color: border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: 36,
          child: Center(child: content),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Filter sheet
// -----------------------------------------------------------------------------

/// Edits a copy of the filters. Nothing changes until "Apply filters".
///
/// Three groups, each one choice:
///   Show       what the post needs from you (swap match)
///   Condition  the lowest condition every item may have
///   Listing    single items, bundles, or both
///
/// Sort is not repeated here, because the pill row already has a sort menu.
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial, required this.stock});

  final BrowseFilters initial;
  final MyStock stock;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late BrowseFilters _draft;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    // "Wants my items" needs stock. Without it, the saved choice is dropped.
    _draft = initial.swapMatch == SwapMatch.wantsMine && widget.stock.isEmpty
        ? initial.copyWith(swapMatch: SwapMatch.anything)
        : initial;
  }

  /// One line that explains the selected swap option. It changes with the
  /// choice, so the user never has to guess what a chip means.
  String get _swapHint {
    final stock = widget.stock;
    return switch (_draft.swapMatch) {
      SwapMatch.anything => 'Every post, whatever your items are.',
      SwapMatch.wantsMine when !stock.loaded => 'Loading your items...',
      SwapMatch.wantsMine when stock.isEmpty =>
      'Add items to your inventory to use this.',
      SwapMatch.wantsMine =>
      'Posts that ask for items you hold now. A bundle needs every item in it.',
      SwapMatch.acceptsAny =>
      'Posts that take any of your items, even ones they did not list.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final d = _draft;
    final stock = widget.stock;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(Icons.tune_rounded, color: colors.primary),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Filters',
                    style: texts.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _draft = _draft.cleared()),
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            // Show
            _SheetSection(
              title: 'Show posts',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final m in SwapMatch.values)
                        _Choice(
                          label: _swapLabel(m),
                          icon: _swapIcon(m),
                          selected: d.swapMatch == m,
                          enabled: m != SwapMatch.wantsMine || !stock.isEmpty,
                          onTap: () => setState(
                                () => _draft = _draft.copyWith(swapMatch: m),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(_swapHint, style: texts.bodySmall),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            // Condition
            _SheetSection(
              title: 'Minimum condition',
              hint: 'Every item in the post must be at least this good. '
                  'A bundle is judged by its weakest item.',
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final c in _conditionChoices)
                    _Choice(
                      label: _minChipLabel(c),
                      selected: d.minCondition == c,
                      onTap: () => setState(
                            () => _draft = _draft.copyWith(
                          minCondition: c,
                          clearCondition: c == null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            // Listing
            _SheetSection(
              title: 'Listing',
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<ListingShape>(
                  segments: const [
                    ButtonSegment<ListingShape>(
                      value: ListingShape.any,
                      label: Text('All'),
                    ),
                    ButtonSegment<ListingShape>(
                      value: ListingShape.single,
                      label: Text('Single'),
                      icon: Icon(Icons.sell_outlined, size: 16),
                    ),
                    ButtonSegment<ListingShape>(
                      value: ListingShape.bundle,
                      label: Text('Bundles'),
                      icon: Icon(Icons.layers_rounded, size: 16),
                    ),
                  ],
                  selected: {d.shape},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) => setState(
                        () => _draft = _draft.copyWith(shape: selection.first),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),

            ElevatedButton(
              onPressed: () => Navigator.pop(context, d),
              child: const Text('Apply filters'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A titled group in the filter sheet, with an optional explanation.
class _SheetSection extends StatelessWidget {
  const _SheetSection({required this.title, required this.child, this.hint});

  final String title;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final note = hint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(title),
        if (note != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(note, style: texts.bodySmall),
        ],
        const SizedBox(height: AppSpacing.sm),
        child,
      ],
    );
  }
}

/// A single-choice chip with the same look as the condition picker on the
/// item form: a yellow fill with dark text when selected.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final glyph = icon;

    return ChoiceChip(
      avatar: glyph == null
          ? null
          : Icon(
        glyph,
        size: 16,
        color: selected ? colors.onSecondary : colors.onSurfaceVariant,
      ),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: enabled ? (_) => onTap() : null,
      selectedColor: colors.secondary,
      backgroundColor: colors.surface,
      disabledColor: colors.surfaceContainerHighest,
      side: BorderSide(
        color: selected ? colors.secondary : colors.outline,
      ),
      labelStyle: texts.bodyMedium?.copyWith(
        color: selected ? colors.onSecondary : colors.onSurface,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Loading and empty visuals
// -----------------------------------------------------------------------------

/// A placeholder with the same shape as a listing card. It pulses softly.
class _SkeletonCard extends StatefulWidget {
  const _SkeletonCard();

  @override
  State<_SkeletonCard> createState() => _SkeletonCardState();
}

class _SkeletonCardState extends State<_SkeletonCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(
        CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
      ),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: 0.7,
              child: Container(
                height: 12,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: 0.45,
              child: Container(
                height: 10,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
        ),
      ),
    );
  }
}

/// Shown while automatic loading looks for posts that match the filters.
class _ScanningNotice extends StatelessWidget {
  const _ScanningNotice();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: colors.primary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Looking through more posts...',
          style: texts.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}