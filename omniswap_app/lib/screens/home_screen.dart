import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/post_listing.dart';
import '../models/trade_match.dart';
import '../services/profile_service.dart';
import '../services/trade_cycle_finder.dart';
import '../services/trade_service.dart';
import '../theme/theme.dart';
import '../widgets/app_hero.dart';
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
  final ProfileService _profileService = ProfileService();
  final TextEditingController _wantController = TextEditingController();

  // Listings
  List<PostListing> _myPosts = [];

  /// Matches for each of my posts, keyed by the post's cover item id.
  Map<String, List<TradeMatch>> _matchesByItemId = {};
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

  /// Unique inventory items (one item can be posted in several places).
  List<PostListing> get _myItems {
    final seen = <String>{};
    return _myPosts.where((p) => seen.add(p.itemId)).toList();
  }

  PostListing? get _selectedItem {
    for (final item in _myItems) {
      if (item.itemId == _selectedItemId) return item;
    }
    return null;
  }

  /// Every unique match (direct or cyclic) for any of my posts.
  List<TradeMatch> get _matchPosts => mergeTradeMatches([
    for (final list in _matchesByItemId.values) ...list,
  ]);

  String? _urlFor(PostListing post) {
    final path = post.coverPath;
    return path == null ? null : _urlByPath[path];
  }

  /// "Eesha Rehan" becomes "Eesha". Empty until the profile loads.
  String get _firstName {
    final name = _displayName.trim();
    return name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;
  }

  // ---------------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------------

  void _showMessage(String text, {AppMessageKind? kind}) {
    if (!mounted) return;
    showAppMessage(context, text, kind: kind ?? AppMessageKind.info);
  }

  Future<void> _loadListings() async {
    setState(() => _loadingListings = true);
    try {
      final mine = await _service.fetchMyActivePosts();
      final others = await _service.fetchOtherActivePosts();

      final finder = TradeCycleFinder(
        posts: [...mine, ...others],
        userId: _service.currentUserId,
      );

      final matches = <String, List<TradeMatch>>{
        for (final post in mine) post.itemId: finder.matchesFor(post),
      };

      if (!mounted) return;
      setState(() {
        _myPosts = mine;
        _matchesByItemId = matches;
        // Clear the selection if the selected item is no longer listed.
        if (_selectedItem == null) _selectedItemId = null;
      });

      await _signCovers(_matchPosts.map((m) => m.post));
    } catch (_) {
      _showMessage(
        'Could not load your listings. Pull down to retry.',
        kind: AppMessageKind.error,
      );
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
      final start = mine.firstWhere(
            (p) => p.postId == item.postId,
        orElse: () => item,
      );

      final finder = TradeCycleFinder(
        posts: [...mine, ...others],
        userId: _service.currentUserId,
      );
      final results = finder.searchFor(start, wantKey);

      if (!mounted) return;
      setState(() {
        _results = results;
        _resultsTitle = 'Trades for ${item.displayTitle} → $want';
        _hasSearched = true;
      });
      await _signCovers(results.map((m) => m.post));
    } catch (_) {
      _showMessage(
        'Search failed. Check your connection and try again.',
        kind: AppMessageKind.error,
      );
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _swapFields() {
    final currentItem = _selectedItem;
    final typedWant = normalizeModelKey(_wantController.text);

    String? newSelectedId;
    for (final item in _myItems) {
      if (item.itemKeys.contains(typedWant)) {
        newSelectedId = item.itemId;
        break;
      }
    }

    if (newSelectedId == null && typedWant.isNotEmpty) {
      _showMessage(
        'That item is not one of your posted items, so "I have" was cleared.',
      );
    }

    setState(() {
      _selectedItemId = newSelectedId;
      _wantController.text = currentItem?.modelName ?? '';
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
    );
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
          ),
        ),
      );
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
    );
  }

  void _onTab(OmniTab tab) {
    switch (tab) {
      case OmniTab.home:
        break;
      case OmniTab.browse:
        Navigator.pushNamed(context, '/browse');
        break;
      case OmniTab.inventory:
        Navigator.pushNamed(context, '/inventory');
        break;
      case OmniTab.trades:
        Navigator.pushNamed(context, '/trades');
        break;
    }
  }

  Future<void> _addItem() =>
      Navigator.pushNamed(context, '/add-item').then((_) => _loadListings());

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final onHero = semantic.onMedia;

    return Scaffold(
      appBar: AppBar(
        // Same colour as the top of the header, so the bar and the header
        // read as one block.
        backgroundColor: semantic.heroStart,
        foregroundColor: onHero,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: Text(
          'OmniSwap',
          style: context.texts.titleLarge?.copyWith(color: onHero),
        ),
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
          padding: const EdgeInsets.only(bottom: _bottomClearance),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _HomeHeader(firstName: _firstName),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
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
                        emptyText: 'No trades found right now. Try a shorter '
                            'name, such as "iPhone" instead of "iPhone 15 Pro".',
                        loading: false,
                        urlFor: _urlFor,
                        onMatchTap: _openMatch,
                      ),
                    ],

                    const SizedBox(height: AppSpacing.xl),
                    SectionHeader(
                      title: 'Matches for you',
                      subtitle: _matchPosts.isEmpty
                          ? null
                          : 'People who want what you have',
                      actionLabel: _matchPosts.isEmpty ? null : 'See all',
                      onAction: () =>
                          _openSeeAll('Matches for you', _matchPosts),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _CardRow(
                      matches: _matchPosts,
                      emptyText: _myItems.isEmpty
                          ? 'Post an item to see who wants it.'
                          : 'No matches yet. We check again whenever you '
                          'open the app.',
                      emptyActionLabel: _myItems.isEmpty ? 'Add an item' : null,
                      onEmptyAction: _myItems.isEmpty ? _addItem : null,
                      loading: _loadingListings && _matchPosts.isEmpty,
                      urlFor: _urlFor,
                      onMatchTap: _openMatch,
                    ),

                    // Offers sent to you are not built yet, so this section
                    // stays empty rather than showing unrelated listings.
                    const SizedBox(height: AppSpacing.xl),
                    const SectionHeader(title: 'Offers for you'),
                    const SizedBox(height: AppSpacing.md),
                    _EmptyRow(
                      icon: Icons.inbox_outlined,
                      text: 'Offers on your posts show up here. '
                          'You can also find them under Trades.',
                      actionLabel: 'Open Trades',
                      onAction: () => Navigator.pushNamed(context, '/trades'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addItem,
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
    final items = _myItems;
    final colors = context.colors;
    final noItems = !_loadingListings && items.isEmpty;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Find a swap',
            style: context.texts.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Pick one of your posted items, then say what you want.',
            style: context.texts.bodySmall,
          ),
          const SizedBox(height: AppSpacing.lg),
          if (noItems) ...[
            const InfoBanner(
              icon: Icons.storefront_outlined,
              message: 'You have no posted items yet. Add an item and post '
                  'it to start swapping.',
              highlighted: true,
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: _addItem,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add an item'),
            ),
          ] else ...[
            const FieldLabel('I have'),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<String>(
              value: _selectedItem?.itemId,
              isExpanded: true,
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.inventory_2_outlined,
                    color: colors.primary),
                hintText:
                _loadingListings ? 'Loading your items...' : 'Select an item',
              ),
              items: [
                for (final item in items)
                  DropdownMenuItem<String>(
                    value: item.itemId,
                    child: Text(
                      item.displayTitle,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: items.isEmpty
                  ? null
                  : (value) => setState(() => _selectedItemId = value),
            ),
            Center(
              child: IconButton(
                tooltip: 'Swap the two fields',
                onPressed: _swapFields,
                icon: Icon(Icons.swap_vert_rounded, color: colors.primary),
              ),
            ),
            const FieldLabel('I want'),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _wantController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _findTrade(),
              decoration: const InputDecoration(
                hintText: 'e.g. iPhone, PS5, Laptop',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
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
                  : const Text('Find trade'),
            ),
          ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Header
// -----------------------------------------------------------------------------

/// Greeting in the hero gradient under the app bar.
class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.firstName});

  final String firstName;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final onHero = context.semantic.onMedia;
    final greeting = firstName.isEmpty ? 'Welcome back' : 'Hi, $firstName';

    return AppHero(
      safeTop: false,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(greeting, style: texts.headlineMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'What would you like to swap today?',
            style: texts.bodyMedium?.copyWith(
              color: onHero.withValues(alpha: 0.85),
            ),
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
    this.emptyActionLabel,
    this.onEmptyAction,
  });

  final List<TradeMatch> matches;
  final String emptyText;
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;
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
      return _EmptyRow(
        icon: Icons.search_off_rounded,
        text: emptyText,
        actionLabel: emptyActionLabel,
        onAction: onEmptyAction,
      );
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

/// A full-width card for an empty section: icon, one short sentence, and an
/// optional button that says what to do next.
class _EmptyRow extends StatelessWidget {
  const _EmptyRow({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final label = actionLabel;
    final action = onAction;

    return SizedBox(
      width: double.infinity,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 24, color: colors.primary),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              text,
              textAlign: TextAlign.center,
              style: context.texts.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
            if (label != null && action != null) ...[
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(onPressed: action, child: Text(label)),
            ],
          ],
        ),
      ),
    );
  }
}