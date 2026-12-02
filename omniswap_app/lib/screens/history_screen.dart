import 'package:flutter/material.dart';

import '../models/offer_summary.dart';
import '../models/trade_summary.dart';
import '../services/offers_service.dart';
import '../services/trade_list_service.dart';
import '../theme/omni_colors.dart';
import '../widgets/empty_state.dart';
import '../widgets/item_photo.dart';
import '../widgets/offer_bundle_card.dart' show OfferStatusBadge;
import '../widgets/trade_status_badge.dart';
import 'offer_details_screen.dart';
import 'trade_screen.dart';

enum _HistoryKind { offers, trades }

/// Everything that has closed: declined and cancelled offers, and trades
/// that were completed, cancelled or expired. Read-only. Tapping a row opens
/// the existing offer or trade screen.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.service, this.tradeService});

  /// Optional, so tests can inject fake services.
  final OffersService? service;
  final TradeListService? tradeService;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late final OffersService _service;
  late final TradeListService _tradeService;

  _HistoryKind _kind = _HistoryKind.offers;

  List<OfferSummary> _offers = [];
  List<TradeSummary> _trades = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? OffersService();
    _tradeService = widget.tradeService ?? TradeListService();
    _load();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) setState(() => _loading = true);
    try {
      final offers = await _service.fetchOffers();
      final trades = await _tradeService.fetchMyTrades();
      if (!mounted) return;
      setState(() {
        _offers = offers;
        _trades = trades;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      debugPrint('History load failed: $e');
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your history.';
        _loading = false;
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Closed items, newest first
  // ---------------------------------------------------------------------------

  static bool _isClosedOffer(OfferSummary offer) =>
      offer.status == OfferStatus.declined ||
          offer.status == OfferStatus.cancelled;

  List<OfferSummary> get _closedOffers {
    final closed = [for (final o in _offers) if (_isClosedOffer(o)) o]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return closed;
  }

  List<TradeSummary> get _closedTrades {
    final closed = [for (final t in _trades) if (!t.isActive) t]
      ..sort((a, b) => (b.endedAt ?? b.createdAt)
          .compareTo(a.endedAt ?? a.createdAt));
    return closed;
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  void _openOffer(OfferSummary offer) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OfferDetailsScreen(offer: offer, service: _service),
      ),
    );
  }

  void _openTrade(TradeSummary trade) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TradeScreen(tradeId: trade.id)),
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final offerCount = _closedOffers.length;
    final tradeCount = _closedTrades.length;

    return Scaffold(
      backgroundColor: kOmniBg,
      appBar: AppBar(
        backgroundColor: kOmniSurface,
        elevation: 0,
        iconTheme: const IconThemeData(color: kOmniInk),
        title: const Text(
          'History',
          style: TextStyle(fontWeight: FontWeight.w800, color: kOmniInk),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_HistoryKind>(
                segments: [
                  ButtonSegment(
                    value: _HistoryKind.offers,
                    label: Text('Offers ($offerCount)'),
                  ),
                  ButtonSegment(
                    value: _HistoryKind.trades,
                    label: Text('Trades ($tradeCount)'),
                  ),
                ],
                selected: {_kind},
                showSelectedIcon: false,
                onSelectionChanged: (selection) =>
                    setState(() => _kind = selection.first),
                style: SegmentedButton.styleFrom(
                  backgroundColor: kOmniSurface,
                  foregroundColor: kOmniMuted,
                  selectedBackgroundColor: kOmniSelectedBg,
                  selectedForegroundColor: kOmniBlue,
                  side: const BorderSide(color: kOmniBorder),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: kOmniMuted)),
            TextButton(onPressed: () => _load(), child: const Text('Retry')),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(showSpinner: false),
      child: _kind == _HistoryKind.offers ? _buildOffers() : _buildTrades(),
    );
  }

  Widget _buildOffers() {
    final offers = _closedOffers;

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: offers.isEmpty ? 1 : offers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        if (offers.isEmpty) {
          return const EmptyState(
            icon: Icons.history_rounded,
            text: 'No closed offers yet.\n'
                'Declined and cancelled offers appear here.',
          );
        }
        final offer = offers[i];
        return _ClosedOfferTile(
          offer: offer,
          onTap: () => _openOffer(offer),
        );
      },
    );
  }

  Widget _buildTrades() {
    final trades = _closedTrades;

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: trades.isEmpty ? 1 : trades.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        if (trades.isEmpty) {
          return const EmptyState(
            icon: Icons.receipt_long_outlined,
            text: 'No finished trades yet.\n'
                'Completed, cancelled and expired trades appear here.',
          );
        }
        final trade = trades[i];
        return _ClosedTradeTile(
          trade: trade,
          onTap: () => _openTrade(trade),
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Rows
// -----------------------------------------------------------------------------

class _ClosedOfferTile extends StatelessWidget {
  const _ClosedOfferTile({required this.offer, required this.onTap});

  final OfferSummary offer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cover = offer.offered.isEmpty ? null : offer.offered.first.url;

    return _HistoryCard(
      leading: ItemPhoto(url: cover, iconSize: 22),
      title: offer.isSent
          ? 'To: ${offer.otherName}'
          : 'From: ${offer.otherName}',
      badge: OfferStatusBadge(offer.status),
      details: [
        offer.summaryLine,
        'Sent ${offer.createdLabel}',
      ],
      onTap: onTap,
    );
  }
}

class _ClosedTradeTile extends StatelessWidget {
  const _ClosedTradeTile({required this.trade, required this.onTap});

  final TradeSummary trade;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cover = trade.receiving.isNotEmpty
        ? trade.receiving.first.url
        : (trade.giving.isNotEmpty ? trade.giving.first.url : null);
    final reason = trade.cancelReasonLabel;

    return _HistoryCard(
      leading: ItemPhoto(url: cover, iconSize: 22),
      title: 'With ${trade.counterpartName}',
      badge: TradeStatusBadge(status: trade.status),
      details: [
        'Trade #${trade.shortId} · ${trade.dateLine}',
        '${_titles(trade.giving)} → ${_titles(trade.receiving)}',
        if (reason != null) 'Reason: $reason',
        if (trade.status == TradeStatus.expired)
          'The deadline passed before both sides verified.',
      ],
      onTap: onTap,
    );
  }
}

String _titles(List<TradeEntry> items) =>
    items.isEmpty ? 'Nothing' : items.map((e) => e.title).join(' + ');

/// One closed item: photo, title, status, and a few muted detail lines.
class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.leading,
    required this.title,
    required this.badge,
    required this.details,
    required this.onTap,
  });

  final Widget leading;
  final String title;
  final Widget badge;
  final List<String> details;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: kOmniSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: kOmniBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: leading,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: kOmniInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        badge,
                      ],
                    ),
                    for (final line in details) ...[
                      const SizedBox(height: 4),
                      Text(
                        line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: kOmniMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const SizedBox(
                height: 56,
                child: Center(
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: kOmniMuted,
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