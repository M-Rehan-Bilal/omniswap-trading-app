import 'package:flutter/material.dart';

import '../models/inventory_item.dart';
import '../models/post_listing.dart';
import '../models/trade_match.dart';
import '../services/item_service.dart';
import '../services/profile_service.dart';
import '../services/trade_cycle_finder.dart';
import '../services/trade_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/listing_card.dart';
import '../widgets/omni_bottom_bar.dart';
import 'all_listings_screen.dart';
import 'post_details_screen.dart';
import 'trade_chain_screen.dart';

/// Room under the scroll content, so the last row clears the bottom bar.
const double _bottomClearance = 110;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TradeService _service = TradeService();
  final ItemService _items = ItemService();
  final ProfileService _profileService = ProfileService();
  final TextEditingController _wantController = TextEditingController();

  // Listings
  List<PostListing> _myPosts = [];

  /// Every available item I own, posted or not. Feeds the "I have" dropdown.
  List<InventoryItem> _inventory = [];

  /// Matches for each of my active posts, keyed by post id.
  Map<String, List<TradeMatch>> _matchesByPostId = {};
  bool _loadingListings = true;

  /// Signed photo URLs, keyed by storage path.
  final Map<String, String> _urlByPath = {};

  // Find Trade
  String? _selectedItemId;
  bool _searching = false;
  bool _hasSearched = false;
  String _resultsTitle = '';
  List<TradeMatch> _results = [];

  // Profile
  String? _avatarUrl;
  String _displayName = '';

  @override
  void initState() {
    super.initState();
    _loadListings();
    _loadProfile();
  }

  @override
  void dispose() {
    _wantController.dispose();
    super.dispose();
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

  // ---------------------------------------------------------------------------
  // Derived data
  // ---------------------------------------------------------------------------

  InventoryItem? _itemById(String id) {
    for (final item in _inventory) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// The item picked in the "I have" dropdown.
  InventoryItem? get _selectedItem {
    final id = _selectedItemId;
    return id == null ? null : _itemById(id);
  }

  /// Every unique match (direct or cyclic) for any of my posts.
  List<TradeMatch> get _matchPosts => mergeTradeMatches([
    for (final list in _matchesByPostId.values) ...list,
  ]);

  String? _urlFor(PostListing post) {
    final path = post.coverPath;
    return path == null ? null : _urlByPath[path];
  }

  // ---------------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------------

  void _showMessage(String text) {
    if (!mounted) return;
    showAppMessage(context, text);
  }

  Future<void> _loadListings() async {
    setState(() => _loadingListings = true);
    try {
      final mine = await _service.fetchMyActivePosts();
      final others = await _service.fetchOtherActivePosts();
      final inventory = await _items.fetchMyInventory();

      final finder = TradeCycleFinder(
        posts: [...mine, ...others],
        userId: _service.currentUserId,
      );

      final matches = <String, List<TradeMatch>>{
        for (final post in mine) post.postId: finder.matchesFor(post),
      };

      if (!mounted) return;
      setState(() {
        _myPosts = mine;
        _matchesByPostId = matches;
        _inventory = inventory;
        // Clear the selection if the item is no longer available.
        if (_selectedItem == null) _selectedItemId = null;
      });

      await _signCovers(_matchPosts.map((m) => m.post));
    } catch (_) {
      _showMessage('Could not load your listings. Pull down to retry.');
    } finally {
      if (mounted) setState(() => _loadingListings = false);
    }
  }

  /// Signs the cover photo of each post and stores the URLs for the cards.
  /// A failure here only leaves placeholders, so it is not reported as a
  /// listings error.
  Future<void> _signCovers(Iterable<PostListing> posts) async {
    final paths = {
      for (final post in posts)
        if (post.coverPath != null) post.coverPath!,
    };
    if (paths.isEmpty) return;

    try {
      final urls = await _service.signPaths(paths);
      if (!mounted) return;
      setState(() => _urlByPath.addAll(urls));
    } catch (_) {
      // Cards keep their placeholder images.
    }
  }

  Future<void> _findTrade() async {
    final item = _selectedItem;
    final want = _wantController.text.trim();

    if (item == null) {
      _showMessage('Choose an item you have.');
      return;
    }
    final postId = item.postId;
    if (postId == null) {
      _showMessage('Post "${item.title}" first. Only posted items can be traded.');
      return;
    }
    final wantKey = normalizeModelKey(want);
    if (want.isEmpty || wantKey.isEmpty) {
      _showMessage('Type the item you want.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _searching = true);
    try {
      // Fresh data, so the search never uses an old snapshot.
      final mine = await _service.fetchMyActivePosts();
      final others = await _service.fetchOtherActivePosts();

      PostListing? start;
      for (final post in mine) {
        if (post.postId == postId) {
          start = post;
          break;
        }
      }
      final startPost = start;
      if (startPost == null) {
        _showMessage('This item is no longer in an active post. '
            'Post it again to trade.');
        return;
      }

      final finder = TradeCycleFinder(
        posts: [...mine, ...others],
        userId: _service.currentUserId,
      );
      final results = finder.searchFor(startPost, wantKey);

      if (!mounted) return;
      setState(() {
        _results = results;
        _resultsTitle = 'Trades for ${startPost.displayTitle} → $want';
        _hasSearched = true;
      });
      await _signCovers(results.map((m) => m.post));
    } catch (_) {
      _showMessage('Search failed. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  /// Picks an item from the dropdown. Unposted items cannot be traded yet,
  /// so they are not selected.
  void _onItemPicked(String? value) {
    if (value == null) return;
    final item = _itemById(value);
    if (item == null) return;

    if (!item.isPosted) {
      _showMessage('Post "${item.title}" first. Only posted items can be traded.');
      return;
    }
    setState(() => _selectedItemId = value);
  }

  void _swapFields() {
    final currentItem = _selectedItem;
    final typedKey = normalizeModelKey(_wantController.text);

    InventoryItem? match;
    if (typedKey.isNotEmpty) {
      for (final item in _inventory) {
        if (normalizeModelKey(item.title) == typedKey) {
          match = item;
          break;
        }
      }
      if (match == null) {
        _showMessage(
          'That item is not in your inventory, so "I have" was cleared.',
        );
      }
    }

    setState(() {
      _selectedItemId = match?.id;
      _wantController.text = currentItem?.title ?? '';
      _results = [];
      _hasSearched = false;
    });
  }

  /// Opens the product page of a direct match. Making an offer happens there.
  void _openPost(PostListing post) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PostDetailsScreen(postId: post.postId),
      ),
    ).then((_) => _loadListings());
  }

  /// Opens a match. A cycle opens the Trade Chain screen, where it can be
  /// proposed. A direct match opens the post.
  void _openMatch(TradeMatch match) {
    final ring = match.ring;
    if (match.isCycle && ring != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TradeChainScreen(
            ring: ring,
            fromSearch: match.fromSearch,
            wantKey: match.wantKey,
          ),
        ),
      ).then((_) => _loadListings());
      return;
    }
    _openPost(match.post);
  }

  void _openSeeAll(String title, List<TradeMatch> matches) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AllListingsScreen(
          title: title,
          matches: matches,
          urlFor: _urlFor,
          onMatchTap: _openMatch,
        ),
      ),
    ).then((_) => _loadListings());
  }

  /// Other tabs can change my items, so Home reloads when I come back.
  void _onTab(OmniTab tab) {
    switch (tab) {
      case OmniTab.home:
        break;
      case OmniTab.browse:
        Navigator.pushNamed(context, '/browse')
            .then((_) => _loadListings());
        break;
      case OmniTab.inventory:
        Navigator.pushNamed(context, '/inventory')
            .then((_) => _loadListings());
        break;
      case OmniTab.trades:
        Navigator.pushNamed(context, '/trades')
            .then((_) => _loadListings());
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('OmniSwap'),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () => Navigator.pushNamed(context, '/notifications'),
          ),
          const ThemeToggleButton(),
          IconButton(
            tooltip: 'Profile',
            onPressed: () => Navigator.pushNamed(context, '/profile')
                .then((_) => _loadProfile()),
            icon: AppAvatar(name: _displayName, url: _avatarUrl, radius: 16),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadListings,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            _bottomClearance,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSwapCard(),

              // Results appear only after Find Trade has run.
              if (_hasSearched) ...[
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(title: 'Results', subtitle: _resultsTitle),
                const SizedBox(height: AppSpacing.md),
                _CardRow(
                  matches: _results,
                  emptyText: 'No trades or cycles found right now.',
                  loading: false,
                  urlFor: _urlFor,
                  onMatchTap: _openMatch,
                ),
              ],

              const SizedBox(height: AppSpacing.xl),
              SectionHeader(
                title: 'Matches for you',
                actionLabel: 'See all',
                onAction: () => _openSeeAll('Matches for you', _matchPosts),
              ),
              const SizedBox(height: AppSpacing.md),
              _CardRow(
                matches: _matchPosts,
                emptyText: _myPosts.isEmpty
                    ? 'Post an item to see who wants it.'
                    : 'No trades or cycles for your listings yet.',
                loading: _loadingListings && _matchPosts.isEmpty,
                urlFor: _urlFor,
                onMatchTap: _openMatch,
              ),

              // Offers sent to you are not built yet, so this section stays
              // empty rather than showing unrelated listings.
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(title: 'Offers for you'),
              const SizedBox(height: AppSpacing.md),
              const _EmptyRow(text: 'Offers sent to you will appear here.'),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () =>
            Navigator.pushNamed(context, '/add-item').then((_) => _loadListings()),
        child: const Icon(Icons.add, size: 30),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: OmniBottomBar(
        selected: OmniTab.home,
        onSelect: _onTab,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Swap card: I have / I want / swap / Find Trade
  // ---------------------------------------------------------------------------

  Widget _buildSwapCard() {
    final items = _inventory;
    final colors = context.colors;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'What do you want to swap?',
            style: context.texts.titleLarge,
          ),
          const SizedBox(height: AppSpacing.lg),
          const SectionLabel('I have'),
          const SizedBox(height: AppSpacing.sm),
          DropdownButtonFormField<String>(
            value: _selectedItem?.id,
            isExpanded: true,
            decoration: InputDecoration(
              hintText: _loadingListings
                  ? 'Loading your items...'
                  : items.isEmpty
                  ? 'Add an item first'
                  : 'Select an item',
            ),
            items: [
              for (final item in items)
                DropdownMenuItem<String>(
                  value: item.id,
                  child: Text(
                    item.isPosted ? item.title : '${item.title}  (not posted)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: items.isEmpty ? null : _onItemPicked,
          ),
          const SizedBox(height: AppSpacing.md),
          const SectionLabel('I want'),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _wantController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _findTrade(),
            decoration: const InputDecoration(
              hintText: 'Search a model, e.g. iPhone',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Center(
            child: IconButton(
              tooltip: 'Swap',
              onPressed: _swapFields,
              icon: Icon(Icons.swap_vert_rounded, color: colors.onSurface),
            ),
          ),
          ElevatedButton(
            onPressed: _searching ? null : _findTrade,
            child: _searching
                ? SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colors.onSecondary,
              ),
            )
                : const Text('Find Trade'),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Small widgets
// -----------------------------------------------------------------------------

/// A horizontal row of listing cards, with loading and empty states.
class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.matches,
    required this.emptyText,
    required this.loading,
    required this.urlFor,
    required this.onMatchTap,
  });

  final List<TradeMatch> matches;
  final String emptyText;
  final bool loading;
  final String? Function(PostListing post) urlFor;
  final ValueChanged<TradeMatch> onMatchTap;

  static const double _rowHeight = 200;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const SizedBox(
        height: _rowHeight,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (matches.isEmpty) {
      return _EmptyRow(text: emptyText);
    }

    return SizedBox(
      height: _rowHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: matches.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (context, index) {
          final match = matches[index];
          final post = match.post;
          return ListingCard(
            post: post,
            imageUrl: urlFor(post),
            cycleLength: match.cycleLength,
            width: AppSizes.listingCardWidth,
            onTap: () => onMatchTap(match),
          );
        },
      ),
    );
  }
}

/// A full-width card with one line of muted text, for empty sections.
class _EmptyRow extends StatelessWidget {
  const _EmptyRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: context.texts.bodySmall,
        ),
      ),
    );
  }
}