// lib/screens/browse_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';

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

/// Height of the search and sort row. Must match [_buildControls].
const double _controlsHeight = 124;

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

  /// Posts shown so far, in database order.
  final List<PostListing> _posts = [];

  /// Signed photo URLs, keyed by storage path.
  final Map<String, String> _urlByPath = {};

  bool _loading = true;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  bool _hasMore = false;
  int _nextOffset = 0;
  String? _error;

  bool _newestFirst = true;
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

  /// Starts again from the first page. Used by search, sort, pull-to-refresh
  /// and the retry button. The list stays on screen until new results arrive.
  Future<void> _reload() async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _loadMoreFailed = false;
      _error = null;
    });

    try {
      final page = await _service.fetchPage(
        search: _searchController.text,
        newestFirst: _newestFirst,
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
        newestFirst: _newestFirst,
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

  // ---------------------------------------------------------------------------
  // Paging triggers
  // ---------------------------------------------------------------------------

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - _loadAheadPx) {
      _loadMore();
    }
  }

  /// When a page does not fill the screen, the user cannot scroll to trigger
  /// the next one. This loads it straight away, but only after a successful
  /// page, so a failing request cannot loop.
  void _fillIfShort() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasMore || _loading || _loadingMore) return;
      if (_loadMoreFailed) return;
      if (!_scroll.hasClients) return;
      if (_scroll.position.maxScrollExtent <= _loadAheadPx) _loadMore();
    });
  }

  // ---------------------------------------------------------------------------
  // Controls
  // ---------------------------------------------------------------------------

  String? _urlFor(PostListing post) {
    final path = post.coverPath;
    return path == null ? null : _urlByPath[path];
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(_searchDelay, _reload);
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() {});
    _reload();
  }

  void _onSortChanged(bool value) {
    if (value == _newestFirst) return;
    setState(() => _newestFirst = value);
    _reload();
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

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return OmniScaffold(
      appBar: const OmniAppBar(title: Text('Browse'), isRoot: true),
      body: RefreshIndicator(
        onRefresh: _reload,
        edgeOffset: kHeaderCurveDepth + AppSpacing.sm,
        child: _buildScroll(),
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

  /// One scroll view for everything. The search and sort row is a floating
  /// app bar: it slides away when the user scrolls down, and snaps back as
  /// soon as they scroll up.
  Widget _buildScroll() {
    final colors = context.colors;

    return CustomScrollView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverAppBar(
          // No toolbar. The bar is only the search and sort row.
          toolbarHeight: 0,
          automaticallyImplyLeading: false,
          primary: false,
          floating: true,
          snap: true,
          elevation: 0,
          // A soft shadow appears only when cards pass underneath.
          scrolledUnderElevation: 3,
          backgroundColor: colors.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          shadowColor: colors.shadow.withValues(alpha: 0.2),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(_controlsHeight),
            child: _buildControls(),
          ),
        ),
        ..._contentSlivers(),
      ],
    );
  }

  /// The slivers below the controls: a message, or the grid and its footer.
  List<Widget> _contentSlivers() {
    if (_loading && _posts.isEmpty) {
      return [_fillMessage(const CircularProgressIndicator())];
    }

    final error = _error;
    if (error != null && _posts.isEmpty) {
      return [_fillMessage(ErrorState(message: error, onRetry: _reload))];
    }

    if (_posts.isEmpty) {
      return [_fillMessage(_emptyContent())];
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
          itemCount: _posts.length,
          itemBuilder: (_, i) {
            final post = _posts[i];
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

  /// A centred message that fills the space under the controls, and still
  /// supports pull-to-refresh.
  Widget _fillMessage(Widget child) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(child: child),
    );
  }

  Widget _emptyContent() {
    final searching = _searching;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        EmptyState(
          icon: searching
              ? Icons.search_off_rounded
              : Icons.inventory_2_outlined,
          message: searching
              ? 'No items match your search.'
              : 'No items posted yet.',
        ),
        if (searching)
          TextButton(
            onPressed: _clearSearch,
            child: const Text('Clear search'),
          ),
      ],
    );
  }

  /// Search, then the result count and the sort pill. The height is
  /// [_controlsHeight].
  Widget _buildControls() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 56, child: _buildSearchField()),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 40,
            child: Row(
              children: [
                Expanded(
                  child: Text(_resultsLabel, style: context.texts.bodySmall),
                ),
                _buildSortButton(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      textInputAction: TextInputAction.search,
      onChanged: _onSearchChanged,
      onSubmitted: (_) {
        _debounce?.cancel();
        _reload();
      },
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      decoration: InputDecoration(
        hintText: 'Search items',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
          tooltip: 'Clear search',
          icon: const Icon(Icons.close_rounded),
          onPressed: _clearSearch,
        ),
      ),
    );
  }

  /// "24 posts", or "24+ posts" when more pages exist.
  String get _resultsLabel {
    final count = _posts.length;
    if (count == 0) return '';
    final noun = count == 1 && !_hasMore ? 'post' : 'posts';
    return '$count${_hasMore ? '+' : ''} $noun';
  }

  /// A pill that opens a menu, so it reads as a control at a glance.
  Widget _buildSortButton() {
    final colors = context.colors;
    final texts = context.texts;

    return PopupMenuButton<bool>(
      tooltip: 'Sort posts',
      initialValue: _newestFirst,
      onSelected: _onSortChanged,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      itemBuilder: (_) => [
        _sortItem(true, 'Newest first'),
        _sortItem(false, 'Oldest first'),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: colors.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert_rounded,
                size: 16, color: colors.onSurfaceVariant),
            const SizedBox(width: AppSpacing.xs),
            Text(
              _newestFirst ? 'Newest first' : 'Oldest first',
              style: texts.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: AppSpacing.xs),
            Icon(Icons.keyboard_arrow_down_rounded,
                size: 18, color: colors.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<bool> _sortItem(bool value, String label) {
    final selected = _newestFirst == value;
    return PopupMenuItem<bool>(
      value: value,
      child: Row(
        children: [
          Icon(selected ? Icons.check_rounded : null, size: 18),
          const SizedBox(width: AppSpacing.sm),
          Text(label),
        ],
      ),
    );
  }

  /// The end of the list: a spinner while a page loads, a retry when a page
  /// fails, or a closing line when every item has been shown.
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
              'Could not load more items.',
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
          'You have seen every item for now.',
          textAlign: TextAlign.center,
          style: texts.bodySmall?.copyWith(color: muted),
        ),
      );
    }

    return const SizedBox(height: AppSpacing.lg);
  }
}