import 'package:flutter/material.dart';

import '../models/offer_summary.dart';
import '../models/trade_summary.dart';
import '../services/offers_service.dart';
import '../services/trade_list_service.dart';
import '../theme/omni_colors.dart';
import '../widgets/empty_state.dart';
import '../widgets/item_photo.dart';
import '../widgets/offer_bundle_card.dart' show OfferStatusBadge;
import '../widgets/omni_bottom_bar.dart';
import '../widgets/trade_status_badge.dart';
import 'history_screen.dart';
import 'offer_details_screen.dart';
import 'trade_screen.dart';

/// The Trades tab. It shows only current items: pending offers I sent,
/// pending offers made to me, and trades still in progress. Closed items
/// live in the History screen.
class MyOffersScreen extends StatefulWidget {
  const MyOffersScreen({super.key, this.service, this.tradeService});

  /// Optional, so tests can inject fake services.
  final OffersService? service;
  final TradeListService? tradeService;

  @override
  State<MyOffersScreen> createState() => _MyOffersScreenState();
}

class _MyOffersScreenState extends State<MyOffersScreen> {
  late final OffersService _service;
  late final TradeListService _tradeService;

  List<OfferSummary> _offers = [];
  bool _loading = true;
  String? _error;

  List<TradeSummary> _trades = [];
  bool _tradesLoading = true;
  String? _tradesError;

  /// The offer whose Cancel / Decline is running.
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? OffersService();
    _tradeService = widget.tradeService ?? TradeListService();
    _refreshAll();
  }

  // Current items only. Closed ones are in History.
  List<OfferSummary> get _sent =>
      [for (final o in _offers) if (o.isSent && o.isPending) o];

  List<OfferSummary> get _received =>
      [for (final o in _offers) if (!o.isSent && o.isPending) o];

  List<TradeSummary> get _accepted =>
      [for (final t in _trades) if (t.isActive) t];

  // ---------------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------------

  Future<void> _refreshAll({bool showSpinner = true}) async {
    await Future.wait([
      _load(showSpinner: showSpinner),
      _loadTrades(showSpinner: showSpinner),
    ]);
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) setState(() => _loading = true);
    try {
      final offers = await _service.fetchOffers();
      if (!mounted) return;
      setState(() {
        _offers = offers;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      debugPrint('My offers load failed: $e');
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your offers.';
        _loading = false;
      });
    }
  }

  Future<void> _loadTrades({bool showSpinner = true}) async {
    if (showSpinner) setState(() => _tradesLoading = true);
    try {
      final trades = await _tradeService.fetchMyTrades();
      if (!mounted) return;
      setState(() {
        _trades = trades;
        _tradesError = null;
        _tradesLoading = false;
      });
    } catch (e) {
      debugPrint('My trades load failed: $e');
      if (!mounted) return;
      setState(() {
        _tradesError = 'Could not load your trades.';
        _tradesLoading = false;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _openDetails(OfferSummary offer) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OfferDetailsScreen(offer: offer, service: _service),
      ),
    );
    // Accepting an offer creates a trade, so refresh both lists.
    if (changed == true) _refreshAll(showSpinner: false);
  }

  Future<void> _closeOffer(OfferSummary offer) async {
    if (_busyId != null) return;
    setState(() => _busyId = offer.id);
    final done = await closeOfferWithConfirm(context, offer, _service);
    if (!mounted) return;
    setState(() => _busyId = null);
    if (done) _refreshAll(showSpinner: false);
  }

  /// Opens the trade screen (trade code and verification).
  /// Refreshes on return, because verifying can complete a trade.
  Future<void> _openTrade(TradeSummary trade) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TradeScreen(tradeId: trade.id)),
    );
    if (!mounted) return;
    _refreshAll(showSpinner: false);
  }

  void _openHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HistoryScreen()),
    );
  }

  void _onTab(OmniTab tab) {
    switch (tab) {
      case OmniTab.home:
        Navigator.popUntil(context, (route) => route.isFirst);
        break;
      case OmniTab.browse:
        Navigator.pushReplacementNamed(context, '/browse');
        break;
      case OmniTab.inventory:
        Navigator.pushReplacementNamed(context, '/inventory');
        break;
      case OmniTab.trades:
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    final received = _received;
    final accepted = _accepted;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: kOmniBg,
        appBar: AppBar(
          backgroundColor: kOmniSurface,
          elevation: 0,
          automaticallyImplyLeading: false,
          title: const Text(
            'My Offers',
            style: TextStyle(fontWeight: FontWeight.w800, color: kOmniInk),
          ),
          actions: [
            IconButton(
              tooltip: 'History',
              icon: const Icon(Icons.history_rounded, color: kOmniInk),
              onPressed: _openHistory,
            ),
          ],
          bottom: TabBar(
            labelColor: kOmniInk,
            unselectedLabelColor: kOmniMuted,
            indicatorColor: kOmniBlue,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700),
            tabs: [
              Tab(text: 'Sent (${sent.length})'),
              Tab(text: 'Received (${received.length})'),
              Tab(text: 'Accepted (${accepted.length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _OfferList(
              offers: sent,
              emptyText: 'No pending offers you have sent.\n'
                  'Past offers are in History.',
              busyId: _busyId,
              loading: _loading && _offers.isEmpty,
              error: _offers.isEmpty ? _error : null,
              onRefresh: () => _refreshAll(showSpinner: false),
              onView: _openDetails,
              onClose: _closeOffer,
            ),
            _OfferList(
              offers: received,
              emptyText: 'No offers waiting for your answer.\n'
                  'Past offers are in History.',
              busyId: _busyId,
              loading: _loading && _offers.isEmpty,
              error: _offers.isEmpty ? _error : null,
              onRefresh: () => _refreshAll(showSpinner: false),
              onView: _openDetails,
              onClose: _closeOffer,
            ),
            _TradeList(
              trades: accepted,
              loading: _tradesLoading && _trades.isEmpty,
              error: _trades.isEmpty ? _tradesError : null,
              onRefresh: () => _refreshAll(showSpinner: false),
              onOpen: _openTrade,
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: kOmniYellow,
          elevation: 2,
          onPressed: () => Navigator.pushNamed(context, '/add-item'),
          child: const Icon(Icons.add, color: kOmniInk, size: 30),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        bottomNavigationBar: OmniBottomBar(
          selected: OmniTab.trades,
          onSelect: _onTab,
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Shared states
// -----------------------------------------------------------------------------

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.text, required this.onRetry});

  final String text;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: const TextStyle(color: kOmniMuted)),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Offer lists (Sent and Received)
// -----------------------------------------------------------------------------

class _OfferList extends StatelessWidget {
  const _OfferList({
    required this.offers,
    required this.emptyText,
    required this.busyId,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onView,
    required this.onClose,
  });

  final List<OfferSummary> offers;
  final String emptyText;
  final String? busyId;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;
  final ValueChanged<OfferSummary> onView;
  final ValueChanged<OfferSummary> onClose;

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) return _ErrorView(text: error!, onRetry: onRefresh);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        itemCount: offers.isEmpty ? 1 : offers.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          if (offers.isEmpty) {
            return EmptyState(icon: Icons.inbox_outlined, text: emptyText);
          }
          final offer = offers[i];
          return _OfferCard(
            offer: offer,
            busy: busyId == offer.id,
            onView: () => onView(offer),
            onClose: () => onClose(offer),
          );
        },
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.offer,
    required this.busy,
    required this.onView,
    required this.onClose,
  });

  final OfferSummary offer;
  final bool busy;
  final VoidCallback onView;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kOmniSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kOmniBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  offer.isSent
                      ? 'To: ${offer.otherName}'
                      : 'From: ${offer.otherName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: kOmniInk,
                  ),
                ),
              ),
              OfferStatusBadge(offer.status),
            ],
          ),
          const SizedBox(height: 12),
          _ThumbRow(offer: offer),
          const SizedBox(height: 10),
          Text(
            offer.summaryLine,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: kOmniMuted,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: onView,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kOmniYellow,
                    foregroundColor: kOmniInk,
                    elevation: 0,
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'View Offer',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              if (offer.isPending) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : onClose,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kOmniInk,
                      side: const BorderSide(color: kOmniBorder),
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: busy
                        ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : Text(
                      offer.isSent ? 'Cancel Offer' : 'Decline',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Small tiles: offered items, an arrow, then the items in the post.
class _ThumbRow extends StatelessWidget {
  const _ThumbRow({required this.offer});

  final OfferSummary offer;

  static const double _size = 60;

  Widget _tile(OfferEntry entry) => Container(
    width: _size,
    height: _size,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: const Color(0xFFDDEAF8),
      borderRadius: BorderRadius.circular(10),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ItemPhoto(url: entry.url, iconSize: 20),
    ),
  );

  @override
  Widget build(BuildContext context) {
    const plus = Padding(
      padding: EdgeInsets.symmetric(horizontal: 6),
      child: Text('+', style: TextStyle(color: kOmniMuted)),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < offer.offered.length; i++) ...[
            if (i > 0) plus,
            _tile(offer.offered[i]),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Icon(Icons.arrow_forward, size: 18, color: kOmniBlue),
          ),
          if (offer.postItems.isEmpty)
            const Text(
              'Post unavailable',
              style: TextStyle(color: kOmniMuted, fontSize: 12),
            )
          else
            for (var i = 0; i < offer.postItems.length; i++) ...[
              if (i > 0) plus,
              _tile(offer.postItems[i]),
            ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Accepted (trades in progress)
// -----------------------------------------------------------------------------

class _TradeList extends StatelessWidget {
  const _TradeList({
    required this.trades,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onOpen,
  });

  final List<TradeSummary> trades;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;
  final ValueChanged<TradeSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) return _ErrorView(text: error!, onRetry: onRefresh);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        children: trades.isEmpty
            ? [
          const EmptyState(
            icon: Icons.swap_horiz_rounded,
            text: 'No trades in progress.\n'
                'Accepted offers appear here until both sides verify.',
          ),
        ]
            : [
          const _TradeHint(),
          const SizedBox(height: 12),
          for (final trade in trades) ...[
            _TradeCard(trade: trade, onOpen: () => onOpen(trade)),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

/// One line at the top of the Accepted tab explaining what to do.
class _TradeHint extends StatelessWidget {
  const _TradeHint();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kOmniSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kOmniBorder),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: kOmniMuted),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Meet, check the items, then verify with the trade code. '
                  'Finished trades are in History.',
              style: TextStyle(color: kOmniMuted, fontSize: 12, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _TradeCard extends StatelessWidget {
  const _TradeCard({required this.trade, required this.onOpen});

  final TradeSummary trade;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final deadline = trade.deadlineLabel;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kOmniSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kOmniBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'With ${trade.counterpartName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: kOmniInk,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Trade #${trade.shortId} · ${trade.dateLine}',
                      style: const TextStyle(color: kOmniMuted, fontSize: 12),
                    ),
                    if (deadline != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        deadline,
                        style: const TextStyle(
                          color: kOmniInk,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TradeStatusBadge(status: trade.status),
            ],
          ),
          const SizedBox(height: 14),
          _TradeLane(label: 'You give', items: trade.giving),
          const SizedBox(height: 10),
          _TradeLane(label: 'You get', items: trade.receiving),
          const SizedBox(height: 14),
          _StatusNote(trade: trade),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: onOpen,
              icon: Icon(
                trade.iVerified
                    ? Icons.open_in_new_rounded
                    : Icons.qr_code_scanner_rounded,
                size: 18,
              ),
              label: Text(
                trade.iVerified ? 'Open trade' : 'Meet and verify',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: kOmniYellow,
                foregroundColor: kOmniInk,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One side of the trade: a caption with item titles, then the photos.
class _TradeLane extends StatelessWidget {
  const _TradeLane({required this.label, required this.items});

  final String label;
  final List<TradeEntry> items;

  @override
  Widget build(BuildContext context) {
    final titles = items.isEmpty
        ? 'Nothing'
        : items.map((e) => e.title).join(' + ');

    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: const TextStyle(
                  fontSize: 10,
                  letterSpacing: 0.6,
                  fontWeight: FontWeight.w700,
                  color: kOmniMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                titles,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: kOmniInk,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SizedBox(
            height: 56,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) => SizedBox(
                width: 56,
                height: 56,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: ItemPhoto(url: items[i].url, iconSize: 20),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Tells the user what to do next in an open trade.
class _StatusNote extends StatelessWidget {
  const _StatusNote({required this.trade});

  final TradeSummary trade;

  @override
  Widget build(BuildContext context) {
    final name = trade.counterpartName;
    final verified = trade.iVerified;

    final icon = verified
        ? Icons.hourglass_bottom_rounded
        : Icons.qr_code_2_rounded;
    final text = verified
        ? 'You verified your items. Waiting for $name to verify theirs.'
        : "Meet up, check the items, then enter $name's trade code.";

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: kOmniBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: kOmniBlue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                height: 1.35,
                color: kOmniInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}