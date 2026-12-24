import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../models/offer_summary.dart';
import '../models/trade_summary.dart';
import '../services/notifications_service.dart';
import '../services/offers_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import 'offer_details_screen.dart';
import 'trade_screen.dart';

/// The notification centre, opened from the bell on Home and Browse.
///
/// Tap a notice: it is marked read, then the screen it is about opens.
///   offer notices        -> the offer (Accept/Decline while it is pending)
///   offer accepted       -> the trade it created
///   trade notices        -> the trade (a completed trade opens its rating)
///   new rating           -> your profile, where your average rating shows
///
/// The ⋮ button or a long press opens: Open, Mark as read/unread, Delete.
/// Swipe a row left to delete it. "Mark all read" and "Clear read" are in
/// the app bar.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.offersService});

  /// Optional, so tests can inject a fake service.
  final OffersService? offersService;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

enum _Filter { all, unread }

enum _Menu { markAllRead, clearRead }

enum _Action { open, toggleRead, delete }

const String _gone = 'This is no longer available.';

class _NotificationsScreenState extends State<NotificationsScreen> {
  final NotificationsController _store = NotificationsController.instance;
  late final OffersService _offers = widget.offersService ?? OffersService();

  _Filter _filter = _Filter.all;

  /// The notice whose target is being looked up. Its row shows a spinner.
  String? _openingId;

  @override
  void initState() {
    super.initState();
    _store.ensureStarted();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    showAppMessage(context, text);
  }

  List<AppNotification> get _visible => _filter == _Filter.unread
      ? [for (final n in _store.items) if (!n.isRead) n]
      : _store.items;

  // ---------------------------------------------------------------------------
  // Opening a notice
  // ---------------------------------------------------------------------------

  Future<void> _open(AppNotification n) async {
    if (!n.isRead) {
      // Read first, so the badge clears even if the target fails to open.
      _store.setRead(n, read: true).catchError((_) {});
    }

    if (n.type == NotificationType.ratingReceived) {
      await Navigator.pushNamed(context, '/profile');
      return;
    }

    final isOfferTarget = n.type.isOfferNotice &&
        !(n.type == NotificationType.offerAccepted && n.tradeId != null);

    if (isOfferTarget) {
      final offerId = n.offerId;
      if (offerId == null) {
        _showMessage(_gone);
        return;
      }
      await _openOffer(n.id, offerId);
      return;
    }

    final tradeId = n.tradeId;
    if (tradeId == null) {
      _showMessage(_gone);
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TradeScreen(tradeId: tradeId)),
    );
  }

  Future<void> _openOffer(String notificationId, String offerId) async {
    setState(() => _openingId = notificationId);

    OfferSummary? found;
    var failed = false;
    try {
      found = await _findOffer(offerId);
    } catch (e) {
      debugPrint('Open offer failed: $e');
      failed = true;
    }

    if (!mounted) return;
    setState(() => _openingId = null);

    if (failed) {
      _showMessage('Could not open this offer. Please try again.');
      return;
    }
    final offer = found;
    if (offer == null) {
      _showMessage('This offer is no longer available.');
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OfferDetailsScreen(offer: offer, service: _offers),
      ),
    );
  }

  Future<OfferSummary?> _findOffer(String offerId) async {
    final offers = await _offers.fetchOffers();
    for (final offer in offers) {
      if (offer.id == offerId) return offer;
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Controls
  // ---------------------------------------------------------------------------

  Future<void> _toggleRead(AppNotification n) async {
    try {
      await _store.setRead(n, read: !n.isRead);
    } on NotificationsException catch (e) {
      _showMessage(e.message);
    }
  }

  Future<void> _delete(AppNotification n) async {
    try {
      await _store.delete(n);
      _showMessage('Notification deleted');
    } on NotificationsException catch (e) {
      _showMessage(e.message);
    }
  }

  Future<void> _markAllRead() async {
    try {
      await _store.markAllRead();
      _showMessage('All notifications marked as read');
    } on NotificationsException catch (e) {
      _showMessage(e.message);
    }
  }

  Future<void> _clearRead() async {
    final hasRead = _store.items.any((n) => n.isRead);
    if (!hasRead) {
      _showMessage('There are no read notifications to clear.');
      return;
    }

    final confirmed = await showConfirmDialog(
      context,
      title: 'Clear read notifications?',
      message: 'Read notifications are removed from your list. '
          'Unread ones stay.',
      confirmLabel: 'Clear',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      final removed = await _store.clearRead();
      _showMessage(
        'Removed $removed ${removed == 1 ? 'notification' : 'notifications'}.',
      );
    } on NotificationsException catch (e) {
      _showMessage(e.message);
    }
  }

  Future<void> _showActions(AppNotification n) async {
    final action = await showModalBottomSheet<_Action>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        final texts = sheetContext.texts;

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Text(
                  n.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleSmall,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.open_in_new_rounded),
                title: const Text('Open'),
                onTap: () => Navigator.pop(sheetContext, _Action.open),
              ),
              ListTile(
                leading: Icon(n.isRead
                    ? Icons.mark_email_unread_outlined
                    : Icons.done_rounded),
                title: Text(n.isRead ? 'Mark as unread' : 'Mark as read'),
                onTap: () => Navigator.pop(sheetContext, _Action.toggleRead),
              ),
              ListTile(
                leading: Icon(Icons.delete_outline_rounded, color: colors.error),
                title: Text(
                  'Delete',
                  style: texts.bodyLarge?.copyWith(color: colors.error),
                ),
                onTap: () => Navigator.pop(sheetContext, _Action.delete),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        );
      },
    );

    if (!mounted || action == null) return;
    switch (action) {
      case _Action.open:
        _open(n);
      case _Action.toggleRead:
        _toggleRead(n);
      case _Action.delete:
        _delete(n);
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final unread = _store.unreadCount;

        return OmniScaffold(
          appBar: OmniAppBar(
            title: const Text('Notifications'),
            actions: [
              PopupMenuButton<_Menu>(
                tooltip: 'More',
                icon: const Icon(Icons.more_vert_rounded),
                onSelected: _onMenu,
                itemBuilder: (menuContext) {
                  final muted = menuContext.colors.onSurfaceVariant;
                  return [
                    PopupMenuItem<_Menu>(
                      value: _Menu.markAllRead,
                      enabled: unread > 0,
                      child: Row(
                        children: [
                          Icon(Icons.done_all_rounded, color: muted),
                          const SizedBox(width: AppSpacing.md),
                          const Text('Mark all read'),
                        ],
                      ),
                    ),
                    PopupMenuItem<_Menu>(
                      value: _Menu.clearRead,
                      child: Row(
                        children: [
                          Icon(Icons.delete_sweep_outlined, color: muted),
                          const SizedBox(width: AppSpacing.md),
                          const Text('Clear read'),
                        ],
                      ),
                    ),
                  ];
                },
              ),
            ],
          ),
          body: _buildBody(unread),
        );
      },
    );
  }

  void _onMenu(_Menu item) {
    switch (item) {
      case _Menu.markAllRead:
        _markAllRead();
      case _Menu.clearRead:
        _clearRead();
    }
  }

  Widget _buildBody(int unread) {
    if (_store.loading && _store.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _store.error;
    if (error != null && _store.items.isEmpty) {
      return ErrorState(message: error, onRetry: _store.retry);
    }

    final visible = _visible;
    final rows = _grouped(visible, DateTime.now());

    return RefreshIndicator(
      onRefresh: _store.reload,
      edgeOffset: kHeaderCurveDepth + AppSpacing.sm,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            sliver: SliverToBoxAdapter(child: _buildFilter(unread)),
          ),
          if (visible.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: _emptyState()),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  if (row is String) {
                    return Padding(
                      padding: const EdgeInsets.only(
                        top: AppSpacing.md,
                        bottom: AppSpacing.sm,
                      ),
                      child: SectionLabel(row),
                    );
                  }
                  final n = row as AppNotification;
                  final colors = context.colors;
                  final texts = context.texts;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Dismissible(
                      key: ValueKey(n.id),
                      direction: DismissDirection.endToStart,
                      onDismissed: (_) => _delete(n),
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding:
                        const EdgeInsets.only(right: AppSpacing.xl),
                        decoration: BoxDecoration(
                          color: colors.error,
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Delete',
                              style: texts.titleSmall
                                  ?.copyWith(color: colors.onError),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Icon(Icons.delete_outline_rounded,
                                color: colors.onError),
                          ],
                        ),
                      ),
                      child: _NotificationTile(
                        notification: n,
                        busy: _openingId == n.id,
                        onOpen: () => _open(n),
                        onMore: () => _showActions(n),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFilter(int unread) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<_Filter>(
        segments: [
          const ButtonSegment(value: _Filter.all, label: Text('All')),
          ButtonSegment(
            value: _Filter.unread,
            label: Text(unread == 0 ? 'Unread' : 'Unread ($unread)'),
          ),
        ],
        selected: {_filter},
        showSelectedIcon: false,
        onSelectionChanged: (selection) =>
            setState(() => _filter = selection.first),
      ),
    );
  }

  Widget _emptyState() {
    if (_filter == _Filter.unread) {
      return const EmptyState(
        icon: Icons.done_all_rounded,
        message: "You're all caught up.\nNew activity will appear here.",
      );
    }
    return const EmptyState(
      icon: Icons.notifications_none_rounded,
      message: 'No notifications yet.\n'
          'Offers, trades and ratings will show up here.',
    );
  }

  /// Puts a header before each new day group. Each item is either a String
  /// (the header) or an AppNotification.
  static List<Object> _grouped(List<AppNotification> items, DateTime now) {
    final rows = <Object>[];
    String? current;
    final today = DateUtils.dateOnly(now);

    for (final n in items) {
      final day = DateUtils.dateOnly(n.createdAt.toLocal());
      final age = today.difference(day).inDays;
      final label = age <= 0
          ? 'Today'
          : age == 1
          ? 'Yesterday'
          : age < 7
          ? 'This week'
          : 'Earlier';

      if (label != current) {
        rows.add(label);
        current = label;
      }
      rows.add(n);
    }
    return rows;
  }
}

// -----------------------------------------------------------------------------
// Row
// -----------------------------------------------------------------------------

/// One notice: icon badge, title, body and time. Unread rows are tinted and
/// have a dot beside the title.
class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.busy,
    required this.onOpen,
    required this.onMore,
  });

  final AppNotification notification;

  /// True while this notice's target is being looked up.
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final colors = context.colors;
    final texts = context.texts;
    final muted = colors.onSurfaceVariant;
    final (badgeBg, badgeFg) = _toneColors(context, n.type.tone);

    return Material(
      color: n.isRead
          ? colors.surface
          : colors.primaryContainer.withValues(alpha: 0.5),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(
          color: n.isRead
              ? colors.outlineVariant
              : colors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: InkWell(
        onTap: busy ? null : onOpen,
        onLongPress: onMore,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: badgeBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(n.type.icon, size: 20, color: badgeFg),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            n.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: texts.titleSmall?.copyWith(
                              fontWeight: n.isRead
                                  ? FontWeight.w600
                                  : FontWeight.w800,
                            ),
                          ),
                        ),
                        if (!n.isRead) ...[
                          const SizedBox(width: AppSpacing.sm),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: colors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      n.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: texts.bodyMedium?.copyWith(color: muted),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      _timeLabel(n.createdAt),
                      style: texts.labelMedium?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 40,
                height: 40,
                child: busy
                    ? Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.primary,
                    ),
                  ),
                )
                    : IconButton(
                  tooltip: 'More options',
                  onPressed: onMore,
                  icon: Icon(Icons.more_vert_rounded, color: muted),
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
// Look: icon, tone and colours per type
// -----------------------------------------------------------------------------

extension _NotificationLook on NotificationType {
  IconData get icon => switch (this) {
    NotificationType.offerReceived => Icons.local_offer_outlined,
    NotificationType.offerAccepted => Icons.handshake_outlined,
    NotificationType.offerDeclined => Icons.cancel_outlined,
    NotificationType.offerWithdrawn => Icons.undo_rounded,
    NotificationType.offerClosed => Icons.lock_outline_rounded,
    NotificationType.cycleInvite => Icons.group_add_outlined,
    NotificationType.cycleStarted => Icons.play_circle_outline_rounded,
    NotificationType.tradeCancelled => Icons.cancel_outlined,
    NotificationType.tradeCompleted =>
    Icons.check_circle_outline_rounded,
    NotificationType.tradeExpired => Icons.timer_off_outlined,
    NotificationType.verifyReminder => Icons.alarm_rounded,
    NotificationType.itemsConfirmed => Icons.inventory_2_outlined,
    NotificationType.ratingReceived => Icons.star_rounded,
  };

  /// accent = needs your action, success = done well, danger = failed or
  /// ended badly, primary = information, neutral = closed by the system.
  ChipTone get tone => switch (this) {
    NotificationType.offerReceived ||
    NotificationType.cycleInvite ||
    NotificationType.verifyReminder =>
    ChipTone.accent,
    NotificationType.offerAccepted ||
    NotificationType.tradeCompleted =>
    ChipTone.success,
    NotificationType.offerDeclined ||
    NotificationType.tradeCancelled ||
    NotificationType.tradeExpired =>
    ChipTone.danger,
    NotificationType.cycleStarted ||
    NotificationType.itemsConfirmed ||
    NotificationType.ratingReceived =>
    ChipTone.primary,
    NotificationType.offerWithdrawn ||
    NotificationType.offerClosed =>
    ChipTone.neutral,
  };
}

(Color, Color) _toneColors(BuildContext context, ChipTone tone) {
  final colors = context.colors;
  final semantic = context.semantic;

  return switch (tone) {
    ChipTone.accent => (colors.secondary, colors.onSecondary),
    ChipTone.success => (semantic.successContainer, semantic.success),
    ChipTone.danger => (colors.errorContainer, colors.error),
    ChipTone.primary => (colors.primaryContainer, colors.primary),
    ChipTone.neutral => (colors.surfaceContainerHighest, colors.onSurfaceVariant),
  };
}

/// "5m ago", "3h ago", "2d ago", or the date after a week.
String _timeLabel(DateTime value) {
  final diff = DateTime.now().difference(value.toLocal());
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return shortDate(value);
}