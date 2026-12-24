import 'package:flutter/material.dart';

import '../models/offer_details.dart';
import '../models/offer_summary.dart';
import '../models/post_details.dart';
import '../services/offer_details_service.dart';
import '../services/offer_service.dart' show OfferException;
import '../services/offers_service.dart';
import '../services/trade_action_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/offer_detail_sections.dart';
import 'offer_item_detail_screen.dart';
import 'trade_screen.dart';

/// Asks for confirmation, then cancels (my offer) or declines (an offer made
/// to me). Returns true if the offer was changed.
/// Used by the My Offers list and by this screen.
Future<bool> closeOfferWithConfirm(
    BuildContext context,
    OfferSummary offer,
    OffersService service,
    ) async {
  final cancelling = offer.isSent;

  final confirmed = await showConfirmDialog(
    context,
    title: cancelling ? 'Cancel this offer?' : 'Decline this offer?',
    message: cancelling
        ? 'Your offer to ${offer.otherName} will be withdrawn.'
        : '${offer.otherName} will see that you declined.',
    confirmLabel: cancelling ? 'Cancel offer' : 'Decline',
    cancelLabel: cancelling ? 'Keep offer' : 'Back',
    destructive: true,
  );
  if (!confirmed || !context.mounted) return false;

  try {
    if (cancelling) {
      await service.cancelOffer(offer.id);
    } else {
      await service.declineOffer(offer.id);
    }
    if (context.mounted) {
      showAppMessage(
        context,
        cancelling ? 'Offer cancelled' : 'Offer declined',
      );
    }
    return true;
  } on OfferException catch (e) {
    if (context.mounted) showAppMessage(context, e.message);
    return false;
  } catch (_) {
    if (context.mounted) {
      showAppMessage(context, 'Something went wrong. Please try again.');
    }
    return false;
  }
}

/// One offer in full, for both sides.
///
/// Sent: you see the post you asked for (full item details, owner contact).
/// Received: you see the items they offer (full details, their contact) and
/// your post. Pending offers can be accepted or declined here, unless their
/// items are in a trade. Then Accept stays off until that trade ends.
///
/// Pops with true if the offer changed, so My Offers reloads.
class OfferDetailsScreen extends StatefulWidget {
  const OfferDetailsScreen({
    super.key,
    required this.offer,
    this.service,
    this.detailsService,
  });

  final OfferSummary offer;

  /// Optional, so tests can inject a fake service.
  final OffersService? service;

  /// Optional, so tests can inject a fake service.
  final OfferDetailsService? detailsService;

  @override
  State<OfferDetailsScreen> createState() => _OfferDetailsScreenState();
}

class _OfferDetailsScreenState extends State<OfferDetailsScreen> {
  late final OffersService _service;
  late final OfferDetailsService _detailsService;
  final TradeActionService _trades = TradeActionService();

  OfferDetails? _details;
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? OffersService();
    _detailsService = widget.detailsService ?? OfferDetailsService();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    try {
      final details = await _detailsService.fetchOffer(widget.offer.id);
      if (!mounted) return;
      setState(() {
        _details = details;
        _failed = false;
      });
    } catch (e) {
      debugPrint('Offer details load failed: $e');
      if (!mounted) return;
      setState(() {
        _details = null;
        _failed = true;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _retry() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    await _loadDetails();
  }

  Future<void> _closeOffer() async {
    if (_busy) return;
    setState(() => _busy = true);
    final done = await closeOfferWithConfirm(context, widget.offer, _service);
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) Navigator.pop(context, true);
  }

  /// Creates the trade, then opens it. When the trade screen closes, this
  /// screen closes too, so My Offers reloads.
  Future<void> _accept() async {
    // The button is off while the items are in a trade. This check stops a
    // tap that arrives before the screen has rebuilt.
    if (_busy || !widget.offer.canAccept) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Accept this offer?',
      message: 'A trade with ${widget.offer.otherName} will start. '
          'You will meet to check the items and verify with the trade code.',
      confirmLabel: 'Accept',
      cancelLabel: 'Not yet',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final tradeId = await _trades.acceptOffer(widget.offer.id);
      if (!mounted) return;
      await navigator.push(
        MaterialPageRoute(builder: (_) => TradeScreen(tradeId: tradeId)),
      );
      navigator.pop(true);
    } on TradeActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Opens one item's full page. Previous and Next move through [items].
  void _openItem(List<PostDetailItem> items, int index, String subtitle) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OfferItemDetailScreen(
          items: items,
          initialIndex: index,
          subtitle: subtitle,
        ),
      ),
    );
  }

  /// Full details once loaded. Until then, the summary from the offer list
  /// is shown, without tap-to-open, so the screen is useful straight away.
  List<ExchangeItem> _lane({
    required List<PostDetailItem> detailed,
    required List<OfferEntry> summary,
    required String subtitle,
  }) {
    if (detailed.isNotEmpty) {
      return [
        for (var i = 0; i < detailed.length; i++)
          _exchangeItemFrom(detailed, i, subtitle),
      ];
    }
    return [
      for (final entry in summary)
        ExchangeItem(
          title: entry.title,
          url: entry.url,
          condition: entry.conditionLabel,
        ),
    ];
  }

  ExchangeItem _exchangeItemFrom(
      List<PostDetailItem> items,
      int index,
      String subtitle,
      ) {
    final item = items[index];
    final facts = [
      if (item.manufactureYear != null) 'Made ${item.manufactureYear}',
      if (item.photoCount > 0)
        '${item.photoCount} ${item.photoCount == 1 ? 'photo' : 'photos'}',
    ];

    return ExchangeItem(
      title: item.title,
      url: item.coverUrl,
      condition: item.condition.label,
      detail: facts.isEmpty ? null : facts.join(' · '),
      onTap: () => _openItem(items, index, subtitle),
    );
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final details = _details;
    final name = offer.otherName;

    final offeredDetailed = details?.offeredItems ?? const <PostDetailItem>[];
    final postDetailed = details?.postItems ?? const <PostDetailItem>[];

    return OmniScaffold(
      appBar: const OmniAppBar(title: Text('Offer')),
      body: RefreshIndicator(
        onRefresh: _retry,
        edgeOffset: kHeaderCurveDepth + AppSpacing.sm,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            _buildHeader(),
            if (offer.isPending && offer.isBlocked) ...[
              const SizedBox(height: AppSpacing.md),
              InfoBanner(
                icon: Icons.lock_outline_rounded,
                message: offer.isSent
                    ? 'Items in a trade. The owner can accept this offer once '
                    'that trade ends.'
                    : 'Items in a trade. You can accept this offer once that '
                    'trade ends.',
                highlighted: true,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            OfferPersonCard(
              roleLabel: offer.isSent ? 'POST OWNER' : 'OFFERED BY',
              name: name,
              person: details?.counterparty,
              whatsappNumber: details?.whatsappNumber,
              detailsLoading: _loading,
              detailsFailed: _failed,
              onRetry: _retry,
            ),
            const SizedBox(height: AppSpacing.lg),
            OfferExchangeCard(
              topHeading: offer.isSent ? 'You give' : '$name gives',
              topIcon: offer.isSent
                  ? Icons.north_east_rounded
                  : Icons.south_west_rounded,
              topItems: _lane(
                detailed: offeredDetailed,
                summary: offer.offered,
                subtitle: offer.isSent ? 'Your offer' : 'Offered by $name',
              ),
              topEmptyText: 'These items are no longer available.',
              bottomHeading: offer.isSent ? 'You get' : 'You give',
              bottomIcon: offer.isSent
                  ? Icons.south_west_rounded
                  : Icons.north_east_rounded,
              bottomItems: _lane(
                detailed: postDetailed,
                summary: offer.postItems,
                subtitle: offer.isSent ? "From $name's post" : 'From your post',
              ),
              bottomEmptyText: 'This post is no longer available.',
              loading: _loading,
              failed: _failed,
              onRetry: _retry,
            ),
          ],
        ),
      ),
      bottomNavigationBar: offer.isPending ? _buildActions() : null,
    );
  }

  Widget _buildHeader() {
    final offer = widget.offer;
    final texts = context.texts;
    final giving = offer.offered.length;
    final getting = offer.postItems.length;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                offer.isSent ? 'Your offer' : 'Offer received',
                style: texts.titleLarge,
              ),
              const SizedBox(height: 2),
              Text(
                'Sent ${offer.createdLabel} · ${_count(giving)} for '
                    '${_count(getting)}',
                style: texts.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        OfferStatusChip(offer.status, blocked: offer.isBlocked),
      ],
    );
  }

  static String _count(int n) => '$n ${n == 1 ? 'item' : 'items'}';

  Widget _buildActions() {
    final colors = context.colors;
    final offer = widget.offer;

    final closeButton = OutlinedButton(
      onPressed: _busy ? null : _closeOffer,
      child: Text(offer.isSent ? 'Cancel offer' : 'Decline'),
    );

    // The owner's Accept is off while the offer is blocked.
    final acceptEnabled = !_busy && offer.canAccept;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        boxShadow: AppShadows.bar,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: offer.isSent
              ? closeButton
              : Row(
            children: [
              Expanded(child: closeButton),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ElevatedButton(
                  onPressed: acceptEnabled ? _accept : null,
                  child: _busy
                      ? SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: colors.onSecondary,
                    ),
                  )
                      : const Text('Accept offer'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}