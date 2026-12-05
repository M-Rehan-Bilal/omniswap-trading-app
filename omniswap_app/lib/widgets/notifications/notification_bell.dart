import 'package:flutter/material.dart';

import '../../services/notifications_service.dart';
import '../../theme/theme.dart';

/// The bell in the app bar. Shows the unread count live, and opens the
/// Notifications screen when tapped.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  final NotificationsController _store = NotificationsController.instance;

  @override
  void initState() {
    super.initState();
    _store.ensureStarted();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final count = _store.unreadCount;

        return IconButton(
          tooltip: count == 0
              ? 'Notifications'
              : 'Notifications, $count unread',
          onPressed: () => Navigator.pushNamed(context, '/notifications'),
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text(count > 99 ? '99+' : '$count'),
            backgroundColor: colors.secondary,
            textColor: colors.onSecondary,
            child: const Icon(Icons.notifications_none_rounded),
          ),
        );
      },
    );
  }
}