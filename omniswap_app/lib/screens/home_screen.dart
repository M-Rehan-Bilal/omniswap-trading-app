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
import '../widgets/common/common.dart';
import '../widgets/listing_card.dart';
import '../widgets/omni_bottom_bar.dart';
import 'all_listings_screen.dart';
import 'offer_details_screen.dart';
import 'post_details_screen.dart';
import 'trade_chain_screen.dart';

/// Room under the scroll content, so the last row clears the bottom bar.
const double _bottomClearance = 110;

/// Completed-trade milestones, in order. Each one is a badge.
const List<(int, String)> _milestones = [
  (1, 'First trade'),
  (5, 'Five swaps'),
  (10, 'Ten swaps'),
];

/// Wraps a widget in the page's side margins.
Widget _pad(Widget child) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
  child: child,
);

/// The first milestone not yet reached, or null when all are earned.
(int, String)? _nextMilestone(int done) {
  for (final milestone in _milestones) {
    if (done < milestone.$1) return milestone;
  }
  return null;
}

/// "Good morning", "Good afternoon" or "Good evening", by the device clock.
String _greeting(DateTime now) {
  final hour = now.hour;
  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';
  return 'Good evening';
}

/// One line that changes with what is happening, most urgent first.
String _liveLine(HomeSummary? s) {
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

  /// Matches for each starting point, keyed by leg id.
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

  // Counts and trends for the stats, insights, badges and progress.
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
      setState(() => _offersFailed = true);
    } finally {
      if (mounted && request == _offersRequest) {
        setState(() => _loadingOffers = false);
      }
    }
  }

  /// Loads the counts and trends. A failure keeps the last values on screen.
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
  void _refreshAfter(Future<Object?> navigation) {
    navigation.then((_) {
      if (mounted) _refreshAll();
    });
  }

  /// Runs whenever the notifications change. A new offer notice means the
  /// offers list may have changed. Read marks and deletions are ignored.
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
  /// one of their own items and taps Find trades.
  void _useTrendingWant(String label) {
    _wantController.text = label;
    _wantController.selection = TextSelection.collapsed(offset: label.length);
    _showMessage('Pick one of your items, then tap Find trades.');
  }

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

  /// Bottom-bar tabs. Home stays at the bottom of the stack, and coming back
  /// to Home refreshes it.
  void _onTab(OmniTab tab) {
    if (tab == OmniTab.home) return;
    _refreshAfter(OmniNav.goToTab(context, tab, current: OmniTab.home));
  }

  void _addItem() => _refreshAfter(Navigator.pushNamed(context, '/add-item'));

  /// Opens the Trades tab as a pushed screen, so it has a back arrow.
  void _openTrades() => _refreshAfter(Navigator.pushNamed(context, '/trades'));

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final unposted = _inventory.where((i) => i.canPost).length;
    final summary = _summary;

    return Scaffold(
      appBar: const OmniAppBar(title: _BrandTitle(), isRoot: true),
      body: RefreshIndicator(
        onRefresh: _refreshAll,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(
            top: AppSpacing.lg,
            bottom: _bottomClearance,
          ),
          children: [
            _pad(_GreetingBlock(firstName: _firstName, summary: summary)),
            const SizedBox(height: AppSpacing.lg),
            _pad(_StatsHero(summary: summary)),
            const SizedBox(height: AppSpacing.xl),
            _pad(_buildSwapCard()),
            if (unposted > 0 && _inventory.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              _pad(_TipCard(
                message:
                '$unposted ${unposted == 1 ? 'item is' : 'items are'} not '
                    'posted yet. Posting lets traders find you.',
                actionLabel: 'Post now',
                onAction: () => _onTab(OmniTab.inventory),
              )),
            ],
            if (_hasSearched) ...[
              const SizedBox(height: AppSpacing.xl),
              _pad(SectionHeader(title: 'Results', subtitle: _resultsTitle)),
              const SizedBox(height: AppSpacing.md),
              _CardRow(
                matches: _results,
                emptyText: 'No trades found right now. Try a shorter name, '
                    'such as "iPhone" instead of "iPhone 15 Pro".',
                loading: false,
                urlFor: _urlFor,
                onMatchTap: _openMatch,
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            _pad(SectionHeader(
              title: 'Matches for you',
              subtitle: _matchPosts.isEmpty
                  ? 'Traders who want what you have'
                  : '${_matchPosts.length} '
                  '${_matchPosts.length == 1 ? 'trader wants' : 'traders want'} '
                  'what you have',
              actionLabel: _matchPosts.isEmpty ? null : 'See all',
              onAction: () => _openSeeAll('Matches for you', _matchPosts),
            )),
            const SizedBox(height: AppSpacing.md),
            _CardRow(
              matches: _matchPosts,
              emptyText: _inventory.isEmpty
                  ? 'Add an item to see who wants it.'
                  : 'No one has asked for your items yet.',
              emptyActionLabel: _inventory.isEmpty ? 'Add an item' : null,
              onEmptyAction: _inventory.isEmpty ? _addItem : null,
              loading: _loadingListings && _matchPosts.isEmpty,
              urlFor: _urlFor,
              onMatchTap: _openMatch,
            ),
            const SizedBox(height: AppSpacing.xl),
            _pad(SectionHeader(
              title: 'Offers for you',
              subtitle: _receivedOffers.isEmpty
                  ? null
                  : 'Waiting for your answer',
              actionLabel: _receivedOffers.isEmpty ? null : 'See all',
              onAction: _openTrades,
            )),
            const SizedBox(height: AppSpacing.md),
            _pad(_buildOffersSection()),
            const SizedBox(height: AppSpacing.xl),
            _pad(const SectionHeader(
              title: 'Insights',
              subtitle: 'Tap a card to open it',
            )),
            const SizedBox(height: AppSpacing.md),
            _pad(_InsightGrid(
              summary: summary,
              onOffers: _openTrades,
              onBrowse: () => _onTab(OmniTab.browse),
              onWanted: () => _onTab(OmniTab.inventory),
            )),
            if ((summary?.trending ?? const []).isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xl),
              _pad(const SectionHeader(
                title: 'Trending now',
                subtitle: 'Most wanted across OmniSwap. Tap to search.',
              )),
              const SizedBox(height: AppSpacing.md),
              _pad(_TrendChips(
                items: summary!.trending,
                onTap: _useTrendingWant,
              )),
            ],
            const SizedBox(height: AppSpacing.xl),
            _pad(_JourneyCard(summary: summary, onTap: _openTrades)),
          ],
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
            : 'Offers on your posts show up here.',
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
  // Find a swap: I have → I want → Find trades
  // ---------------------------------------------------------------------------

  Widget _buildSwapCard() {
    final colors = context.colors;
    final texts = context.texts;
    final items = _inventory;
    final selected = _selectedItem;
    final loading = _loadingListings && _snapshot == null;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: colors.outlineVariant),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: colors.secondary,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(Icons.swap_horiz_rounded,
                    color: colors.onSecondary, size: 24),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Find a swap', style: texts.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Give what you have. Get what you want.',
                      style: texts.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (!loading && items.isEmpty)
            _EmptyInventory(onAdd: _addItem)
          else ...[
            const SectionLabel('I have'),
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
              const Align(
                alignment: Alignment.centerLeft,
                child: StatusChip(
                  label: 'Not posted yet',
                  icon: Icons.lock_open_outlined,
                  tone: ChipTone.primary,
                ),
              ),
            ],
            // The connector: a swap button between two lines.
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Divider(height: 1, color: colors.outlineVariant),
                  ),
                  Tooltip(
                    message: 'Swap the two fields',
                    child: Material(
                      color: colors.primaryContainer,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _swapFields,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          child: Icon(
                            Icons.swap_vert_rounded,
                            color: colors.primary,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Divider(height: 1, color: colors.outlineVariant),
                  ),
                ],
              ),
            ),
            const SectionLabel('I want'),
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
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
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
                    : const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search_rounded, size: 20),
                    SizedBox(width: AppSpacing.sm),
                    Text('Find trades'),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Header and greeting
// -----------------------------------------------------------------------------

/// The brand in the curved header: a yellow swap badge and the app name.
class _BrandTitle extends StatelessWidget {
  const _BrandTitle();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: colors.secondary,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(Icons.swap_horiz_rounded,
              size: 20, color: colors.onSecondary),
        ),
        const SizedBox(width: AppSpacing.sm),
        const Text('OmniSwap'),
      ],
    );
  }
}

/// Time-of-day greeting, the name, and the live status line.
class _GreetingBlock extends StatelessWidget {
  const _GreetingBlock({required this.firstName, required this.summary});

  final String firstName;
  final HomeSummary? summary;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final muted = context.colors.onSurfaceVariant;
    final name = firstName.isEmpty ? 'Welcome back' : 'Hi, $firstName';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _greeting(DateTime.now()),
          style: texts.labelLarge?.copyWith(color: muted),
        ),
        const SizedBox(height: 2),
        Text(
          name,
          style: texts.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: context.semantic.success,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                _liveLine(summary),
                style: texts.bodyMedium?.copyWith(color: muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Stats hero: rating, swaps done, in progress
// -----------------------------------------------------------------------------

class _StatsHero extends StatelessWidget {
  const _StatsHero({required this.summary});

  final HomeSummary? summary;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final colors = context.colors;
    final texts = context.texts;
    final onHero = semantic.onMedia;
    final s = summary;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.card,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [semantic.heroStart, semantic.heroEnd],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: -36,
                right: -28,
                child: _GlowCircle(
                  size: 130,
                  color: onHero.withValues(alpha: 0.07),
                ),
              ),
              Positioned(
                bottom: -44,
                left: -24,
                child: _GlowCircle(
                  size: 120,
                  color: colors.secondary.withValues(alpha: 0.12),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'YOUR TRADING',
                      style: texts.labelSmall?.copyWith(
                        color: onHero.withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(
                            child: _StatCell(
                              icon: Icons.star_rounded,
                              iconColor: colors.secondary,
                              value: s == null
                                  ? '–'
                                  : s.rating.toStringAsFixed(1),
                              label: 'Your rating',
                              color: onHero,
                            ),
                          ),
                          _StatDivider(color: onHero),
                          Expanded(
                            child: _StatCell(
                              icon: Icons.handshake_rounded,
                              iconColor: onHero,
                              value: '${s?.completedTrades ?? 0}',
                              label: 'Swaps done',
                              color: onHero,
                            ),
                          ),
                          _StatDivider(color: onHero),
                          Expanded(
                            child: _StatCell(
                              icon: Icons.sync_rounded,
                              iconColor: onHero,
                              value: '${s?.activeTrades ?? 0}',
                              label: 'In progress',
                              color: onHero,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: iconColor),
        const SizedBox(height: AppSpacing.xs),
        Text(
          value,
          style: texts.titleLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: texts.labelMedium?.copyWith(
            color: color.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      color: color.withValues(alpha: 0.18),
    );
  }
}

// -----------------------------------------------------------------------------
// Insights: a tappable 2 × 2 grid
// -----------------------------------------------------------------------------

class _InsightGrid extends StatelessWidget {
  const _InsightGrid({
    required this.summary,
    required this.onOffers,
    required this.onBrowse,
    required this.onWanted,
  });

  final HomeSummary? summary;
  final VoidCallback onOffers;
  final VoidCallback onBrowse;
  final VoidCallback onWanted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final semantic = context.semantic;
    final s = summary;

    String value(int? n) => s == null ? '–' : '${n ?? 0}';

    final newPosts = _InsightTile(
      icon: Icons.fiber_new_rounded,
      tone: colors.primary,
      toneBackground: colors.primaryContainer,
      value: value(s?.newPosts24h),
      label: 'New posts today',
      onTap: onBrowse,
    );
    final nearby = _InsightTile(
      icon: Icons.place_rounded,
      tone: semantic.success,
      toneBackground: semantic.successContainer,
      value: value(s?.postsInCity),
      label: 'Posts near you',
      onTap: onBrowse,
    );
    final wanted = _InsightTile(
      icon: Icons.local_fire_department_rounded,
      tone: colors.onSecondaryContainer,
      toneBackground: colors.secondary,
      value: value(s?.itemsInDemand),
      label: 'Your items wanted',
      onTap: onWanted,
      highlight: (s?.itemsInDemand ?? 0) > 0,
    );
    final offers = _InsightTile(
      icon: Icons.inbox_rounded,
      tone: colors.primary,
      toneBackground: colors.primaryContainer,
      value: value(s?.pendingReceived),
      label: 'Offers for you',
      onTap: onOffers,
      highlight: (s?.pendingReceived ?? 0) > 0,
    );

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: newPosts),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: nearby),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(child: wanted),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: offers),
          ],
        ),
      ],
    );
  }
}

class _InsightTile extends StatelessWidget {
  const _InsightTile({
    required this.icon,
    required this.tone,
    required this.toneBackground,
    required this.value,
    required this.label,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final Color tone;
  final Color toneBackground;
  final String value;
  final String label;
  final VoidCallback onTap;

  /// Draws a yellow border when there is something to act on.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return Material(
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(
          color: highlight ? colors.secondary : colors.outlineVariant,
          width: highlight ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: toneBackground,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 19, color: tone),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.arrow_outward_rounded,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                value,
                style: texts.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: texts.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Tip, empty inventory and trending chips
// -----------------------------------------------------------------------------

class _TipCard extends StatelessWidget {
  const _TipCard({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.secondary,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.lightbulb_rounded,
              size: 20,
              color: colors.onSecondary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              message,
              style: texts.bodyMedium?.copyWith(
                color: colors.onSecondaryContainer,
              ),
            ),
          ),
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: colors.onSecondaryContainer,
            ),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

class _EmptyInventory extends StatelessWidget {
  const _EmptyInventory({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.inventory_2_outlined,
            size: 30,
            color: colors.primary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text('Your inventory is empty', style: texts.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Add an item first, then you can find swaps for it.',
          textAlign: TextAlign.center,
          style: texts.bodySmall,
        ),
        const SizedBox(height: AppSpacing.lg),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add your first item'),
          ),
        ),
      ],
    );
  }
}

class _TrendChips extends StatelessWidget {
  const _TrendChips({required this.items, required this.onTap});

  final List<TrendingWant> items;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final want in items)
          _TrendChip(want: want, onTap: () => onTap(want.label)),
      ],
    );
  }
}

class _TrendChip extends StatelessWidget {
  const _TrendChip({required this.want, required this.onTap});

  final TrendingWant want;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return Material(
      color: colors.surface,
      shape: StadiumBorder(side: BorderSide(color: colors.outlineVariant)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                size: 18,
                color: colors.primary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  want.label,
                  overflow: TextOverflow.ellipsis,
                  style: texts.labelLarge,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: colors.secondary,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '${want.posts}',
                  style: texts.labelMedium?.copyWith(
                    color: colors.onSecondary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Journey: swap progress ring and badges in one card
// -----------------------------------------------------------------------------

class _JourneyCard extends StatelessWidget {
  const _JourneyCard({required this.summary, required this.onTap});

  final HomeSummary? summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final done = summary?.completedTrades ?? 0;
    final next = _nextMilestone(done);
    final progress =
    next == null ? 1.0 : (done / next.$1).clamp(0.0, 1.0).toDouble();

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 76,
                height: 76,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 7,
                      backgroundColor: colors.surfaceContainerHighest,
                      color: colors.primary,
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('$done', style: texts.titleLarge),
                        Text('swaps', style: texts.labelMedium),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Swap progress', style: texts.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      next == null
                          ? 'Every badge earned. Keep swapping!'
                          : 'Next badge: ${next.$2}',
                      style: texts.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      next == null
                          ? '$done completed'
                          : '$done of ${next.$1} swaps',
                      style: texts.labelMedium?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: colors.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.lg),
          const SectionLabel('Badges'),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              for (final badge in _badgesFor(summary))
                Expanded(child: _BadgeMedal(info: badge)),
            ],
          ),
        ],
      ),
    );
  }
}

class _BadgeInfo {
  const _BadgeInfo({
    required this.icon,
    required this.label,
    required this.earned,
  });

  final IconData icon;
  final String label;
  final bool earned;
}

List<_BadgeInfo> _badgesFor(HomeSummary? s) {
  final done = s?.completedTrades ?? 0;
  return [
    _BadgeInfo(
      icon: Icons.emoji_events_rounded,
      label: 'First trade',
      earned: done >= 1,
    ),
    _BadgeInfo(
      icon: Icons.workspace_premium_rounded,
      label: 'Five swaps',
      earned: done >= 5,
    ),
    _BadgeInfo(
      icon: Icons.military_tech_rounded,
      label: 'Ten swaps',
      earned: done >= 10,
    ),
    _BadgeInfo(
      icon: Icons.star_rounded,
      label: 'Top rated',
      earned: (s?.rating ?? 0) >= 4.5 && done >= 3,
    ),
    _BadgeInfo(
      icon: Icons.sync_rounded,
      label: 'Trading now',
      earned: (s?.activeTrades ?? 0) >= 1,
    ),
  ];
}

class _BadgeMedal extends StatelessWidget {
  const _BadgeMedal({required this.info});

  final _BadgeInfo info;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final earned = info.earned;

    return Column(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: earned ? colors.secondary : colors.surfaceContainerHighest,
            shape: BoxShape.circle,
            border: Border.all(
              color: earned ? colors.secondary : colors.outlineVariant,
              width: 2,
            ),
            boxShadow: earned ? AppShadows.card : null,
          ),
          child: Icon(
            earned ? info.icon : Icons.lock_outline_rounded,
            size: 22,
            color: earned ? colors.onSecondary : colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          info.label,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: texts.labelMedium?.copyWith(
            color: earned ? colors.onSurface : colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Shared listing and offer widgets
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
      return _pad(_EmptyRow(
        icon: Icons.search_off_rounded,
        text: emptyText,
        actionLabel: emptyActionLabel,
        onAction: onEmptyAction,
      ));
    }

    return SizedBox(
      height: _rowHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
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
            width: 58,
            height: 58,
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