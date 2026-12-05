import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/trade_participant.dart';
import '../models/trade_summary.dart';
import '../services/cycle_service.dart';
import '../services/trade_action_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/contact_section.dart';
import 'verify_item_screen.dart';

/// The trade page for a direct trade or a cycle. It changes with the stage:
///   proposed: review the people and items, then accept, decline or withdraw.
///   pending:  show my trade code, contacts, and verify the items I receive.
///   closed:   show the outcome.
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

  _TradeData? _data;
  bool _loading = true;
  String? _error;

  /// True while an accept, decline, withdraw or cancel is running.
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ---------------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------------

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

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

      // 3. Everyone in the trade, with progress. Names come from here.
      final people = await _cycles.fetchParticipants(widget.tradeId);
      final names = {for (final p in people) p.userId: p.name};

      // 4. The items, with who gives them to whom.
      final rows = await _client
          .from('trade_items')
          .select('giver_user_id, receiver_user_id, '
          'items(title, item_images(position, storage_key))')
          .eq('trade_id', widget.tradeId);

      final exchanges = <_Exchange>[];
      for (final raw in rows) {
        final row = raw as Map<String, dynamic>;
        final item = row['items'] as Map<String, dynamic>;
        final giver = row['giver_user_id'] as String;
        final receiver = row['receiver_user_id'] as String;

        exchanges.add(_Exchange(
          title: item['title'] as String,
          url: await _coverUrl(item),
          giverId: giver,
          receiverId: receiver,
          fromName: names[giver] ?? 'Unknown',
          toName: names[receiver] ?? 'Unknown',
        ));
      }

      if (!mounted) return;
      setState(() {
        _data = _TradeData(
          status: TradeStatus.fromDb(trade['status'] as String),
          isCycle: trade['trade_type'] == 'cycle',
          verifyBy: _parseOrNull(trade['verify_by']),
          cancelReason: trade['cancel_reason'] as String?,
          myId: me,
          code: (mine?['verification_code'] as String?) ?? '',
          iAccepted: mine?['accepted_at'] != null,
          iVerified: mine?['received_verified_at'] != null,
          people: people,
          exchanges: exchanges,
        );
      });
    } catch (e) {
      debugPrint('Trade load failed: $e');
      if (!mounted) return;
      setState(() => _error = 'Could not load this trade.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Signed URL for the item's first photo, or null if it has none.
  Future<String?> _coverUrl(Map<String, dynamic> item) async {
    final images = [
      for (final raw in (item['item_images'] as List<dynamic>? ?? const []))
        raw as Map<String, dynamic>,
    ]..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));

    if (images.isEmpty) return null;
    try {
      return await _client.storage
          .from('item-images')
          .createSignedUrl(images.first['storage_key'] as String, 60 * 60);
    } catch (_) {
      return null;
    }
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
      message: 'The trade starts once everyone accepts. Then the posts '
          'close, and you meet to check and verify the items.',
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
  /// For a pending trade, the same call cancels it.
  Future<void> _cancel({required bool proposal}) async {
    if (_busy) return;

    final reason = await showCancelReasonDialog(
      context,
      title: proposal ? 'Decline this trade?' : 'Cancel this trade?',
    );
    if (reason == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await _trades.cancelTrade(tradeId: widget.tradeId, reason: reason);
      if (!mounted) return;
      showAppMessage(context, proposal ? 'Trade declined.' : 'Trade cancelled.');
      await _load();
    } on TradeActionException catch (e) {
      if (mounted) showAppMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Opens the verify screen for the items I receive. Reloads when it closes.
  Future<void> _openVerify(_TradeData data) async {
    final incoming = data.incoming;
    if (incoming.isEmpty) return;

    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => VerifyItemScreen(
          tradeId: widget.tradeId,
          itemTitles: [for (final e in incoming) e.title],
          itemPhotoUrl: incoming.first.url,
          fromName: incoming.first.fromName,
        ),
      ),
    );
    if (changed == true) _load();
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final data = _data;

    return Scaffold(
      appBar: AppBar(title: const Text('Trade')),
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

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          _buildHeader(data),
          const SizedBox(height: AppSpacing.lg),
          _buildStateBanner(data),
          const SizedBox(height: AppSpacing.lg),
          _PeopleCard(data: data),
          if (data.showCode) ...[
            const SizedBox(height: AppSpacing.lg),
            _buildCodeCard(data.code),
          ],
          const SizedBox(height: AppSpacing.xl),
          Text('Items in this trade', style: context.texts.titleMedium),
          const SizedBox(height: AppSpacing.md),
          for (final exchange in data.exchanges) ...[
            _buildExchangeCard(exchange, data),
            const SizedBox(height: AppSpacing.md),
          ],
          if (data.isOpen && data.contactPeople.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xl),
            const SectionLabel('Contacts'),
            const SizedBox(height: AppSpacing.md),
            for (final person in data.contactPeople) ...[
              _ContactTile(
                tradeId: widget.tradeId,
                person: person,
                cycles: _cycles,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
          ],
          if (data.isPending) ...[
            const SizedBox(height: AppSpacing.md),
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

  /// The bottom action for the current stage. Null when there is nothing
  /// to do (the trade is closed, or I have verified already).
  Widget? _buildBar(_TradeData data) {
    final colors = context.colors;

    if (data.isProposed) {
      final secondary = OutlinedButton(
        onPressed: _busy ? null : () => _cancel(proposal: true),
        child: Text(data.iAccepted ? 'Withdraw' : 'Decline'),
      );

      if (data.iAccepted) {
        return _BottomBar(child: secondary);
      }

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

    if (data.canVerify) {
      return _BottomBar(
        child: ElevatedButton(
          onPressed: _busy ? null : () => _openVerify(data),
          child: const Text('Meet and verify'),
        ),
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
      return data.iAccepted
          ? const InfoBanner(
        icon: Icons.hourglass_bottom_rounded,
        message: 'You accepted. Waiting for the others to accept.',
      )
          : const InfoBanner(
        icon: Icons.rule_rounded,
        message: 'Review the trade. It starts only after everyone accepts.',
        highlighted: true,
      );
    }

    // Pending.
    final due = data.verifyBy;
    final dueText = due == null ? '' : 'Verify by ${shortDate(due)}. ';
    if (data.iVerified) {
      return InfoBanner(
        icon: Icons.hourglass_bottom_rounded,
        message: '${dueText}You verified your items. '
            'Waiting for the others to verify.',
      );
    }
    return InfoBanner(
      icon: Icons.qr_code_2_rounded,
      message: '${dueText}Meet up, check the items, then verify with the code '
          'of the person giving you items.',
      highlighted: true,
    );
  }

  /// My six-character code, one box per character. Shown only while pending,
  /// because that is when the person receiving my items needs it.
  Widget _buildCodeCard(String code) {
    final chars = code.isEmpty ? List.filled(6, '-') : code.split('');

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionLabel('Your trade code'),
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final ch in chars) CodeBox(char: ch, width: 40, height: 50),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Show this code when you meet. The person receiving your items '
                'enters it.',
            textAlign: TextAlign.center,
            style: context.texts.bodySmall,
          ),
        ],
      ),
    );
  }

  /// One item in the trade, with who gives it to whom and its state.
  Widget _buildExchangeCard(_Exchange exchange, _TradeData data) {
    final texts = context.texts;
    final state = data.stateOf(exchange);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            height: 52,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: ItemPhoto(url: exchange.url, iconSize: 22),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exchange.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  '${exchange.fromName} to ${exchange.toName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          StatusChip(label: state.label, tone: state.tone),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Widgets
// -----------------------------------------------------------------------------

/// Everyone in the trade, with their progress for the current stage.
class _PeopleCard extends StatelessWidget {
  const _PeopleCard({required this.data});

  final _TradeData data;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final people = data.people;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(data.isCycle ? 'The chain' : 'People'),
          const SizedBox(height: AppSpacing.md),
          for (final person in people) ...[
            Row(
              children: [
                AppAvatar(
                  name: person.name,
                  url: person.avatarUrl,
                  radius: 18,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    person.isMe ? '${person.name} (you)' : person.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: texts.titleSmall,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                _stateChip(person),
              ],
            ),
            if (person != people.last) const SizedBox(height: AppSpacing.md),
          ],
        ],
      ),
    );
  }

  Widget _stateChip(TradeParticipant person) {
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
}

/// One person's WhatsApp contact, loaded when the screen shows it. Only
/// people who give or receive items with me are shown.
class _ContactTile extends StatefulWidget {
  const _ContactTile({
    required this.tradeId,
    required this.person,
    required this.cycles,
  });

  final String tradeId;
  final TradeParticipant person;
  final CycleService cycles;

  @override
  State<_ContactTile> createState() => _ContactTileState();
}

class _ContactTileState extends State<_ContactTile> {
  late final Future<String?> _number = widget.cycles.fetchContact(
    tradeId: widget.tradeId,
    userId: widget.person.userId,
  );

  String _errorText(Object? error) =>
      error is CycleException ? error.message : 'Could not load contact.';

  @override
  Widget build(BuildContext context) {
    final name = widget.person.name;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: context.texts.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          FutureBuilder<String?>(
            future: _number,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const InfoBanner(
                  icon: Icons.hourglass_top_rounded,
                  message: 'Loading contact...',
                );
              }
              if (snapshot.hasError) {
                return InfoBanner(
                  icon: Icons.cloud_off_rounded,
                  message: _errorText(snapshot.error),
                );
              }
              final number = snapshot.data;
              if (number == null) {
                return const InfoBanner(
                  icon: Icons.lock_outline_rounded,
                  message: 'Contact is not available right now.',
                );
              }
              return ContactSection(
                number: number,
                whatsappMessage:
                'Hi $name, I am contacting you about our OmniSwap trade.',
              );
            },
          ),
        ],
      ),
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

/// Where an item stands in the trade, as shown on its row.
enum _ExchangeState {
  proposed('Proposed', ChipTone.neutral),
  waiting('Waiting', ChipTone.accent),
  received('Received', ChipTone.success),
  done('Done', ChipTone.success),
  closed('Not traded', ChipTone.neutral);

  const _ExchangeState(this.label, this.tone);

  final String label;
  final ChipTone tone;
}

/// Everything the screen shows, loaded once.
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
  final List<_Exchange> exchanges;

  bool get isProposed => status == TradeStatus.proposed;
  bool get isPending => status == TradeStatus.pending;

  /// Still open: a proposal or a pending trade.
  bool get isOpen => status.isActive;

  /// My code matters only while the trade is pending.
  bool get showCode => isPending && code.isNotEmpty;

  /// Items I receive.
  List<_Exchange> get incoming =>
      [for (final e in exchanges) if (e.receiverId == myId) e];

  /// I can verify while pending, if I still have items to receive.
  bool get canVerify => isPending && !iVerified && incoming.isNotEmpty;

  /// The people I give to or receive from, excluding me. In a direct trade
  /// that is one person. In a cycle it is the two neighbours in the ring.
  List<TradeParticipant> get contactPeople {
    final ids = <String>{};
    for (final e in exchanges) {
      ids
        ..add(e.giverId)
        ..add(e.receiverId);
    }
    ids.remove(myId);
    return [for (final p in people) if (ids.contains(p.userId)) p];
  }

  _ExchangeState stateOf(_Exchange exchange) {
    if (status == TradeStatus.completed) return _ExchangeState.done;
    if (status == TradeStatus.cancelled || status == TradeStatus.expired) {
      return _ExchangeState.closed;
    }
    if (isProposed) return _ExchangeState.proposed;
    if (exchange.receiverId == myId && iVerified) {
      return _ExchangeState.received;
    }
    return _ExchangeState.waiting;
  }
}

/// One item moving from one person to another.
class _Exchange {
  const _Exchange({
    required this.title,
    required this.url,
    required this.giverId,
    required this.receiverId,
    required this.fromName,
    required this.toName,
  });

  final String title;
  final String? url;
  final String giverId;
  final String receiverId;
  final String fromName;
  final String toName;
}

DateTime? _parseOrNull(Object? value) =>
    value == null ? null : DateTime.parse(value as String);