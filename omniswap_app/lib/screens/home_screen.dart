// lib/screens/home_screen.dart
import 'package:flutter/material.dart';

import '../controllers/profile_avatar_controller.dart';
import '../models/inventory_item.dart';
import '../models/offer_summary.dart';
import '../models/post_listing.dart';
import '../models/trade_match.dart';
import '../navigation/omni_nav.dart';
import '../services/item_service.dart';
import '../services/notifications_service.dart';
import '../services/offers_service.dart';
import '../services/trade_cycle_finder.dart';
import '../services/trade_service.dart';
import '../theme/theme.dart';
import '../widgets/app_hero.dart';
import '../widgets/common/common.dart';
import '../widgets/listing_card.dart';
import '../widgets/omni_bottom_bar.dart';
import 'all_listings_screen.dart';
import 'offer_details_screen.dart';
import 'post_details_screen.dart';
import 'trade_chain_screen.dart';

/// Room under the scroll content, so the last row clears the bottom bar.
const double _bottomClearance = 110;

/// One read of everything Home needs. Inventory is private, so only the
/// signed-in user's own items come from it. Other people's items come from
/// their posts alone.
class _Snapshot {
  _Snapshot({
    required this.me,
    required this.inventory,
    required this.mine,
    required this.others,
  }) : _postByItemId = {
    for (final post in mine)
      for (final item in post.items) item.id: post,
  };

  final String me;

  /// Available items the user holds, posted or not. Items in a trade are left out.
  final List<InventoryItem> inventory;

  /// The user's active posts.
  final List<PostListing> mine;

  /// Other users' active posts.
  final List<PostListing> others;

  final Map<String, PostListing> _postByItemId;

  /// The starting point for an inventory item: its post when the item is
  /// posted, otherwise the item by itself.
  PostListing legFor(InventoryItem item) =>
      _postByItemId[item.id] ??
          PostListing.fromInventoryItem(item, ownerId: me);

  TradeCycleFinder finder() =>
      TradeCycleFinder(posts: [...mine, ...others], userId: me);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TradeService _service = TradeService();
  final ItemService _itemService = ItemService();
  final TextEditingController _wantController = TextEditingController();

  /// The last successful read. Null until the first load finishes.
  _Snapshot? _snapshot;

  /// Matches for each starting point, keyed by leg id (post id, or the
  /// inventory leg id for an unposted item).
  Map<String, List<TradeMatch>> _matchesByLegId = {};
  bool _loadingListings = true;

  /// Signed photo URLs, keyed by storage path.
  final Map<String, String> _urlByPath = {};

  // Find Trade
  String? _selectedItemId;
  bool _searching = false;
  bool _hasSearched = false;
  String _resultsTitle = '';
  List<TradeMatch> _results = [];

  // Offers made to me that are still waiting for my answer.
  final OffersService _offersService = OffersService();
  List<OfferSummary> _receivedOffers = [];
  bool _loadingOffers = true;
  bool _offersFailed = false;
  int _offersRequest = 0;

  // Counts and trends for the hero, insights, badges and progress.
  HomeSummary? _summary;

  // Live updates: a new offer notice means the offers list may have changed.
  final NotificationsController _notices = NotificationsController.instance;
  final Set<String> _seenOfferNoticeIds = {};

  @override
  void initState() {
    super.initState();
    _loadListings();
    _loadReceivedOffers();
    _loadSummary();
    ProfileAvatarController.instance.ensureLoaded();
    ProfileAvatarController.instance.addListener(_onProfileChanged);
    _notices.ensureStarted();
    _notices.addListener(_onNoticesChanged);
  }

  @override
  void dispose() {
    ProfileAvatarController.instance.removeListener(_onProfileChanged);
    _notices.removeListener(_onNoticesChanged);
    _wantController.dispose();
    super.dispose();
  }

  /// The greeting follows the shared profile, so a name change made on Edit
  /// profile shows here straight away.
  void _onProfileChanged() {
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------------------------
  // Derived data
  // ---------------------------------------------------------------------------

  List<InventoryItem> get _inventory => _snapshot?.inventory ?? const [];

  InventoryItem? get _selectedItem {
    final id = _selectedItemId;
    if (id == null) return null;
    for (final item in _inventory) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Every match, from every one of the user's items, without duplicates.
  List<TradeMatch> get _matchPosts => mergeTradeMatches([
    for (final list in _matchesByLegId.values) ...list,
  ]);

  String? _urlFor(PostListing post) {
    final path = post.coverPath;
    return path == null ? null : _urlByPath[path];
  }

  /// "Eesha Rehan" becomes "Eesha". Empty until the profile loads.
  String get _firstName {
    final name = ProfileAvatarController.instance.displayName.trim();
    return name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;
  }

  // ---------------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------------

  void _showMessage(String text, {AppMessageKind? kind}) {
    if (!mounted) return;
    showAppMessage(context, text, kind: kind ?? AppMessageKind.info);
  }

  /// Reads the user's available inventory, their active posts, and everyone
  /// else's active posts. Items in a trade are left out.
  Future<_Snapshot> _readSnapshot() async {
    final me = _service.currentUserId;
    final all = await _itemService.fetchMyInventory();
    final inventory = [
      for (final item in all)
        if (!item.inTrade) item,
    ];
    final mine = await _service.fetchMyActivePosts();
    final others = await _service.fetchOtherActivePosts();

    return _Snapshot(
      me: me,
      inventory: inventory,
      mine: mine,
      others: others,
    );
  }

  Future<void> _loadListings() async {
    setState(() => _loadingListings = true);
    try {
      final snapshot = await _readSnapshot();
      final finder = snapshot.finder();

      // One starting point per leg. Items in the same post share a leg.
      final matches = <String, List<TradeMatch>>{};
      for (final item in snapshot.inventory) {
        final leg = snapshot.legFor(item);
        matches.putIfAbsent(leg.postId, () => finder.matchesFor(leg));
      }

      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _matchesByLegId = matches;
        // Clear the selection if the selected item is no longer available.
        if (_selectedItem == null) _selectedItemId = null;
      });

      await _signCovers(_matchPosts.map((m) => m.post));
    } catch (e) {
      debugPrint('Home listings load failed: $e');
      _showMessage(
        'Could not load your listings. Pull down to retry.',
        kind: AppMessageKind.error,
      );
    } finally {
      if (mounted) setState(() => _loadingListings = false);
    }
  }

  /// Loads the offers made to me that are still pending. It uses the same
  /// filter as the Trades tab, so both screens always show the same offers.
  Future<void> _loadReceivedOffers() async {
    if (!mounted) return;
    final request = ++_offersRequest;
    try {
      final offers = await _offersService.fetchOffers();
      if (!mounted || request != _offersRequest) return;
      setState(() {
        _receivedOffers = [
          for (final offer in offers)
            if (!offer.isSent && offer.isPending) offer,
        ];
        _offersFailed = false;
      });
    } catch (e) {
      debugPrint('Home offers load failed: $e');
      if (!mounted || request != _offersRequest) return;
      // Keep the list already on screen and only flag the failure.
      setState(() => _offersFailed = true);
    } finally {
      if (mounted && request == _offersRequest) {
        setState(() => _loadingOffers = false);
      }
    }
  }

  /// Loads the counts and trends for the hero, insights, badges and progress.
  /// A failure keeps the last values on screen.
  Future<void> _loadSummary() async {
    try {
      final summary = await _service.fetchHomeSummary();
      if (!mounted) return;
      setState(() => _summary = summary);
    } catch (e) {
      debugPrint('Home summary load failed: $e');
    }
  }

  /// Reloads everything on Home that depends on other screens.
  Future<void> _refreshAll() async {
    await Future.wait([
      _loadListings(),
      _loadReceivedOffers(),
      _loadSummary(),
    ]);
  }

  /// Waits for a screen opened from Home to close, then refreshes Home.
  /// Accepting an offer, removing a post or posting an item can all change
  /// what Home shows.
  void _refreshAfter(Future<Object?> navigation) {
    navigation.then((_) {
      if (mounted) _refreshAll();
    });
  }

  /// Runs whenever the notifications change. A notice id that has not been
  /// seen before, for an offer event, means the offers list may have changed.
  /// Read marks and deletions create no new ids, so they are ignored.
  void _onNoticesChanged() {
    var fresh = false;
    for (final notice in _notices.items) {
      if (notice.type.isOfferNotice && _seenOfferNoticeIds.add(notice.id)) {
        fresh = true;
      }
    }
    if (fresh) _loadReceivedOffers();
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
    final chosenId = _selectedItemId;
    final want = _wantController.text.trim();
    final wantKey = normalizeModelKey(want);

    if (chosenId == null) {
      _showMessage('Choose an item you have.');
      return;
    }
    if (want.isEmpty || wantKey.isEmpty) {
      _showMessage('Type the item you want.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _searching = true);
    try {
      // Fresh data, so the search never uses an old snapshot.
      final snapshot = await _readSnapshot();

      final matching = [
        for (final item in snapshot.inventory)
          if (item.id == chosenId) item,
      ];
      if (matching.isEmpty) {
        if (mounted) {
          setState(() {
            _snapshot = snapshot;
            _selectedItemId = null;
          });
        }
        _showMessage('That item is no longer available. Pick another.');
        return;
      }

      final item = matching.first;
      final leg = snapshot.legFor(item);
      if (leg.hasLockedItem) {
        _showMessage(
          'An item in this post is in a trade right now. Try again once that trade ends.',
        );
        return;
      }

      final results = snapshot.finder().searchFor(leg, wantKey);

      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _results = results;
        _resultsTitle = 'Trades for ${item.title} → $want';
        _hasSearched = true;
      });
      await _signCovers(results.map((m) => m.post));
    } catch (e) {
      debugPrint('Find trade failed: $e');
      _showMessage(
        'Search failed. Check your connection and try again.',
        kind: AppMessageKind.error,
      );
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _swapFields() {
    final current = _selectedItem;
    final typedKey = normalizeModelKey(_wantController.text);

    String? newSelectedId;
    if (typedKey.isNotEmpty) {
      for (final item in _inventory) {
        if (normalizeModelKey(item.title) == typedKey) {
          newSelectedId = item.id;
          break;
        }
      }
      if (newSelectedId == null) {
        _showMessage(
          'That item is not in your inventory, so "I have" was cleared.',
        );
      }
    }

    setState(() {
      _selectedItemId = newSelectedId;
      _wantController.text = current?.title ?? '';
      _results = [];
      _hasSearched = false;
    });
  }

  /// Fills the "I want" field from a trending item. The user still picks
  /// one of their own items and taps Find trade.
  void _useTrendingWant(String label) {
    _wantController.text = label;
    _wantController.selection = TextSelection.collapsed(offset: label.length);
    _showMessage('Pick one of your items, then tap Find trade.');
  }

  /// Opens the product page of a direct match. Making an offer happens there.
  void _openPost(PostListing post) {
    _refreshAfter(Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PostDetailsScreen(postId: post.postId),
      ),
    ));
  }

  /// Opens a match. A cycle opens the Trade Chain screen, where it can be
  /// proposed. A direct match opens the post.
  void _openMatch(TradeMatch match) {
    final ring = match.ring;
    if (match.isCycle && ring != null) {
      _refreshAfter(Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TradeChainScreen(
            ring: ring,
            fromSearch: match.fromSearch,
            wantKey: match.wantKey,
          ),
        ),
      ));
      return;
    }
    _openPost(match.post);
  }

  void _openSeeAll(String title, List<TradeMatch> matches) {
    _refreshAfter(Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AllListingsScreen(
          title: title,
          matches: matches,
          urlFor: _urlFor,
          onMatchTap: _openMatch,
        ),
      ),
    ));
  }

  void _openOffer(OfferSummary offer) {
    _refreshAfter(Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OfferDetailsScreen(
          offer: offer,
          service: _offersService,
        ),
      ),
    ));
  }

  /// Bottom-bar tabs. Home stays at the bottom of the stack, and the other
  /// tabs replace each other, so the stack never grows. Coming back to Home
  /// refreshes it.
  void _onTab(OmniTab tab) {
    if (tab == OmniTab.home) return;
    _refreshAfter(OmniNav.goToTab(context, tab, current: OmniTab.home));
  }

  void _addItem() => _refreshAfter(Navigator.pushNamed(context, '/add-item'));

  /// "View all offers" and "Open Trades". This is a push from Home, so the
  /// Trades screen shows a back arrow to return here.
  void _openTrades() => _refreshAfter(Navigator.pushNamed(context, '/trades'));

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const OmniAppBar(title: Text('OmniSwap'), isRoot: true),
      body: RefreshIndicator(
        onRefresh: _refreshAll,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: _bottomClearance),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _HomeHero(firstName: _firstName, summary: _summary),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _InsightStrip(summary: _summary),
                    const SizedBox(height: AppSpacing.xl),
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
                    _TrendingSection(
                      items: _summary?.trending ?? const [],
                      onTap: _useTrendingWant,
                    ),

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
                      emptyText: _inventory.isEmpty
                          ? 'Add an item to see who wants it.'
                          : 'No one has asked for your items yet.',
                      emptyActionLabel:
                      _inventory.isEmpty ? 'Add an item' : null,
                      onEmptyAction: _inventory.isEmpty ? _addItem : null,
                      loading: _loadingListings && _matchPosts.isEmpty,
                      urlFor: _urlFor,
                      onMatchTap: _openMatch,
                    ),

                    const SizedBox(height: AppSpacing.xl),
                    SectionHeader(
                      title: 'Offers for you',
                      subtitle: _receivedOffers.isEmpty
                          ? null
                          : 'Waiting for your answer',
                      actionLabel: _receivedOffers.isEmpty ? null : 'See all',
                      onAction: _openTrades,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _buildOffersSection(),

                    const SizedBox(height: AppSpacing.xl),
                    _ProgressCard(summary: _summary, onTap: _openTrades),
                    const SizedBox(height: AppSpacing.md),
                    _BadgesCard(summary: _summary),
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
  // Offers for you
  // ---------------------------------------------------------------------------

  Widget _buildOffersSection() {
    if (_loadingOffers && _receivedOffers.isEmpty) {
      return const SizedBox(
        height: 120,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_receivedOffers.isEmpty) {
      return _EmptyRow(
        icon: _offersFailed ? Icons.cloud_off_rounded : Icons.inbox_outlined,
        text: _offersFailed
            ? 'Could not load offers. Pull down to retry.'
            : 'Offers on your posts show up here. '
            'You can also find them under Trades.',
        actionLabel: 'Open Trades',
        onAction: _openTrades,
      );
    }

    final shown = _receivedOffers.take(3).toList();
    final hidden = _receivedOffers.length - shown.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final offer in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _IncomingOfferCard(
              offer: offer,
              onTap: () => _openOffer(offer),
            ),
          ),
        if (hidden > 0)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _openTrades,
              child: Text('View all ${_receivedOffers.length} offers'),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Swap card: I have / I want / swap / Find Trade
  // ---------------------------------------------------------------------------

  Widget _buildSwapCard() {
    final colors = context.colors;
    final items = _inventory;
    final selected = _selectedItem;
    final loading = _loadingListings && _snapshot == null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Find a swap', style: context.texts.titleLarge),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Pick one of your items, then say what you want.',
            style: context.texts.bodySmall,
          ),
          const SizedBox(height: AppSpacing.lg),
          if (!loading && items.isEmpty) ...[
            const InfoBanner(
              icon: Icons.inventory_2_outlined,
              message: 'Your inventory is empty. Add an item to start swapping.',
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
              value: selected?.id,
              isExpanded: true,
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.inventory_2_outlined,
                    color: colors.primary),
                hintText: loading ? 'Loading your items...' : 'Select an item',
              ),
              items: [
                for (final item in items)
                  DropdownMenuItem<String>(
                    value: item.id,
                    child: Text(
                      item.isPosted ? '${item.title} · posted' : item.title,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: items.isEmpty
                  ? null
                  : (value) => setState(() => _selectedItemId = value),
            ),
            if (selected != null && !selected.isPosted) ...[
              const SizedBox(height: AppSpacing.sm),
              const InfoBanner(
                icon: Icons.lock_open_outlined,
                message: 'Not posted. You can still search with this item and '
                    'make offers from your inventory.',
              ),
            ],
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
// Hero: greeting, a live line, and three stat tiles
// -----------------------------------------------------------------------------

class _HomeHero extends StatelessWidget {
  const _HomeHero({required this.firstName, required this.summary});

  final String firstName;
  final HomeSummary? summary;

  /// One line that changes with what is happening, most urgent first.
  static String _liveLine(HomeSummary? s) {
    if (s == null) return 'What would you like to swap today?';
    final demand = s.itemsInDemand;
    if (demand > 0) {
      return '$demand of your items ${demand == 1 ? 'is' : 'are'} wanted right now';
    }
    final offers = s.pendingReceived;
    if (offers > 0) {
      return '$offers ${offers == 1 ? 'offer is' : 'offers are'} waiting for your answer';
    }
    final traders = s.tradersInCity;
    if (traders > 0) {
      return '$traders ${traders == 1 ? 'trader' : 'traders'} near you have posts up';
    }
    return 'What would you like to swap today?';
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final onHero = context.semantic.onMedia;
    final s = summary;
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
          Text(greeting, style: texts.headlineMedium?.copyWith(color: onHero)),
          const SizedBox(height: AppSpacing.xs),
          Text(
            _liveLine(s),
            style: texts.bodyMedium?.copyWith(
              color: onHero.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  icon: Icons.star_rounded,
                  value: s == null ? '–' : s.rating.toStringAsFixed(1),
                  label: 'Rating',
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _StatTile(
                  icon: Icons.handshake_outlined,
                  value: '${s?.completedTrades ?? 0}',
                  label: 'Trades done',
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _StatTile(
                  icon: Icons.sync_rounded,
                  value: '${s?.activeTrades ?? 0}',
                  label: 'In progress',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final onHero = context.semantic.onMedia;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: onHero.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: onHero),
          const SizedBox(height: AppSpacing.sm),
          Text(
            value,
            style: texts.titleLarge?.copyWith(color: onHero),
          ),
          Text(
            label,
            style: texts.labelMedium?.copyWith(
              color: onHero.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Insight strip: four numbers that change as the market changes
// -----------------------------------------------------------------------------

class _InsightStrip extends StatelessWidget {
  const _InsightStrip({required this.summary});

  final HomeSummary? summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    String value(int? n) => s == null ? '–' : '${n ?? 0}';

    final tiles = [
      _InsightTile(
        icon: Icons.fiber_new_rounded,
        value: value(s?.newPosts24h),
        label: 'new posts in 24h',
      ),
      _InsightTile(
        icon: Icons.place_rounded,
        value: value(s?.postsInCity),
        label: 'posts near you',
      ),
      _InsightTile(
        icon: Icons.local_fire_department_rounded,
        value: value(s?.itemsInDemand),
        label: 'of your items wanted',
      ),
      _InsightTile(
        icon: Icons.inbox_rounded,
        value: value(s?.pendingReceived),
        label: 'offers for you',
      ),
    ];

    return SizedBox(
      height: 104,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: tiles.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (_, i) => tiles[i],
      ),
    );
  }
}

class _InsightTile extends StatelessWidget {
  const _InsightTile({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;

    return SizedBox(
      width: 150,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: colors.primary),
            const Spacer(),
            Text(value, style: texts.titleLarge),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: texts.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Trending: the most wanted items across OmniSwap
// -----------------------------------------------------------------------------

class _TrendingSection extends StatelessWidget {
  const _TrendingSection({required this.items, required this.onTap});

  final List<TrendingWant> items;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Trending right now',
          subtitle: 'Most wanted across OmniSwap. Tap to search for it.',
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final want in items)
              ActionChip(
                avatar: Icon(
                  Icons.local_fire_department_rounded,
                  size: 18,
                  color: colors.primary,
                ),
                label: Text('${want.label} · ${want.posts}'),
                onPressed: () => onTap(want.label),
              ),
          ],
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Progress and badges
// -----------------------------------------------------------------------------

/// Completed-trade milestones, in order. Each one is a badge.
const List<(int, String)> _milestones = [
  (1, 'First trade'),
  (5, 'Five swaps'),
  (10, 'Ten swaps'),
];

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.summary, required this.onTap});

  final HomeSummary? summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;
    final s = summary;
    final done = s?.completedTrades ?? 0;

    (int, String)? next;
    for (final milestone in _milestones) {
      if (done < milestone.$1) {
        next = milestone;
        break;
      }
    }

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Your swap progress', style: texts.titleMedium),
              ),
              Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${s?.activeTrades ?? 0} in progress · $done completed',
            style: texts.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          if (next != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                value: (done / next.$1).clamp(0.0, 1.0).toDouble(),
                minHeight: 8,
                backgroundColor: colors.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Next badge: ${next.$2} · $done of ${next.$1}',
              style: texts.labelMedium,
            ),
          ] else
            Text('Every badge earned. Keep swapping!', style: texts.labelMedium),
        ],
      ),
    );
  }
}

class _BadgesCard extends StatelessWidget {
  const _BadgesCard({required this.summary});

  final HomeSummary? summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final badges = <(IconData, String)>[];

    if (s != null) {
      if (s.completedTrades >= 1) {
        badges.add((Icons.emoji_events_outlined, 'First trade'));
      }
      if (s.completedTrades >= 5) {
        badges.add((Icons.workspace_premium_outlined, 'Five swaps'));
      }
      if (s.completedTrades >= 10) {
        badges.add((Icons.military_tech_outlined, 'Ten swaps'));
      }
      if (s.rating >= 4.5 && s.completedTrades >= 3) {
        badges.add((Icons.star_rounded, 'Top rated'));
      }
      if (s.activeTrades >= 1) {
        badges.add((Icons.sync_rounded, 'Trading now'));
      }
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Badges'),
          const SizedBox(height: AppSpacing.md),
          if (badges.isEmpty)
            const InfoBanner(
              icon: Icons.lock_outline_rounded,
              message: 'Complete your first trade to earn a badge.',
            )
          else
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final badge in badges)
                  StatusChip(
                    label: badge.$2,
                    icon: badge.$1,
                    tone: ChipTone.primary,
                  ),
              ],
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

/// One offer someone made on one of my posts.
class _IncomingOfferCard extends StatelessWidget {
  const _IncomingOfferCard({required this.offer, required this.onTap});

  final OfferSummary offer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;
    final lead = offer.offered.isEmpty ? null : offer.offered.first;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: ItemPhoto(url: lead?.url, iconSize: 22),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${offer.otherName} offers',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  offer.offeredTitle.isEmpty ? 'Items' : offer.offeredTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.bodyMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  'for ${offer.postTitle} · ${offer.createdLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
        ],
      ),
    );
  }
}