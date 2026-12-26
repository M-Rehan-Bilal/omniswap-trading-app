// lib/screens/home_screen.dart
import 'dart:isolate';

import 'package:flutter/material.dart';

import '../controllers/profile_avatar_controller.dart';
import '../models/inventory_item.dart';
import '../models/offer_summary.dart';
import '../models/post_listing.dart';
import '../models/trade_match.dart';
import '../models/trade_summary.dart' show shortDate;
import '../navigation/omni_nav.dart';
import '../services/item_service.dart';
import '../services/notifications_service.dart';
import '../services/offers_service.dart';
import '../services/offers_store.dart';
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

/// Room under the list, so the last row clears the docked button and the bar.
const double _bottomClearance = 120;

/// Scroll offset after which the greeting has left the screen and the
/// header title takes over the greeting's job.
const double _collapseAt = 64;

const List<String> _weekdays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday',
  'Friday', 'Saturday', 'Sunday',
];

const List<String> _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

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

/// "SATURDAY, 26 DECEMBER".
String _dateLabel(DateTime now) =>
    '${_weekdays[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}'
        .toUpperCase();

/// "Last swap 6 Dec · Member since 15 Nov", using only the dates we have.
String? _footerLine(DateTime? lastTrade, DateTime? memberSince) {
  final parts = [
    if (lastTrade != null) 'Last swap ${shortDate(lastTrade)}',
    if (memberSince != null) 'Member since ${shortDate(memberSince)}',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Cycle matching for every starting point, on a background isolate.
///
/// The closure is created in this plain top-level function, so it captures
/// only the parameters. A closure created inside a State method would also
/// capture that method's context, which cannot be sent to another isolate.
Future<Map<String, List<TradeMatch>>> _matchLegsInBackground(
    List<PostListing> posts,
    String userId,
    List<PostListing> legs,
    ) {
  return Isolate.run<Map<String, List<TradeMatch>>>(
        () => matchAllLegs(posts, userId, legs),
  );
}

/// Find Trade search on a background isolate. Same capture rule as above.
Future<List<TradeMatch>> _searchInBackground(
    List<PostListing> posts,
    String userId,
    PostListing leg,
    String wantKey,
    ) {
  return Isolate.run<List<TradeMatch>>(
        () => TradeCycleFinder(posts: posts, userId: userId)
        .searchFor(leg, wantKey),
  );
}

/// A text field with no outline, so it can sit inside a styled container.
InputDecoration _plainField({
  String? hintText,
  Widget? prefixIcon,
  EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(vertical: 8),
}) {
  return InputDecoration(
    hintText: hintText,
    prefixIcon: prefixIcon,
    prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 28),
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
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TabRefresh<HomeScreen> {
  @override
  OmniTab get tab => OmniTab.home;

  @override
  Future<void> reloadTab() => _refreshAll();

  final TradeService _service = TradeService();
  final ItemService _itemService = ItemService();
  final OffersService _offersService = OffersService();
  final OffersStore _offersStore = OffersStore.instance;
  final ProfileAvatarController _profile = ProfileAvatarController.instance;
  final TextEditingController _wantController = TextEditingController();

  /// Drives the header title. It changes only when crossing [_collapseAt].
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<bool> _collapsed = ValueNotifier<bool>(false);

  /// The last successful read. Null until the first load finishes.
  _Snapshot? _snapshot;

  /// Merged matches for every starting point. Computed once per load.
  List<TradeMatch> _matches = const [];
  bool _loadingListings = true;

  /// Signed photo URLs, keyed by storage path.
  final Map<String, String> _urlByPath = {};

  // Find a swap
  String? _selectedItemId;
  bool _searching = false;
  bool _hasSearched = false;
  String _resultsTitle = '';
  List<TradeMatch> _results = [];

  /// Counts, trends and the rating for the trading card and the activity row.
  HomeSummary? _summary;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadListings();
    _loadSummary();
    _offersStore.addListener(_onOffersChanged);
    _profile.ensureLoaded();
    _profile.addListener(_onProfileChanged);
    NotificationsController.instance.ensureStarted();
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _collapsed.dispose();
    _offersStore.removeListener(_onOffersChanged);
    _profile.removeListener(_onProfileChanged);
    _wantController.dispose();
    super.dispose();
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

  String? _urlFor(PostListing post) {
    final path = post.coverPath;
    return path == null ? null : _urlByPath[path];
  }

  /// "Eesha Rehan" becomes "Eesha". Empty until the profile loads.
  String get _firstName {
    final name = _profile.displayName.trim();
    return name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;
  }

  // ---------------------------------------------------------------------------
  // Listeners
  // ---------------------------------------------------------------------------

  void _onOffersChanged() {
    if (mounted) setState(() {});
  }

  void _onProfileChanged() {
    if (mounted) setState(() {});
  }

  void _onScroll() {
    final collapsed = _scroll.hasClients && _scroll.offset > _collapseAt;
    if (_collapsed.value != collapsed) _collapsed.value = collapsed;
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

    final inventoryRead = _itemService.fetchMyInventory();
    final mineRead = _service.fetchMyActivePosts();
    final othersRead = _service.fetchOtherActivePosts();

    final all = await inventoryRead;
    final inventory = [
      for (final item in all)
        if (!item.inTrade) item,
    ];
    final mine = await mineRead;
    final others = await othersRead;

    return _Snapshot(me: me, inventory: inventory, mine: mine, others: others);
  }

  Future<void> _loadListings() async {
    if (mounted) setState(() => _loadingListings = true);
    try {
      final snapshot = await _readSnapshot();
      if (!mounted) return;

      // Show the inventory as soon as it is read. Matching runs separately
      // and must never hide the user's own items.
      setState(() {
        _snapshot = snapshot;
        if (_selectedItem == null) _selectedItemId = null;
      });

      // One starting point per post, or per inventory item that is not posted.
      final legs = <PostListing>[];
      final seen = <String>{};
      for (final item in snapshot.inventory) {
        final leg = snapshot.legFor(item);
        if (seen.add(leg.postId)) legs.add(leg);
      }

      final allPosts = [...snapshot.mine, ...snapshot.others];
      final byLeg = await _matchLegsInBackground(allPosts, snapshot.me, legs);
      if (!mounted) return;

      setState(() {
        _matches = mergeTradeMatches([
          for (final list in byLeg.values) ...list,
        ]);
      });

      await _signCovers(_matches.map((m) => m.post));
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

  /// Reloads everything on Home. Used by pull to refresh and tab revisits.
  Future<void> _refreshAll() async {
    await Future.wait<void>([
      _loadListings(),
      _loadSummary(),
      _offersStore.refresh(),
    ]);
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

      final allPosts = [...snapshot.mine, ...snapshot.others];
      final results = await _searchInBackground(
        allPosts,
        snapshot.me,
        leg,
        wantKey,
      );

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
            wantKey: match.wantKey,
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

  void _openOffer(OfferSummary offer) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OfferDetailsScreen(
          offer: offer,
          service: _offersService,
        ),
      ),
    ).then((_) => _offersStore.refresh());
  }

  /// Bottom-bar tabs. Home stays at the bottom of the stack.
  void _onTab(OmniTab tab) {
    if (tab == OmniTab.home) return;
    OmniNav.goToTab(context, tab, current: OmniTab.home);
  }

  void _addItem() {
    Navigator.pushNamed(context, '/add-item');
  }

  /// Opens the Trades tab as a pushed screen, so it has a back arrow.
  void _openTrades() => OmniNav.showTab(Navigator.of(context), OmniTab.trades);

  // ---------------------------------------------------------------------------
  // Sections
  // ---------------------------------------------------------------------------

  /// The single most useful next step. Null while the first load is still
  /// running, so a new user is not told to add an item by mistake.
  Widget? _buildNextUp() {
    if (_snapshot == null) return null;

    final offers = _offersStore.received.length;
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

  Widget _buildOffersHeader() {
    final count = _offersStore.received.length;
    return _SectionHead(
      title: 'Offers for you',
      subtitle: count == 0
          ? 'Waiting for your answer'
          : '$count waiting for your answer',
      actionLabel: count == 0 ? null : 'See all',
      onAction: _openTrades,
    );
  }

  Widget _buildOffersSection() {
    final store = _offersStore;
    final received = store.received;

    if (store.loading && received.isEmpty) {
      return const SizedBox(
        height: 120,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (received.isEmpty) {
      return _EmptyCard(
        icon: store.failed ? Icons.cloud_off_rounded : Icons.inbox_outlined,
        text: store.failed
            ? 'Could not load offers. Pull down to retry.'
            : 'Offers on your posts show up here.',
        actionLabel: 'Open Trades',
        onAction: _openTrades,
      );
    }

    final shown = received.take(3).toList();
    final hidden = received.length - shown.length;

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
              child: Text('View all ${received.length} offers'),
            ),
          ),
      ],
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
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    final matches = _matches;
    final next = _buildNextUp();
    final firstName = _firstName;

    return OmniScaffold(
      appBar: OmniAppBar(
        isRoot: true,
        title: ValueListenableBuilder<bool>(
          valueListenable: _collapsed,
          builder: (_, collapsed, __) => _HeaderTitle(
            collapsed: collapsed,
            firstName: firstName,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refreshAll,
        edgeOffset: kHeaderCurveDepth + AppSpacing.sm,
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          // The body starts under the header's curve, so the first row needs
          // room to clear the curve in the middle of the screen.
          padding: const EdgeInsets.only(
            top: AppSpacing.xxl,
            bottom: _bottomClearance,
          ),
          children: [
            // 1. Greeting. It scrolls away; the header title takes over.
            _GreetingSection(firstName: firstName, now: DateTime.now()),
            const SizedBox(height: AppSpacing.xl),

            // 2. Find a swap: the main feature, first on the screen.
            _pad(
              _FindSwapCard(
                inventory: _inventory,
                selected: _selectedItem,
                loading: _loadingListings && _snapshot == null,
                searching: _searching,
                wantController: _wantController,
                onSelect: (id) => setState(() => _selectedItemId = id),
                onSwap: _swapFields,
                onFind: _findTrade,
                onAddItem: _addItem,
              ),
            ),

            // 3. Results belong to the search card above them.
            if (_hasSearched) ...[
              const SizedBox(height: AppSpacing.xl),
              _pad(_SectionHead(title: 'Results', subtitle: _resultsTitle)),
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

            // 4. What needs attention right now.
            if (next != null) ...[
              const SizedBox(height: AppSpacing.xl),
              _pad(next),
            ],

            // 5. Identity and progress.
            const SizedBox(height: AppSpacing.xl),
            _pad(_YourTradingCard(summary: summary, onTap: _openTrades)),

            // 6. Incoming offers.
            const SizedBox(height: AppSpacing.xl),
            _pad(_buildOffersHeader()),
            const SizedBox(height: AppSpacing.md),
            _pad(_buildOffersSection()),

            // 7. Who wants what you have.
            const SizedBox(height: AppSpacing.xl),
            _pad(
              _SectionHead(
                title: 'Matches for you',
                subtitle: matches.isEmpty
                    ? 'Traders who want what you have'
                    : '${matches.length} '
                    '${matches.length == 1 ? 'trader wants' : 'traders want'} '
                    'what you have',
                actionLabel: matches.isEmpty ? null : 'See all',
                onAction: () => _openSeeAll('Matches for you', matches),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _CardRow(
              matches: matches,
              emptyText: _inventory.isEmpty
                  ? 'Add an item to see who wants it.'
                  : 'No one has asked for your items yet.',
              emptyActionLabel: _inventory.isEmpty ? 'Add an item' : null,
              onEmptyAction: _inventory.isEmpty ? _addItem : null,
              loading: _loadingListings && matches.isEmpty,
              urlFor: _urlFor,
              onMatchTap: _openMatch,
            ),

            // 8. Platform-wide activity.
            if (summary != null) ...[
              const SizedBox(height: AppSpacing.xl),
              _pad(
                const _SectionHead(
                  title: 'Around you',
                  subtitle: 'Activity across OmniSwap',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _pad(_buildAroundYou(summary)),
            ],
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
}

// -----------------------------------------------------------------------------
// Header
// -----------------------------------------------------------------------------

/// The header title. At the top it shows the brand. Once the greeting has
/// scrolled away, it cross-fades to "Hi, Eesha", so the header always has
/// a personal touch and its height never changes.
class _HeaderTitle extends StatelessWidget {
  const _HeaderTitle({required this.collapsed, required this.firstName});

  final bool collapsed;
  final String firstName;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final onHero = context.semantic.onMedia;
    final showGreeting = collapsed && firstName.isNotEmpty;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.4),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: showGreeting
          ? Text(
        'Hi, $firstName',
        key: const ValueKey('greeting'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: texts.titleLarge?.copyWith(
          color: onHero,
          fontWeight: FontWeight.w800,
        ),
      )
          : Row(
        key: const ValueKey('brand'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: colors.secondary,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(
              Icons.swap_horiz_rounded,
              size: 20,
              color: colors.onSecondary,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            'OmniSwap',
            style: texts.titleLarge?.copyWith(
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
// Greeting
// -----------------------------------------------------------------------------

class _GreetingSection extends StatelessWidget {
  const _GreetingSection({required this.firstName, required this.now});

  final String firstName;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final name = firstName.isEmpty ? '' : ', $firstName';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _dateLabel(now),
            style: texts.labelSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${_greeting(now)}$name',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: texts.headlineMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Ready for your next swap?',
            style: texts.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Find a swap
// -----------------------------------------------------------------------------

/// The main feature. Two steps and one button: pick what you have, name what
/// you want, then find trades. The swap button between the steps flips them.
class _FindSwapCard extends StatelessWidget {
  const _FindSwapCard({
    required this.inventory,
    required this.selected,
    required this.loading,
    required this.searching,
    required this.wantController,
    required this.onSelect,
    required this.onSwap,
    required this.onFind,
    required this.onAddItem,
  });

  final List<InventoryItem> inventory;
  final InventoryItem? selected;
  final bool loading;
  final bool searching;
  final TextEditingController wantController;
  final ValueChanged<String?> onSelect;
  final VoidCallback onSwap;
  final VoidCallback onFind;
  final VoidCallback onAddItem;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final semantic = context.semantic;
    final sel = selected;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: colors.outlineVariant),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [semantic.heroStart, semantic.heroEnd],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  boxShadow: [
                    BoxShadow(
                      color: semantic.heroEnd.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.swap_horiz_rounded,
                  color: colors.secondary,
                  size: 26,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Find a swap',
                      style: texts.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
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
          if (!loading && inventory.isEmpty)
            _EmptyInventoryPrompt(onAdd: onAddItem)
          else ...[
            _SwapSlot(
              number: 1,
              label: 'I have',
              footer: sel != null && !sel.isPosted
                  ? 'Not posted yet. Trades can still be found for it.'
                  : null,
              child: DropdownButtonFormField<String>(
                value: sel?.id,
                isExpanded: true,
                icon: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: colors.primary,
                ),
                decoration: _plainField(
                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                ),
                hint: Text(
                  loading ? 'Loading your items...' : 'Choose an item',
                  style: texts.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                items: [
                  for (final item in inventory)
                    DropdownMenuItem<String>(
                      value: item.id,
                      child: _ItemOption(item: item),
                    ),
                ],
                onChanged: inventory.isEmpty ? null : onSelect,
              ),
            ),
            _SwapConnector(onTap: onSwap),
            _SwapSlot(
              number: 2,
              label: 'I want',
              child: TextField(
                controller: wantController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => onFind(),
                style: texts.bodyLarge,
                cursorColor: colors.primary,
                decoration: _plainField(
                  hintText: 'e.g. iPhone, PS5, Laptop',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: colors.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: searching ? null : onFind,
                icon: searching
                    ? SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: colors.onSecondary,
                  ),
                )
                    : const Icon(Icons.search_rounded),
                label: Text(searching ? 'Searching...' : 'Find trades'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One step of the swap: a numbered label above its input.
class _SwapSlot extends StatelessWidget {
  const _SwapSlot({
    required this.number,
    required this.label,
    required this.child,
    this.footer,
  });

  final int number;
  final String label;
  final Widget child;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final note = footer;

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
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
                  '$number',
                  style: texts.labelMedium?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                label.toUpperCase(),
                style: texts.labelSmall?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          child,
          if (note != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(note, style: texts.bodySmall),
          ],
        ],
      ),
    );
  }
}

/// One inventory item inside the dropdown: a small photo and its title.
class _ItemOption extends StatelessWidget {
  const _ItemOption({required this.item});

  final InventoryItem item;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: SizedBox(
            width: 28,
            height: 28,
            child: ItemPhoto(url: item.coverUrl, iconSize: 14),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: texts.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// The swap button between the two steps. A thin line runs behind it.
class _SwapConnector extends StatelessWidget {
  const _SwapConnector({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SizedBox(
      height: 40,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 2,
            height: 40,
            decoration: BoxDecoration(
              color: colors.outlineVariant,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
          Tooltip(
            message: 'Swap the two fields',
            child: Material(
              color: colors.secondary,
              elevation: 2,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    Icons.swap_vert_rounded,
                    size: 20,
                    color: colors.onSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown inside the swap card when the inventory has nothing in it.
class _EmptyInventoryPrompt extends StatelessWidget {
  const _EmptyInventoryPrompt({required this.onAdd});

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
        Text(
          'Your inventory is empty',
          style: texts.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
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

// -----------------------------------------------------------------------------
// Section heading
// -----------------------------------------------------------------------------

/// A title with a short accent bar, an optional subtitle, and an optional action.
class _SectionHead extends StatelessWidget {
  const _SectionHead({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final sub = subtitle;
    final label = actionLabel;
    final action = onAction;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 4,
                    height: 18,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: texts.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              if (sub != null && sub.isNotEmpty) ...[
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: texts.bodySmall,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (label != null && action != null)
          TextButton(onPressed: action, child: Text(label)),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Your trading (navy hero card)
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
// Next up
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
              Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: colors.primary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Around you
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
          Text(
            '$value',
            style: texts.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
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
// Offers, matches and shared cards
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
      return _pad(_EmptyCard(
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
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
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
            child: Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.primary,
            ),
          ),
        ],
      ),
    );
  }
}