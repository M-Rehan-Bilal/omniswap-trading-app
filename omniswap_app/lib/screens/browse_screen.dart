import 'dart:async';

import 'package:flutter/material.dart';

import '../models/post_listing.dart';
import '../services/browse_service.dart';
import '../services/profile_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/listing_card.dart';
import '../widgets/omni_bottom_bar.dart';
import 'post_details_screen.dart';

/// Room under the grid, so the last row clears the bottom bar.
const double _bottomClearance = 110;

class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key});

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  static const Duration _searchDelay = Duration(milliseconds: 400);

  final BrowseService _service = BrowseService();
  final ProfileService _profileService = ProfileService();
  final TextEditingController _searchController = TextEditingController();

  List<PostListing> _posts = [];

  /// Signed photo URLs, keyed by storage path.
  Map<String, String> _urlByPath = {};

  bool _loading = true;
  String? _error;
  bool _newestFirst = true;
  Timer? _debounce;
  int _requestId = 0;

  String? _avatarUrl;
  String _displayName = '';

  @override
  void initState() {
    super.initState();
    _load();
    _loadProfile();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool showSpinner = true}) async {
    final id = ++_requestId;
    if (showSpinner) setState(() => _loading = true);

    try {
      final page = await _service.fetchPage(
        search: _searchController.text,
        newestFirst: _newestFirst,
      );
      if (!mounted || id != _requestId) return;
      setState(() {
        _posts = page.posts;
        _urlByPath = page.urlByPath;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Browse load failed: $e');
      if (!mounted || id != _requestId) return;
      setState(() {
        _error = 'Could not load items.';
        _loading = false;
      });
    }
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await _profileService.fetchMyProfile();
      if (!mounted) return;
      setState(() {
        _avatarUrl = profile.avatarUrl;
        _displayName = profile.displayName;
      });
    } catch (_) {
      // Keep the default avatar if the profile can't be loaded.
    }
  }

  String? _urlFor(PostListing post) {
    final path = post.coverPath;
    return path == null ? null : _urlByPath[path];
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(_searchDelay, () => _load());
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() {});
    _load();
  }

  void _onSortChanged(bool? value) {
    if (value == null || value == _newestFirst) return;
    setState(() => _newestFirst = value);
    _load();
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
    switch (tab) {
      case OmniTab.home:
        Navigator.popUntil(context, (route) => route.isFirst);
        break;
      case OmniTab.browse:
        break;
      case OmniTab.inventory:
        Navigator.pushReplacementNamed(context, '/inventory');
        break;
      case OmniTab.trades:
        Navigator.pushReplacementNamed(context, '/trades');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Browse'),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () {}, // TODO: notifications
          ),
          const ThemeToggleButton(),
          IconButton(
            tooltip: 'Profile',
            onPressed: () => Navigator.pushNamed(context, '/profile')
                .then((_) => _loadProfile()),
            icon: AppAvatar(name: _displayName, url: _avatarUrl, radius: 16),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: Column(
        children: [
          _buildSearchField(),
          _buildSortRow(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(showSpinner: false),
              child: _buildContent(),
            ),
          ),
        ],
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

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        onChanged: _onSearchChanged,
        onSubmitted: (_) {
          _debounce?.cancel();
          _load();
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
      ),
    );
  }

  Widget _buildSortRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        0,
      ),
      child: Row(
        children: [
          Text('Sort:', style: context.texts.bodySmall),
          const SizedBox(width: AppSpacing.sm),
          DropdownButton<bool>(
            value: _newestFirst,
            underline: const SizedBox(),
            isDense: true,
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
            style: context.texts.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w700),
            items: const [
              DropdownMenuItem(value: true, child: Text('Newest')),
              DropdownMenuItem(value: false, child: Text('Oldest')),
            ],
            onChanged: _onSortChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_loading && _posts.isEmpty) {
      return _scrollableMessage(const CircularProgressIndicator());
    }

    if (_error != null && _posts.isEmpty) {
      return _scrollableMessage(
        ErrorState(message: _error!, onRetry: () => _load()),
      );
    }

    if (_posts.isEmpty) {
      final searching = _searchController.text.trim().isNotEmpty;
      return _scrollableMessage(
        EmptyState(
          icon: searching ? Icons.search_off_rounded : Icons.inventory_2_outlined,
          message: searching
              ? 'No items match your search'
              : 'No items posted yet',
        ),
      );
    }

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            _bottomClearance,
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
      ],
    );
  }

  /// A centered message that still supports pull-to-refresh.
  Widget _scrollableMessage(Widget child) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: child),
        ),
      ],
    );
  }
}