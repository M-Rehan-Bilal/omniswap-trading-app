import 'package:flutter/material.dart';

import '../models/offer_details.dart';
import '../models/offer_summary.dart';
import '../models/post_details.dart';
import '../services/app_events.dart';
import '../services/offer_details_service.dart';
import '../services/offer_service.dart' show OfferException;
import '../services/offers_service.dart';
import '../services/trade_action_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/offer_detail_sections.dart';
import 'offer_item_detail_screen.dart';
import 'trade_screen.dart';
import 'dart:async';

import '../services/offers_store.dart';

/// What happened when a decline or cancel was attempted.
enum OfferCloseOutcome {
  /// The user backed out of the dialog. Nothing changed.
  dismissed,

  /// The offer was cancelled or declined.
  changed,

  /// The server refused, because the offer had already changed, or the
  /// request failed. The lists behind must reload to show the current state.
  failed,
}

/// Asks for confirmation, then cancels (my offer) or declines (an offer made
/// to me). Every outcome except [OfferCloseOutcome.dismissed] is announced
/// through AppEvents, so every list that shows offers reloads.
Future<OfferCloseOutcome> closeOfferWithConfirm(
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
  if (!confirmed || !context.mounted) return OfferCloseOutcome.dismissed;

  try {
    if (cancelling) {
      await service.cancelOffer(offer.id);
    } else {
      await service.declineOffer(offer.id);
    }
    AppEvents.instance.markChanged();
    if (context.mounted) {
      showAppMessage(
        context,
        cancelling ? 'Offer cancelled' : 'Offer declined',
      );
    }
    return OfferCloseOutcome.changed;
  } on OfferException catch (e) {
    // The server refused. The list is out of date, so it must reload.
    AppEvents.instance.markChanged();
    if (context.mounted) {
      showAppMessage(context, e.message, kind: AppMessageKind.error);
    }
    return OfferCloseOutcome.failed;
  } catch (_) {
    AppEvents.instance.markChanged();
    if (context.mounted) {
      showAppMessage(
        context,
        'Something went wrong. Please try again.',
        kind: AppMessageKind.error,
      );
    }
    return OfferCloseOutcome.failed;
  }
}

/// One offer in full, for both sides.
///
/// Sent: you see the post you asked for (full item details, owner contact).
/// Received: you see the items they offer (full details, their contact) and
/// your post. Pending offers can be accepted or declined here, unless their
/// items are in a trade.
///
/// Pops with true if the offer changed, or if the server refused the action
/// because it had already changed, so the list behind reloads.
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

  /// Cancel or decline. Any outcome except "dismissed" leaves this screen, so
  /// the list behind reloads and drops an offer that is no longer pending.
  Future<void> _closeOffer() async {
    if (_busy) return;
    setState(() => _busy = true);
    final outcome =
    await closeOfferWithConfirm(context, widget.offer, _service);
    if (!mounted) return;

    if (outcome == OfferCloseOutcome.dismissed) {
      setState(() => _busy = false);
      return;
    }
    Navigator.pop(context, true);
  }

  /// Creates the trade, then opens it. When the trade screen closes, this
  /// screen closes too, so the list behind reloads.
  ///
  /// If the server refuses (the offer was cancelled or withdrawn, or its items
  /// were traded while this screen was open), the reason is shown. The offer
  /// is removed from the shared list at once, and this screen closes.
  Future<void> _accept() async {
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

    final offerId = widget.offer.id;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final tradeId = await _trades.acceptOffer(offerId);
      OffersStore.instance.forget(offerId);
      AppEvents.instance.markChanged();
      await navigator.push(
        MaterialPageRoute(builder: (_) => TradeScreen(tradeId: tradeId)),
      );
      navigator.pop(true);
    } on TradeActionException catch (e) {
      // The offer changed while this screen was open. Drop it from the lists
      // at once, reload them, then tell the user why and close.
      OffersStore.instance.forget(offerId);
      unawaited(OffersStore.instance.refresh());
      AppEvents.instance.markChanged();
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      navigator.pop(true);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not accept this offer. Please try again.')),
      );
      unawaited(OffersStore.instance.refresh());
      if (mounted) setState(() => _busy = false);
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
              topEmptyText: 'No items recorded for this side.',
              bottomHeading: offer.isSent ? 'You get' : 'You give',
              bottomIcon: offer.isSent
                  ? Icons.south_west_rounded
                  : Icons.north_east_rounded,
              bottomItems: _lane(
                detailed: postDetailed,
                summary: offer.postItems,
                subtitle: offer.isSent ? "From $name's post" : 'From your post',
              ),
              bottomEmptyText: 'No items recorded for this side.',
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