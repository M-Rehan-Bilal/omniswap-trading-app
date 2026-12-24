import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/offer_details.dart';
import '../models/trade_participant.dart';
import '../models/trade_rating.dart';
import '../models/trade_summary.dart';
import '../services/cycle_service.dart';
import '../services/rating_service.dart';
import '../services/trade_action_service.dart';
import '../services/trade_details_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/offer_detail_sections.dart';
import '../widgets/rating/rating_widgets.dart';
import 'offer_item_detail_screen.dart';
import 'rate_trade_screen.dart';
import 'verify_item_screen.dart';

/// The trade page for a direct trade or a cycle. It follows the stage:
///   proposed: check the items and people, then accept, decline or withdraw.
///   pending:  show my trade code, check and verify what I receive.
///   closed:   show the outcome. The rating prompt opens once, when the trade
///             ends and the user has not answered it yet. The saved rating
///             stays visible afterwards.
class TradeScreen extends StatefulWidget {
  const TradeScreen({super.key, required this.tradeId});

  final String tradeId;

  @override
  State<TradeScreen> createState() => _TradeScreenState();
}

class _TradeScreenState extends State<TradeScreen> {
  final SupabaseClient _client = Supabase.instance.client;
  final CycleService _cycles = CycleService();
  final TradeActionService _trades = TradeActionService();
  final TradeDetailsService _details = TradeDetailsService();
  final RatingService _ratings = RatingService();

  _TradeData? _data;
  bool _loading = true;
  String? _error;

  /// True while an accept, decline, withdraw or cancel is running.
  bool _busy = false;

  /// The status this screen last showed. Null until a load succeeds. The
  /// rating is offered only when a visit sees the trade end.
  TradeStatus? _statusThisVisit;

  /// The rating prompt opens at most once per visit.
  bool _ratingOffered = false;

  RealtimeChannel? _watch;
  Timer? _refreshDebounce;

  @override
  void initState() {
    super.initState();
    _load();
    _watch = _trades.watchTrade(widget.tradeId, _onRemoteChange);
  }

  @override
  void dispose() {
    _refreshDebounce?.cancel();
    final watch = _watch;
    if (watch != null) unawaited(_trades.stopWatching(watch));
    super.dispose();
  }

  /// Someone accepted, verified, or the trade ended. Bursts of changes are
  /// merged into one reload.
  void _onRemoteChange() {
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _load();
    });
  }

  // ---------------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------------

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    // True when this load saw the trade end after the screen had shown it as
    // open. Only then is the rating offered. Opening a finished trade from
    // History or the list never offers it.
    var endedDuringVisit = false;

    try {
      final me = _client.auth.currentUser?.id ?? '';

      // 1. The trade itself.
      final trade = await _client
          .from('trades')
          .select('status, trade_type, verify_by, cancel_reason')
          .eq('id', widget.tradeId)
          .single();

      // 2. My own row. RLS only lets me read my own code.
      final mine = await _client
          .from('trade_participants')
          .select('verification_code, accepted_at, received_verified_at')
          .eq('trade_id', widget.tradeId)
          .eq('user_id', me)
          .maybeSingle();

      // 3. Everyone in the trade, with progress.
      final people = await _cycles.fetchParticipants(widget.tradeId);

      // 4. Every item with full details and photos, and who gives it to whom.
      final exchanges = await _details.fetchExchanges(widget.tradeId);

      final status = TradeStatus.fromDb(trade['status'] as String);
      final others = [for (final p in people) if (p.userId != me) p.userId];

      // 5. Locations, and contact numbers while the trade is still open.
      final profiles = await _details.fetchProfiles(others);

      final contacts = <String, _Contact>{};
      if (status.isActive) {
        final loaded = await Future.wait<_Contact>([
          for (final id in others) _loadContact(id),
        ]);
        for (var i = 0; i < others.length; i++) {
          contacts[others[i]] = loaded[i];
        }
      }

      // 6. The rating state. Only once the trade has ended.
      final rating = status.isActive ? null : await _loadRating();

      if (!mounted) return;
      setState(() {
        endedDuringVisit =
            (_statusThisVisit?.isActive ?? false) && !status.isActive;
        _statusThisVisit = status;
        _data = _TradeData(
          status: status,
          isCycle: trade['trade_type'] == 'cycle',
          verifyBy: _parseOrNull(trade['verify_by']),
          cancelReason: trade['cancel_reason'] as String?,
          myId: me,
          code: (mine?['verification_code'] as String?) ?? '',
          iAccepted: mine?['accepted_at'] != null,
          iVerified: mine?['received_verified_at'] != null,
          people: people,
          exchanges: exchanges,
          profiles: profiles,
          contacts: contacts,
          rating: rating,
        );
      });
    } catch (e) {
      debugPrint('Trade load failed: $e');
      if (!mounted) return;
      setState(() => _error = 'Could not load this trade.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }

    if (endedDuringVisit) await _maybePromptRating();
  }

  /// One person's contact. A failure is kept per person, so the others still show.
  Future<_Contact> _loadContact(String userId) async {
    try {
      final number = await _cycles.fetchContact(
        tradeId: widget.tradeId,
        userId: userId,
      );
      return _Contact(number: number);
    } catch (e) {
      debugPrint('Trade contact failed: $e');
      return const _Contact(failed: true);
    }
  }

  /// The rating state. A failure hides the rating, but never the trade.
  Future<TradeRatingState?> _loadRating() async {
    try {
      return await _ratings.fetchState(widget.tradeId);
    } catch (e) {
      debugPrint('Trade rating load failed: $e');
      return null;
    }
  }

  /// Opens the rating prompt once, right after the trade ended while this
  /// screen was open. The user rates or skips it right there.
  Future<void> _maybePromptRating() async {
    if (_ratingOffered || !mounted) return;
    final rating = _data?.rating;
    if (rating == null || !rating.canRate) return;

    _ratingOffered = true;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RateTradeScreen(tradeId: widget.tradeId),
      ),
    );
    if (mounted) await _load();
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  /// Accepts the proposal. The trade starts once the last person accepts.
  Future<void> _accept() async {
    if (_busy) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Accept this trade?',
      message: 'The trade starts once everyone accepts. Then the posts close, '
          'and you meet to check and verify the items.',
      confirmLabel: 'Accept',
      cancelLabel: 'Not yet',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      final started = await _cycles.acceptCycle(widget.tradeId);
      if (!mounted) return;
      showAppMessage(
        context,
        started
            ? 'Everyone accepted. Meet up to verify the items.'
            : 'You accepted. Waiting for the others.',
      );
      await _load();
    } on CycleException catch (e) {
      if (mounted) showAppMessage(context, e.message);
    } catch (_) {
      if (mounted) {
        showAppMessage(context, 'Could not accept the trade. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Declines a proposal (before I accept) or withdraws (after I accepted).
  /// For a pending trade, the same call cancels it. If the cancel allows a
  /// rating, the prompt opens right after, through _load.
  Future<void> _cancel({required bool proposal}) async {
    if (_busy) return;

    final reason = await showCancelReasonDialog(
      context,
      title: proposal ? 'Decline this trade?' : 'Cancel this trade?',
    );
    if (reason == null || !mounted) return;

    setState(() => _busy = true);
    var done = false;
    try {
      await _trades.cancelTrade(tradeId: widget.tradeId, reason: reason);
      done = true;
      if (mounted) {
        showAppMessage(
          context,
          proposal ? 'Trade declined.' : 'Trade cancelled.',
        );
      }
    } on TradeActionException catch (e) {
      if (mounted) showAppMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }

    if (done) await _load();
  }

  /// Opens the verify screen for the items I receive. It shows my own code,
  /// and asks for the other person's. Reloads when it closes, which may open
  /// the rating prompt if this verification ended the trade.
  Future<void> _openVerify(_TradeData data) async {
    final incoming = data.incoming;
    if (incoming.isEmpty) return;

    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => VerifyItemScreen(
          tradeId: widget.tradeId,
          itemTitles: [for (final e in incoming) e.item.title],
          itemPhotoUrl: incoming.first.item.coverUrl,
          giverId: data.giverId ?? '',
          fromName: data.nameOf(data.giverId),
          myCode: data.code,
        ),
      ),
    );
    if (changed == true) await _load();
  }

  /// Opens one item's full page. Previous and Next move through the lane.
  void _openItems(List<TradeExchange> lane, int index, String subtitle) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OfferItemDetailScreen(
          items: [for (final e in lane) e.item],
          initialIndex: index,
          subtitle: subtitle,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final data = _data;

    return OmniScaffold(
      appBar: const OmniAppBar(title: Text('Trade')),
      body: _buildBody(data),
      bottomNavigationBar: data == null ? null : _buildBar(data),
    );
  }

  Widget _buildBody(_TradeData? data) {
    if (_loading && data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && data == null) {
      return ErrorState(message: _error!, onRetry: _load);
    }
    if (data == null) return const SizedBox.shrink();

    final rating = data.rating;

    return RefreshIndicator(
      onRefresh: _load,
      edgeOffset: kHeaderCurveDepth + AppSpacing.sm,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          _buildHeader(data),
          const SizedBox(height: AppSpacing.lg),
          _buildStateBanner(data),
          if (rating != null && rating.rated) ...[
            const SizedBox(height: AppSpacing.lg),
            SavedRatingCard(state: rating),
          ],
          if (data.showCode) ...[
            const SizedBox(height: AppSpacing.lg),
            _CodeCard(code: data.code),
          ],

          // Who I trade with comes first, so their contact is the first thing
          // to see.
          const SizedBox(height: AppSpacing.lg),
          for (final id in data.partnerIds) ...[
            _personCard(data, id, _partnerRole(data, id)),
            const SizedBox(height: AppSpacing.lg),
          ],

          // The exchange follows the people.
          _buildExchange(data),

          if (data.isCycle) ...[
            const SizedBox(height: AppSpacing.lg),
            _ChainCard(data: data),
          ],
          if (data.othersInChain.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            _OthersSection(
              title: 'Others in this chain (${data.othersInChain.length})',
              children: [
                for (final id in data.othersInChain)
                  _personCard(data, id, 'In this chain'),
              ],
            ),
          ],
          if (data.isPending) ...[
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: TextButton(
                onPressed: _busy ? null : () => _cancel(proposal: false),
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.error,
                ),
                child: const Text('Cancel trade'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The bottom action for the current stage. Null when there is nothing to do.
  Widget? _buildBar(_TradeData data) {
    final colors = context.colors;

    if (data.isProposed) {
      final secondary = OutlinedButton(
        onPressed: _busy ? null : () => _cancel(proposal: true),
        child: Text(data.iAccepted ? 'Withdraw' : 'Decline'),
      );

      if (data.iAccepted) return _BottomBar(child: secondary);

      return _BottomBar(
        child: Row(
          children: [
            Expanded(child: secondary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: ElevatedButton(
                onPressed: _busy ? null : _accept,
                child: _busy
                    ? _spinner(colors.onSecondary)
                    : const Text('Accept trade'),
              ),
            ),
          ],
        ),
      );
    }

    // Not verified yet: the action is to meet and verify.
    if (data.canVerify) {
      return _BottomBar(
        child: ElevatedButton(
          onPressed: _busy ? null : () => _openVerify(data),
          child: const Text('Meet and verify'),
        ),
      );
    }

    // I have verified. The button is replaced by a status panel.
    if (data.isPending && data.iVerified) {
      return _BottomBar(
        child: _VerifiedWaitingPanel(waitingFor: data.waitingNames),
      );
    }

    return null;
  }

  Widget _spinner(Color color) => SizedBox(
    height: 22,
    width: 22,
    child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
  );

  /// "Trade #3F2A", the cycle size, and the status chip.
  Widget _buildHeader(_TradeData data) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Trade #${widget.tradeId.substring(0, 4).toUpperCase()}',
            style: context.texts.headlineMedium,
          ),
        ),
        if (data.isCycle) ...[
          StatusChip(
            label: '${data.people.length}-way',
            tone: ChipTone.primary,
            icon: Icons.sync_alt_rounded,
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        TradeStatusChip(data.status),
      ],
    );
  }

  /// Tells me what this stage means and what to do next.
  Widget _buildStateBanner(_TradeData data) {
    final status = data.status;

    if (status == TradeStatus.completed) {
      return const InfoBanner(
        icon: Icons.check_circle_outline_rounded,
        message: 'Trade completed. The items are now in your inventory.',
      );
    }
    if (status == TradeStatus.cancelled) {
      final key = data.cancelReason;
      final reason = key == null ? '' : ' Reason: ${cancelReasonText(key)}.';
      return InfoBanner(
        icon: Icons.cancel_outlined,
        message: 'This trade was cancelled.$reason',
      );
    }
    if (status == TradeStatus.expired) {
      return const InfoBanner(
        icon: Icons.timer_off_outlined,
        message: 'The deadline passed before everyone verified. '
            'The items are back in inventory.',
      );
    }

    if (data.isProposed) {
      if (data.iAccepted) {
        final waiting = data.people.where((p) => !p.accepted).length;
        return InfoBanner(
          icon: Icons.hourglass_bottom_rounded,
          message: 'You accepted. Waiting for $waiting '
              '${waiting == 1 ? 'person' : 'people'} to accept.',
        );
      }
      return const InfoBanner(
        icon: Icons.rule_rounded,
        message: 'Check the items and contact the people below. The trade '
            'starts only after everyone accepts.',
        highlighted: true,
      );
    }

    // Pending.
    final due = data.verifyBy;

    if (data.iVerified) {
      return InfoBanner(
        icon: Icons.schedule_rounded,
        message: due == null
            ? 'Your items are verified.'
            : 'Verify by ${shortDate(due)}. The trade completes once '
            'everyone has verified.',
      );
    }

    final dueText = due == null ? '' : 'Verify by ${shortDate(due)}. ';
    return InfoBanner(
      icon: Icons.qr_code_2_rounded,
      message: '${dueText}Meet up, check the items, then enter the code of the '
          'person giving you items.',
      highlighted: true,
    );
  }

  /// The two sides of my exchange, in the same layout as the offer screen.
  Widget _buildExchange(_TradeData data) {
    final outgoing = data.outgoing;
    final incoming = data.incoming;
    final receiverName = data.nameOf(data.receiverId);
    final giverName = data.nameOf(data.giverId);

    return OfferExchangeCard(
      topHeading: data.receiverId == null
          ? 'You give'
          : 'You give to $receiverName',
      topIcon: Icons.north_east_rounded,
      topItems: [
        for (var i = 0; i < outgoing.length; i++)
          _exchangeItem(
            data,
            outgoing,
            i,
            'Your item, going to $receiverName',
          ),
      ],
      topEmptyText: 'No items to give in this trade.',
      bottomHeading: data.giverId == null
          ? 'You get'
          : 'You get from $giverName',
      bottomIcon: Icons.south_west_rounded,
      bottomItems: [
        for (var i = 0; i < incoming.length; i++)
          _exchangeItem(
            data,
            incoming,
            i,
            'Coming to you from $giverName',
          ),
      ],
      bottomEmptyText: 'No items to receive in this trade.',
      loading: false,
      failed: false,
      onRetry: _load,
    );
  }

  /// One item in an exchange lane: photo, title, condition, state and facts.
  ExchangeItem _exchangeItem(
      _TradeData data,
      List<TradeExchange> lane,
      int index,
      String subtitle,
      ) {
    final exchange = lane[index];
    final item = exchange.item;
    final photos = item.photoCount;
    final facts = [
      data.stateOf(exchange).label,
      if (item.manufactureYear != null) 'Made ${item.manufactureYear}',
      if (photos > 0) '$photos ${photos == 1 ? 'photo' : 'photos'}',
    ];

    return ExchangeItem(
      title: item.title,
      url: item.coverUrl,
      condition: item.condition.label,
      detail: facts.join(' · '),
      onTap: () => _openItems(lane, index, subtitle),
    );
  }

  String _partnerRole(_TradeData data, String id) {
    if (!data.isCycle) return 'Trading with';
    return id == data.receiverId ? 'You give to' : 'You get from';
  }

  /// A full person card with contact, in the same style as the offer screen.
  Widget _personCard(_TradeData data, String userId, String roleLabel) {
    final contact = data.contacts[userId];

    return OfferPersonCard(
      roleLabel: roleLabel,
      name: data.nameOf(userId),
      person: data.personOf(userId),
      whatsappNumber: contact?.number,
      detailsLoading: false,
      detailsFailed: contact?.failed ?? false,
      onRetry: _load,
      unavailableMessage: data.isOpen
          ? 'Contact is not available right now.'
          : 'Contact details were available while the trade was open.',
    );
  }
}

// -----------------------------------------------------------------------------
// Widgets
// -----------------------------------------------------------------------------

/// My six-character code, one box per character. Shown while pending, because
/// the person receiving my items needs it at the meeting.
class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionLabel('Your trade code'),
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final ch in code.split(''))
                CodeBox(char: ch, width: 40, height: 50),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Show this code to the person receiving your items. They enter it '
                'when they verify.',
            textAlign: TextAlign.center,
            style: context.texts.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// The ring in order, starting with me. Each row shows what that person gives
/// and their progress for the current stage.
class _ChainCard extends StatelessWidget {
  const _ChainCard({required this.data});

  final _TradeData data;

  @override
  Widget build(BuildContext context) {
    final order = data.chainOrder;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel('The chain · ${order.length} people'),
          const SizedBox(height: AppSpacing.md),
          for (var i = 0; i < order.length; i++) ...[
            _ChainRow(data: data, userId: order[i]),
            if (i < order.length - 1)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Center(
                  child: Icon(
                    Icons.arrow_downward_rounded,
                    size: 18,
                    color: context.colors.primary,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ChainRow extends StatelessWidget {
  const _ChainRow({required this.data, required this.userId});

  final _TradeData data;
  final String userId;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final isMe = userId == data.myId;
    final person = data.participant(userId);
    final gives = [for (final e in data.exchanges) if (e.giverId == userId) e];
    final count = gives.length;
    final receiver = gives.isEmpty ? null : data.nameOf(gives.first.receiverId);
    final name = data.nameOf(userId);

    return Row(
      children: [
        AppAvatar(
          name: name,
          url: person?.avatarUrl,
          radius: 18,
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isMe ? '$name (you)' : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: texts.titleSmall,
              ),
              if (receiver != null)
                Text(
                  '${isMe ? 'You give' : 'Gives'} $count '
                      '${count == 1 ? 'item' : 'items'} to $receiver',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.bodySmall,
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        _progressChip(data, person),
      ],
    );
  }
}

/// Progress for one person at the current stage.
Widget _progressChip(_TradeData data, TradeParticipant? person) {
  if (person == null) return const SizedBox.shrink();

  if (data.isProposed) {
    return person.accepted
        ? const StatusChip(label: 'Accepted', tone: ChipTone.success)
        : const StatusChip(label: 'Waiting', tone: ChipTone.accent);
  }
  if (data.isPending) {
    return person.verified
        ? const StatusChip(label: 'Verified', tone: ChipTone.success)
        : const StatusChip(label: 'Waiting', tone: ChipTone.accent);
  }
  if (data.status == TradeStatus.completed) {
    return const StatusChip(label: 'Done', tone: ChipTone.success);
  }
  return const SizedBox.shrink();
}

/// Shown in place of the verify button after I verify. It says what I did
/// and who is still to verify.
class _VerifiedWaitingPanel extends StatelessWidget {
  const _VerifiedWaitingPanel({required this.waitingFor});

  final List<String> waitingFor;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final colors = context.colors;
    final texts = context.texts;
    final who = _joinNames(waitingFor);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: semantic.successContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.surface,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check_rounded, size: 22, color: semantic.success),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'You verified your items',
                  style: texts.titleSmall?.copyWith(color: semantic.success),
                ),
                const SizedBox(height: 2),
                Text(
                  who.isEmpty
                      ? 'The trade completes once everyone has verified.'
                      : 'Waiting for $who to verify.',
                  style: texts.bodySmall?.copyWith(color: colors.onSurface),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Ali", "Ali and Sara", or "Ali, Sara and Omar".
String _joinNames(List<String> names) {
  if (names.isEmpty) return '';
  if (names.length == 1) return names.first;
  return '${names.take(names.length - 1).join(', ')} and ${names.last}';
}

/// A collapsible section, used for the people who are not my direct partners.
class _OthersSection extends StatefulWidget {
  const _OthersSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  State<_OthersSection> createState() => _OthersSectionState();
}

class _OthersSectionState extends State<_OthersSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          onTap: () => setState(() => _open = !_open),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(widget.title, style: context.texts.titleSmall),
              ),
              AnimatedRotation(
                turns: _open ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  Icons.expand_more_rounded,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (_open) ...[
          const SizedBox(height: AppSpacing.lg),
          for (final child in widget.children) ...[
            child,
            const SizedBox(height: AppSpacing.lg),
          ],
        ],
      ],
    );
  }
}

/// The bottom bar for the current stage.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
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
          child: child,
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Data holders
// -----------------------------------------------------------------------------

/// Contact result for one person. [failed] is true when the lookup errored.
class _Contact {
  const _Contact({this.number, this.failed = false});

  final String? number;
  final bool failed;
}

/// Where an item stands in the trade, shown on its row.
enum _ExchangeState {
  proposed('Proposed'),
  waiting('Waiting'),
  received('Received'),
  done('Done'),
  closed('Not traded');

  const _ExchangeState(this.label);

  final String label;
}

/// Everything the screen shows, loaded together.
class _TradeData {
  const _TradeData({
    required this.status,
    required this.isCycle,
    required this.verifyBy,
    required this.cancelReason,
    required this.myId,
    required this.code,
    required this.iAccepted,
    required this.iVerified,
    required this.people,
    required this.exchanges,
    required this.profiles,
    required this.contacts,
    this.rating,
  });

  final TradeStatus status;
  final bool isCycle;
  final DateTime? verifyBy;
  final String? cancelReason;
  final String myId;

  /// My own verification code.
  final String code;

  /// True once I have accepted the proposal.
  final bool iAccepted;

  /// True once I have entered the code of the person giving me items.
  final bool iVerified;

  final List<TradeParticipant> people;
  final List<TradeExchange> exchanges;

  /// Public profile (location, rating) of each other person, by user id.
  final Map<String, OfferPerson> profiles;

  /// Contact result of each other person, by user id.
  final Map<String, _Contact> contacts;

  /// Rating state for the person who gives me items. Null for active trades.
  final TradeRatingState? rating;

  bool get isProposed => status == TradeStatus.proposed;
  bool get isPending => status == TradeStatus.pending;

  /// Still open: a proposal or a pending trade. Contacts are shared only then.
  bool get isOpen => status.isActive;

  /// My code matters only while the trade is pending.
  bool get showCode => isPending && code.isNotEmpty;

  /// Items I hand over, and the items I receive. In a cycle each person has
  /// exactly one receiver and one giver, so each lane has one other person.
  List<TradeExchange> get outgoing =>
      [for (final e in exchanges) if (e.giverId == myId) e];

  List<TradeExchange> get incoming =>
      [for (final e in exchanges) if (e.receiverId == myId) e];

  String? get receiverId => outgoing.isEmpty ? null : outgoing.first.receiverId;
  String? get giverId => incoming.isEmpty ? null : incoming.first.giverId;

  /// The people I exchange with directly, without duplicates. In a direct
  /// trade this is one person, because the giver and the receiver are the same.
  List<String> get partnerIds {
    final ids = <String>[];
    for (final id in [receiverId, giverId]) {
      if (id != null && !ids.contains(id)) ids.add(id);
    }
    return ids;
  }

  /// Everyone else in the chain, who I do not exchange with directly.
  List<String> get othersInChain {
    final partners = partnerIds.toSet();
    return [
      for (final p in people)
        if (p.userId != myId && !partners.contains(p.userId)) p.userId,
    ];
  }

  /// I can verify while pending, if I still have items to receive and have
  /// not verified yet.
  bool get canVerify => isPending && !iVerified && incoming.isNotEmpty;

  /// The other people who have not verified yet, by name.
  List<String> get waitingNames => [
    for (final p in people)
      if (p.userId != myId && !p.verified) p.name,
  ];

  TradeParticipant? participant(String? id) {
    if (id == null) return null;
    for (final p in people) {
      if (p.userId == id) return p;
    }
    return null;
  }

  String nameOf(String? id) => participant(id)?.name ?? 'Trader';

  OfferPerson personOf(String id) {
    final profile = profiles[id];
    if (profile != null) return profile;
    final p = participant(id);
    return OfferPerson(
      name: p?.name ?? 'Trader',
      avatarUrl: p?.avatarUrl,
      rating: p?.rating,
      area: '',
      city: '',
    );
  }

  /// The ring starting with me, following who gives to whom.
  List<String> get chainOrder {
    final next = {for (final e in exchanges) e.giverId: e.receiverId};
    final order = [myId];
    var current = next[myId];
    while (current != null && !order.contains(current)) {
      order.add(current);
      current = next[current];
    }
    return order;
  }

  _ExchangeState stateOf(TradeExchange exchange) {
    if (status == TradeStatus.completed) return _ExchangeState.done;
    if (status == TradeStatus.cancelled || status == TradeStatus.expired) {
      return _ExchangeState.closed;
    }
    if (isProposed) return _ExchangeState.proposed;

    // Pending. For an item I receive, my own check decides. For an item I
    // give, the receiver's check decides.
    if (exchange.receiverId == myId) {
      return iVerified ? _ExchangeState.received : _ExchangeState.waiting;
    }
    final receiverVerified = participant(exchange.receiverId)?.verified ?? false;
    return receiverVerified ? _ExchangeState.received : _ExchangeState.waiting;
  }
}

DateTime? _parseOrNull(Object? value) =>
    value == null ? null : DateTime.parse(value as String);