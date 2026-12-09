import 'package:flutter/material.dart';

import '../models/offer_summary.dart';
import '../models/trade_summary.dart';
import '../services/offers_service.dart';
import '../services/trade_list_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/omni_bottom_bar.dart';
import 'history_screen.dart';
import 'offer_details_screen.dart';
import 'trade_screen.dart';
import '../services/profile_service.dart';
import '../widgets/notifications/notification_bell.dart';

/// The Trades tab. It shows only current items: pending offers I sent,
/// pending offers made to me, and trades still open. That includes direct
/// trades, cycles still waiting for acceptance, and cycles in progress.
/// Closed items live in the History screen.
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

  final ProfileService _profileService = ProfileService();
  String? _avatarUrl;
  String _displayName = '';

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? OffersService();
    _tradeService = widget.tradeService ?? TradeListService();
    _refreshAll();
    _loadProfile();
  }

  // Current items only. Closed ones are in History.
  List<OfferSummary> get _sent =>
      [for (final o in _offers) if (o.isSent && o.isPending) o];

  List<OfferSummary> get _received =>
      [for (final o in _offers) if (!o.isSent && o.isPending) o];

  List<TradeSummary> get _openTrades =>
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

  /// Loads the name and photo for the app bar. A failure keeps the default avatar.
  Future<void> _loadProfile() async {
    try {
      final profile = await _profileService.fetchMyProfile();
      if (!mounted) return;
      setState(() {
        _avatarUrl = profile.avatarUrl;
        _displayName = profile.displayName;
      });
    } catch (_) {
      // Keep the default avatar.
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

  /// Opens the trade screen: trade code and verification for a pending
  /// trade, or accept / decline for a cycle proposal.
  /// Refreshes on return, because accepting or verifying can change a trade.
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
    final trades = _openTrades;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: OmniAppBar(
          brand: true,
          automaticallyImplyLeading: false,
          actions: [
            IconButton(
              tooltip: 'History',
              icon: const Icon(Icons.history_rounded),
              onPressed: _openHistory,
            ),
            const NotificationBell(),
            const ThemeToggleButton(),
            ProfileButton(
              name: _displayName,
              url: _avatarUrl,
              onTap: () => Navigator.pushNamed(context, '/profile')
                  .then((_) => _loadProfile()),
            ),
          ],
          bottom: TabBar(
            labelPadding:
            const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            tabs: [
              _CountTab(label: 'Sent', count: sent.length),
              _CountTab(label: 'Received', count: received.length),
              _CountTab(label: 'Trades', count: trades.length),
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
              trades: trades,
              loading: _tradesLoading && _trades.isEmpty,
              error: _trades.isEmpty ? _tradesError : null,
              onRefresh: () => _refreshAll(showSpinner: false),
              onOpen: _openTrade,
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => Navigator.pushNamed(context, '/add-item'),
          child: const Icon(Icons.add, size: 30),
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
    final message = error;
    if (message != null) {
      return ErrorState(message: message, onRetry: onRefresh);
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          110,
        ),
        itemCount: offers.isEmpty ? 1 : offers.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (_, i) {
          if (offers.isEmpty) {
            return EmptyState(icon: Icons.inbox_outlined, message: emptyText);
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
    final texts = context.texts;

    return AppCard(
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
                  style: texts.titleSmall,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              OfferStatusChip(offer.status, blocked: offer.isBlocked),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _ThumbRow(offer: offer),
          const SizedBox(height: AppSpacing.md),
          Text(
            offer.summaryLine,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: texts.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: onView,
                  child: const Text('View offer'),
                ),
              ),
              if (offer.isPending) ...[
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : onClose,
                    child: busy
                        ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : Text(offer.isSent ? 'Cancel offer' : 'Decline'),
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

  Widget _tile(BuildContext context, OfferEntry entry) => Container(
    width: _size,
    height: _size,
    padding: const EdgeInsets.all(AppSpacing.xs),
    decoration: BoxDecoration(
      color: context.colors.primaryContainer,
      borderRadius: BorderRadius.circular(AppRadius.md),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: ItemPhoto(url: entry.url, iconSize: 20),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final plus = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Text(
        '+',
        style: context.texts.titleMedium
            ?.copyWith(color: colors.onSurfaceVariant),
      ),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < offer.offered.length; i++) ...[
            if (i > 0) plus,
            _tile(context, offer.offered[i]),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Icon(Icons.arrow_forward_rounded,
                size: 18, color: colors.primary),
          ),
          if (offer.postItems.isEmpty)
            Text('Post unavailable', style: context.texts.bodySmall)
          else
            for (var i = 0; i < offer.postItems.length; i++) ...[
              if (i > 0) plus,
              _tile(context, offer.postItems[i]),
            ],
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Trades (direct trades and cycles that are still open)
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
    final message = error;
    if (message != null) {
      return ErrorState(message: message, onRetry: onRefresh);
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          110,
        ),
        children: trades.isEmpty
            ? [
          const EmptyState(
            icon: Icons.swap_horiz_rounded,
            message: 'No open trades.\n'
                'Accepted trades and cycle proposals appear here.',
          ),
        ]
            : [
          const InfoBanner(
            icon: Icons.info_outline_rounded,
            message: 'Meet, check the items, then verify with the trade '
                'code. Finished trades are in History.',
          ),
          const SizedBox(height: AppSpacing.md),
          for (final trade in trades) ...[
            _TradeCard(trade: trade, onOpen: () => onOpen(trade)),
            const SizedBox(height: AppSpacing.md),
          ],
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
    final texts = context.texts;
    final deadline = trade.deadlineLabel;

    final String buttonLabel;
    final IconData buttonIcon;
    if (trade.isProposed) {
      buttonLabel = 'Review trade';
      buttonIcon = Icons.rule_rounded;
    } else if (trade.iVerified) {
      buttonLabel = 'Open trade';
      buttonIcon = Icons.open_in_new_rounded;
    } else {
      buttonLabel = 'Meet and verify';
      buttonIcon = Icons.qr_code_scanner_rounded;
    }

    return AppCard(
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
                      trade.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: texts.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Trade #${trade.shortId} · ${trade.dateLine}',
                      style: texts.bodySmall,
                    ),
                    if (deadline != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        deadline,
                        style: texts.labelMedium
                            ?.copyWith(color: context.colors.onSurface),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  TradeStatusChip(trade.status),
                  if (trade.isCycle) ...[
                    const SizedBox(height: AppSpacing.xs),
                    StatusChip(
                      label: '${trade.participantCount}-way',
                      tone: ChipTone.primary,
                      icon: Icons.sync_alt_rounded,
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _TradeLane(label: 'You give', items: trade.giving),
          const SizedBox(height: AppSpacing.md),
          _TradeLane(label: 'You get', items: trade.receiving),
          const SizedBox(height: AppSpacing.lg),
          _StatusNote(trade: trade),
          const SizedBox(height: AppSpacing.md),
          ElevatedButton.icon(
            onPressed: onOpen,
            icon: Icon(buttonIcon, size: 18),
            label: Text(buttonLabel),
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
    final texts = context.texts;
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
              SectionLabel(label),
              const SizedBox(height: 2),
              Text(
                titles,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: texts.labelMedium,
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
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.xs),
              itemBuilder: (_, i) => SizedBox(
                width: 56,
                height: 56,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.md),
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
    final colors = context.colors;

    final IconData icon;
    final String text;
    if (trade.isProposed) {
      icon = trade.iAccepted
          ? Icons.hourglass_bottom_rounded
          : Icons.rule_rounded;
      text = trade.iAccepted
          ? 'You accepted. Waiting for the others to accept.'
          : 'Review the trade, then accept it or decline.';
    } else if (trade.iVerified) {
      icon = Icons.hourglass_bottom_rounded;
      text = 'You verified your items. Waiting for the others to verify.';
    } else {
      icon = Icons.qr_code_2_rounded;
      text = 'Meet up, check the items, then enter the trade code of the '
          'person giving you items.';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: colors.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: context.texts.bodySmall),
          ),
        ],
      ),
    );
  }
}

/// A tab that shows "Label (count)" on one line. If the text is wider than
/// the tab, it shrinks slightly instead of being cut off.
class _CountTab extends StatelessWidget {
  const _CountTab({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Tab(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('$label ($count)', maxLines: 1),
      ),
    );
  }
}