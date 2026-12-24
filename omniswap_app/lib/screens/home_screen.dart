// lib/screens/home_screen.dart
import 'package:flutter/material.dart';

import '../controllers/profile_avatar_controller.dart';
import '../models/inventory_item.dart';
import '../models/offer_summary.dart';
import '../models/post_listing.dart';
import '../models/trade_match.dart';
import '../models/trade_summary.dart';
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
import 'package:flutter/services.dart';

/// Room under the list, so the last row clears the docked button and the bar.
const double _bottomClearance = 120;

/// Height of the greeting block inside the curved header.
const double _greetingHeight = 76;

/// Wraps a widget in the page's side margins.
Widget _pad(Widget child) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
  child: child,
);

/// "Good morning", "Good afternoon" or "Good evening", by the device clock.
String _greeting(DateTime now) {
  final hour = now.hour;
  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';
  return 'Good evening';
}

/// "Last swap 6 Dec · Member since 15 Nov", using only the dates we have.
String? _footerLine(DateTime? lastTrade, DateTime? memberSince) {
  final parts = [
    if (lastTrade != null) 'Last swap ${shortDate(lastTrade)}',
    if (memberSince != null) 'Member since ${shortDate(memberSince)}',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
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
  final OffersService _offersService = OffersService();
  final TextEditingController _wantController = TextEditingController();

  /// The last successful read. Null until the first load finishes.
  _Snapshot? _snapshot;

  /// Matches for each starting point, keyed by leg id.
  Map<String, List<TradeMatch>> _matchesByLegId = {};
  bool _loadingListings = true;

  /// Signed photo URLs, keyed by storage path.
  final Map<String, String> _urlByPath = {};

  // Find a swap
  String? _selectedItemId;
  bool _searching = false;
  bool _hasSearched = false;
  String _resultsTitle = '';
  List<TradeMatch> _results = [];

  // Offers made to me that are still waiting for my answer.
  List<OfferSummary> _receivedOffers = [];
  bool _loadingOffers = true;
  bool _offersFailed = false;
  int _offersRequest = 0;

  // Counts, trends and the rating for the hero card and the activity row.
  HomeSummary? _summary;

  // A new offer notice means the offers list may have changed.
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

    return _Snapshot(me: me, inventory: inventory, mine: mine, others: others);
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

  /// Loads the offers made to me that are still pending. Same filter as the
  /// Trades tab, so both screens always show the same offers.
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
  // Next up: one action, chosen from what needs attention most
  // ---------------------------------------------------------------------------

  /// The single most useful next step. Returns null while the first load is
  /// still running, so a brand-new user is not told to add an item by mistake.
  Widget? _buildNextUp() {
    if (_snapshot == null) return null;

    final offers = _receivedOffers.length;
    final trades = _summary?.activeTrades ?? 0;
    final unposted = _inventory.where((i) => i.canPost).length;

    if (offers > 0) {
      return _NextUpCard(
        icon: Icons.local_offer_outlined,
        title: '$offers ${offers == 1 ? 'offer is' : 'offers are'} waiting',
        body: 'Review them and accept the one you like best.',
        action: 'Review',
        onTap: _openTrades,
      );
    }
    if (trades > 0) {
      return _NextUpCard(
        icon: Icons.sync_rounded,
        title: '$trades ${trades == 1 ? 'trade is' : 'trades are'} in progress',
        body: 'Meet up, check the items, and verify with the trade code.',
        action: 'Open',
        onTap: _openTrades,
      );
    }
    if (unposted > 0) {
      return _NextUpCard(
        icon: Icons.storefront_outlined,
        title: '$unposted ${unposted == 1 ? 'item is' : 'items are'} not posted',
        body: 'Posting lets traders find you and make offers.',
        action: 'Post',
        onTap: () => _onTab(OmniTab.inventory),
      );
    }
    if (_inventory.isEmpty) {
      return _NextUpCard(
        icon: Icons.add_a_photo_outlined,
        title: 'Add your first item',
        body: 'Add a photo and a few details to start swapping.',
        action: 'Add',
        onTap: _addItem,
      );
    }
    return _NextUpCard(
      icon: Icons.travel_explore_rounded,
      title: 'Explore what others offer',
      body: 'Browse posts and make an offer on something you need.',
      action: 'Browse',
      onTap: () => _onTab(OmniTab.browse),
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final unposted = _inventory.where((i) => i.canPost).length;
    final summary = _summary;
    final next = _buildNextUp();

    final children = <Widget>[
      _pad(_YourTradingCard(summary: summary, onTap: _openTrades)),
      if (next != null) ...[
        const SizedBox(height: AppSpacing.lg),
        _pad(next),
      ],
      const SizedBox(height: AppSpacing.xl),
      _pad(_buildSwapCard()),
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
      if (summary != null) ...[
        const SizedBox(height: AppSpacing.xl),
        _pad(const SectionHeader(
          title: 'Around you',
          subtitle: 'Activity across OmniSwap',
        )),
        const SizedBox(height: AppSpacing.md),
        _pad(_buildAroundYou(summary)),
      ],
      const SizedBox(height: AppSpacing.xl),
      _pad(SectionHeader(
        title: 'Offers for you',
        subtitle: _receivedOffers.isEmpty
            ? 'Waiting for your answer'
            : '${_receivedOffers.length} waiting for your answer',
        actionLabel: _receivedOffers.isEmpty ? null : 'See all',
        onAction: _openTrades,
      )),
      const SizedBox(height: AppSpacing.md),
      _pad(_buildOffersSection()),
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
    ];

    return OmniScaffold(
      appBar: OmniAppBar(
        title: const _BrandTitle(),
        isRoot: true,
        bottom: _HeaderGreeting(
          firstName: _firstName,
          height: _greetingHeight,
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refreshAll,
        edgeOffset: kHeaderCurveDepth + AppSpacing.sm,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(
            top: AppSpacing.xxl,
            bottom: _bottomClearance,
          ),
          children: children,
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

  /// Three numbers about the wider app, from one summary read.
  Widget _buildAroundYou(HomeSummary s) {
    return Row(
      children: [
        Expanded(
          child: _AroundYouTile(
            icon: Icons.new_releases_outlined,
            value: s.newPosts24h,
            label: 'New posts today',
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _AroundYouTile(
            icon: Icons.location_city_rounded,
            value: s.postsInCity,
            label: 'Posts in your city',
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _AroundYouTile(
            icon: Icons.favorite_border_rounded,
            value: s.itemsInDemand,
            label: 'Your items wanted',
          ),
        ),
      ],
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
                  boxShadow: [
                    BoxShadow(
                      color: colors.secondary.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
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
          const SizedBox(height: AppSpacing.xl),
          if (!loading && items.isEmpty)
            _EmptyInventory(onAdd: _addItem)
          else ...[
            const _StepLabel(number: '1', label: 'I have'),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<String>(
              value: selected?.id,
              isExpanded: true,
              decoration: InputDecoration(
                prefixIcon:
                Icon(Icons.inventory_2_outlined, color: colors.primary),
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
            // The connector: a swap button between the two steps.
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
            const _StepLabel(number: '2', label: 'I want'),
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
// Header: brand in the bar, greeting inside the curve
// -----------------------------------------------------------------------------

/// The brand in the header: a yellow swap badge and the app name.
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

/// The greeting under the toolbar. It is pinned to the bottom of its box, with
/// space above the curve, so the text never touches the curved edge.
class _HeaderGreeting extends StatelessWidget implements PreferredSizeWidget {
  const _HeaderGreeting({required this.firstName, required this.height});

  final String firstName;
  final double height;

  @override
  Size get preferredSize => Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final onHero = context.semantic.onMedia;
    final name = firstName.isEmpty ? 'Welcome back' : 'Hi, $firstName';

    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        bottom: AppSpacing.sm,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _greeting(DateTime.now()),
            maxLines: 1,
            style: texts.labelLarge?.copyWith(
              color: onHero.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: texts.headlineSmall?.copyWith(
              color: onHero,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// YOUR TRADING: the hero card, on the shared hero background
// -----------------------------------------------------------------------------

class _YourTradingCard extends StatelessWidget {
  const _YourTradingCard({required this.summary, required this.onTap});

  final HomeSummary? summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final onHero = context.semantic.onMedia;
    final s = summary;
    final footer = _footerLine(s?.lastTradeAt, s?.memberSince);

    return OmniHeroBackground(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'YOUR TRADING',
                      style: texts.labelSmall?.copyWith(
                        color: onHero.withValues(alpha: 0.7),
                        letterSpacing: 1.2,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.auto_graph_rounded,
                      size: 18,
                      color: onHero.withValues(alpha: 0.6),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _StatMetric(
                          icon: Icons.star_rounded,
                          iconBackground: colors.secondary,
                          iconColor: colors.onSecondary,
                          value: s == null ? '–' : s.rating.toStringAsFixed(1),
                          label: 'Rating',
                          color: onHero,
                        ),
                      ),
                      _StatDivider(color: onHero),
                      Expanded(
                        child: _StatMetric(
                          icon: Icons.handshake_rounded,
                          iconBackground: onHero.withValues(alpha: 0.14),
                          iconColor: onHero,
                          value: '${s?.completedTrades ?? 0}',
                          label: 'Swaps done',
                          color: onHero,
                        ),
                      ),
                      _StatDivider(color: onHero),
                      Expanded(
                        child: _StatMetric(
                          icon: Icons.sync_rounded,
                          iconBackground: onHero.withValues(alpha: 0.14),
                          iconColor: onHero,
                          value: '${s?.activeTrades ?? 0}',
                          label: 'In progress',
                          color: onHero,
                        ),
                      ),
                    ],
                  ),
                ),
                if (footer != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Container(height: 1, color: onHero.withValues(alpha: 0.14)),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    footer,
                    style: texts.bodySmall?.copyWith(
                      color: onHero.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatMetric extends StatelessWidget {
  const _StatMetric({
    required this.icon,
    required this.iconBackground,
    required this.iconColor,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final Color iconBackground;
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
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: iconBackground,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 19, color: iconColor),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          value,
          style: texts.titleLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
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
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      color: color.withValues(alpha: 0.18),
    );
  }
}

// -----------------------------------------------------------------------------
// Next up: one action card
// -----------------------------------------------------------------------------

class _NextUpCard extends StatelessWidget {
  const _NextUpCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;

  /// Short word for what the tap does, such as "Review" or "Post".
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return AppCard(
      onTap: onTap,
      highlighted: true,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: colors.secondary,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(icon, size: 24, color: colors.onSecondary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionLabel('Next up'),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(body, style: texts.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                action,
                style: texts.labelMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Icon(Icons.arrow_forward_rounded,
                  size: 18, color: colors.primary),
            ],
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Around you: three activity numbers
// -----------------------------------------------------------------------------

class _AroundYouTile extends StatelessWidget {
  const _AroundYouTile({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(icon, size: 18, color: colors.primary),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('$value', style: texts.titleLarge),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: texts.bodySmall,
          ),
        ],
      ),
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

  static const double _rowHeight = 210;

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
    final extra = offer.offered.length - 1;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                width: 60,
                height: 60,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: ItemPhoto(url: lead?.url, iconSize: 22),
                ),
              ),
              if (extra > 0)
                Positioned(
                  right: -6,
                  bottom: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.secondary,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(color: colors.surface, width: 2),
                    ),
                    child: Text(
                      '+$extra',
                      style: texts.labelMedium?.copyWith(
                        color: colors.onSecondary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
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
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.chevron_right_rounded,
                size: 20, color: colors.primary),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Empty inventory and the step label for the swap card
// -----------------------------------------------------------------------------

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

class _StepLabel extends StatelessWidget {
  const _StepLabel({required this.number, required this.label});

  final String number;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primary,
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: context.texts.labelMedium?.copyWith(
              color: colors.onPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(label.toUpperCase(), style: context.texts.labelSmall),
      ],
    );
  }
}