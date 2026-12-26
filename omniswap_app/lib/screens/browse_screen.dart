// lib/screens/browse_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';

import '../models/item_condition.dart';
import '../models/post_listing.dart';
import '../navigation/omni_nav.dart';
import '../services/browse_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/listing_card.dart';
import '../widgets/omni_bottom_bar.dart';
import 'post_details_screen.dart';

/// Room under the grid, so the last row clears the bottom bar.
const double _bottomClearance = 110;

/// How close to the end of the grid (in pixels) the next page starts loading.
const double _loadAheadPx = 480;

/// Height of the floating controls: 32 top (clears the header curve),
/// 52 search row, 12 gap, 36 filter pills, 12 bottom.
const double _controlsHeight = 144;

/// Pages loaded automatically while filters hide most posts. After this,
/// the screen shows a "Load more" button instead.
const int _maxAutoLoads = 6;

/// How a listing is shaped.
enum ListingType { any, single, bundle }

/// Everything the user can filter or sort by. Sort runs on the server.
/// The other filters run on the posts already loaded.
class BrowseFilters {
  const BrowseFilters({
    this.newestFirst = true,
    this.type = ListingType.any,
    this.conditions = const <ItemCondition>{},
    this.openToOffers = false,
  });

  final bool newestFirst;
  final ListingType type;

  /// Posts with at least one item in one of these conditions. Empty means any.
  final Set<ItemCondition> conditions;

  /// Only posts that accept items they did not list.
  final bool openToOffers;

  /// How many filter groups are set. Sort is not counted.
  int get activeCount =>
      (type == ListingType.any ? 0 : 1) +
          (conditions.isEmpty ? 0 : 1) +
          (openToOffers ? 1 : 0);

  bool get hasActive => activeCount > 0;

  bool matches(PostListing post) {
    switch (type) {
      case ListingType.single:
        if (post.isBundle) return false;
      case ListingType.bundle:
        if (!post.isBundle) return false;
      case ListingType.any:
        break;
    }

    if (openToOffers && !post.acceptsOutsideWants) return false;

    if (conditions.isNotEmpty) {
      final keys = {for (final c in conditions) c.dbValue};
      if (!post.items.any((item) => keys.contains(item.condition))) {
        return false;
      }
    }
    return true;
  }

  BrowseFilters copyWith({
    bool? newestFirst,
    ListingType? type,
    Set<ItemCondition>? conditions,
    bool? openToOffers,
  }) {
    return BrowseFilters(
      newestFirst: newestFirst ?? this.newestFirst,
      type: type ?? this.type,
      conditions: conditions ?? this.conditions,
      openToOffers: openToOffers ?? this.openToOffers,
    );
  }
}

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

  /// Signed URLs for cover photos, keyed by storage path.
  final Map<String, String> _urlByPath = {};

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

  List<PostListing> get _visible => [
    for (final post in _posts)
      if (_filters.matches(post)) post,
  ];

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
  /// results arrive.
  Future<void> _reload() async {
    final id = ++_requestId;
    _autoLoads = 0;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _loadMoreFailed = false;
      _error = null;
    });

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
  /// page. This loads it, up to [_maxAutoLoads] times. Filters often hide
  /// most posts, so this keeps the screen from looking empty.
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
  // Search and filters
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
      builder: (_) => _FilterSheet(initial: _filters),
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

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final visible = _visible;

    return OmniScaffold(
      appBar: const OmniAppBar(title: Text('Browse'), isRoot: true),
      body: RefreshIndicator(
        onRefresh: _reload,
        edgeOffset: kHeaderCurveDepth + AppSpacing.sm,
        child: _buildScroll(visible),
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

  /// One scroll view for everything. The controls form a floating app bar:
  /// they slide away when the user scrolls down and snap back on scroll up.
  Widget _buildScroll(List<PostListing> visible) {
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
            child: _buildControls(visible.length),
          ),
        ),
        ..._contentSlivers(visible),
      ],
    );
  }

  Widget _buildControls(int shownCount) {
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
            child: _buildPills(shownCount),
          ),
        ],
      ),
    );
  }

  /// A horizontal row: the result count, the sort, and one removable pill
  /// for each active filter.
  Widget _buildPills(int shownCount) {
    final texts = context.texts;
    final colors = context.colors;
    final f = _filters;

    final chips = <Widget>[
      Center(
        child: Text(
          _countLabel(shownCount),
          style: texts.labelMedium?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      PopupMenuButton<bool>(
        tooltip: 'Sort posts',
        initialValue: f.newestFirst,
        onSelected: (value) => _applyFilters(_filters.copyWith(newestFirst: value)),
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
      if (f.type != ListingType.any)
        _FilterPill(
          label: f.type == ListingType.bundle ? 'Bundles' : 'Single items',
          active: true,
          onRemove: () =>
              _applyFilters(_filters.copyWith(type: ListingType.any)),
        ),
      if (f.conditions.isNotEmpty)
        _FilterPill(
          label: _conditionLabel(f.conditions),
          active: true,
          onRemove: () => _applyFilters(
            _filters.copyWith(conditions: const <ItemCondition>{}),
          ),
        ),
      if (f.openToOffers)
        _FilterPill(
          label: 'Open to offers',
          icon: Icons.swap_horiz_rounded,
          active: true,
          onRemove: () =>
              _applyFilters(_filters.copyWith(openToOffers: false)),
        ),
      if (f.hasActive)
        _FilterPill(
          label: 'Clear',
          icon: Icons.close_rounded,
          onTap: () => _applyFilters(BrowseFilters(newestFirst: f.newestFirst)),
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

  static String _conditionLabel(Set<ItemCondition> conditions) {
    final labels = [
      for (final c in ItemCondition.values)
        if (conditions.contains(c)) c.label,
    ];
    return labels.length <= 2 ? labels.join(', ') : '${labels.length} conditions';
  }

  // ---------------------------------------------------------------------------
  // Content
  // ---------------------------------------------------------------------------

  List<Widget> _contentSlivers(List<PostListing> visible) {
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

    // Filters hid everything on the pages loaded so far, and more pages may
    // match. Keep searching instead of showing an empty state too early.
    if (visible.isEmpty) {
      if (_loadingMore ||
          (_hasMore && _autoLoads < _maxAutoLoads && !_loadMoreFailed)) {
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
          itemCount: visible.length,
          itemBuilder: (_, i) {
            final post = visible[i];
            return ListingCard(
              post: post,
              imageUrl: _urlFor(post),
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
    final searching = _searching;
    final filtered = _filters.hasActive;

    final String message;
    if (searching && filtered) {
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
            if (searching)
              TextButton(onPressed: _clearSearch, child: const Text('Clear search')),
            if (filtered)
              TextButton(
                onPressed: () =>
                    _applyFilters(BrowseFilters(newestFirst: _filters.newestFirst)),
                child: const Text('Clear filters'),
              ),
            if (_hasMore)
              OutlinedButton(onPressed: _loadMore, child: const Text('Load more posts')),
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

/// A pill-shaped search field with a soft shadow. The search icon uses the
/// brand colour, and a clear button appears as soon as there is text.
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

/// The filter button. Filled with the brand blue when filters are active,
/// with a yellow count badge.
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

/// A pill for the filter row. It can be a button (tap), a removable filter
/// (× removes it), or both.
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
    final tap = onTap;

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
        onTap: tap,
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
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});

  final BrowseFilters initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late BrowseFilters _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final d = _draft;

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
                    'Filter posts',
                    style: texts.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _draft = const BrowseFilters()),
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            const SectionLabel('Sort by'),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('Newest first'),
                    icon: Icon(Icons.arrow_downward_rounded, size: 16),
                  ),
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('Oldest first'),
                    icon: Icon(Icons.arrow_upward_rounded, size: 16),
                  ),
                ],
                selected: {d.newestFirst},
                showSelectedIcon: false,
                onSelectionChanged: (selection) => setState(
                      () => _draft = _draft.copyWith(newestFirst: selection.first),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            const SectionLabel('Listing type'),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ListingType>(
                segments: const [
                  ButtonSegment<ListingType>(
                    value: ListingType.any,
                    label: Text('All'),
                  ),
                  ButtonSegment<ListingType>(
                    value: ListingType.single,
                    label: Text('Single'),
                    icon: Icon(Icons.sell_outlined, size: 16),
                  ),
                  ButtonSegment<ListingType>(
                    value: ListingType.bundle,
                    label: Text('Bundles'),
                    icon: Icon(Icons.layers_rounded, size: 16),
                  ),
                ],
                selected: {d.type},
                showSelectedIcon: false,
                onSelectionChanged: (selection) => setState(
                      () => _draft = _draft.copyWith(type: selection.first),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            Row(
              children: [
                const Expanded(child: SectionLabel('Item condition')),
                if (d.conditions.isNotEmpty)
                  Text(
                    '${d.conditions.length} selected',
                    style: texts.labelMedium?.copyWith(color: colors.primary),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final condition in ItemCondition.values)
                  FilterChip(
                    label: Text(condition.label),
                    selected: d.conditions.contains(condition),
                    showCheckmark: true,
                    checkmarkColor: colors.primary,
                    selectedColor: colors.primaryContainer,
                    backgroundColor: colors.surface,
                    side: BorderSide(
                      color: d.conditions.contains(condition)
                          ? colors.primary
                          : colors.outline,
                    ),
                    labelStyle: texts.bodyMedium?.copyWith(
                      color: d.conditions.contains(condition)
                          ? colors.primary
                          : colors.onSurface,
                      fontWeight: d.conditions.contains(condition)
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                    onSelected: (on) {
                      final next = {..._draft.conditions};
                      if (on) {
                        next.add(condition);
                      } else {
                        next.remove(condition);
                      }
                      setState(() => _draft = _draft.copyWith(conditions: next));
                    },
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),

            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      Icons.swap_horiz_rounded,
                      size: 18,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Open to other offers', style: texts.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          'Only posts that accept items they did not list',
                          style: texts.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: d.openToOffers,
                    onChanged: (value) => setState(
                          () => _draft = _draft.copyWith(openToOffers: value),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            ElevatedButton(
              onPressed: () => Navigator.pop(context, _draft),
              child: const Text('Apply filters'),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Loading and empty visuals
// -----------------------------------------------------------------------------

/// A placeholder card with the same shape as a listing. It pulses softly.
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