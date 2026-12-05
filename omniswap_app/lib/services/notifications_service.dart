import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_notification.dart';

/// An error the user can read. The message is shown as-is.
class NotificationsException implements Exception {
  const NotificationsException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Holds the signed-in user's notifications, and keeps them live through a
/// realtime stream. The bell and the Notifications screen share one copy.
///
/// Notices are only written by database triggers. The app can only read,
/// mark read or unread, and delete them. Every change is applied at once
/// and put back if the save fails.
class NotificationsController extends ChangeNotifier {
  NotificationsController._();

  static final NotificationsController instance = NotificationsController._();

  /// Newest rows kept in memory. Older notices stay in the database until
  /// they are deleted or pruned (after 90 days).
  static const int _listLimit = 100;

  final SupabaseClient _client = Supabase.instance.client;

  StreamSubscription<List<Map<String, dynamic>>>? _rows;
  StreamSubscription<AuthState>? _auth;
  String? _userId;
  List<AppNotification> _items = const [];
  bool _loading = true;
  String? _error;

  /// Newest first.
  List<AppNotification> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  int get unreadCount => _items.where((n) => !n.isRead).length;

  String? get _currentUserId => _client.auth.currentUser?.id;

  /// Starts the live feed for the signed-in user. Safe to call many times.
  /// Called by the bell and the Notifications screen.
  void ensureStarted() {
    _auth ??= _client.auth.onAuthStateChange.listen(_onAuthChanged);

    final me = _currentUserId;
    if (me == null) {
      _detach();
      return;
    }
    if (me == _userId && _rows != null) return;
    _attach();
  }

  void _onAuthChanged(AuthState state) {
    final me = state.session?.user.id;
    if (me == null) {
      _detach();
      notifyListeners();
    } else if (me != _userId) {
      _attach();
      notifyListeners();
    }
  }

  void _attach() {
    _rows?.cancel();
    _userId = _currentUserId;
    _items = const [];
    _loading = true;
    _error = null;

    final me = _userId;
    if (me == null) {
      _rows = null;
      return;
    }

    // The stream sends the full list on every change, so it also covers
    // inserts from triggers, read marks and deletes.
    _rows = _client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', me)
        .order('created_at', ascending: false)
        .limit(_listLimit)
        .listen(_onRows, onError: _onStreamError);
  }

  void _detach() {
    _rows?.cancel();
    _rows = null;
    _userId = null;
    _items = const [];
    _loading = true;
    _error = null;
  }

  void _onRows(List<Map<String, dynamic>> rows) {
    _items = _parse(rows);
    _loading = false;
    _error = null;
    notifyListeners();
  }

  void _onStreamError(Object error) {
    debugPrint('Notifications stream failed: $error');
    _loading = false;
    _error = 'Could not load notifications.';
    notifyListeners();
  }

  /// Fetches the latest rows once. Used by pull-to-refresh.
  Future<void> reload() async {
    final me = _currentUserId;
    try {
      if (me == null) return;
      final rows = await _client
          .from('notifications')
          .select()
          .eq('user_id', me)
          .order('created_at', ascending: false)
          .limit(_listLimit);
      _items = _parse(rows);
      _error = null;
    } catch (e) {
      debugPrint('Notifications reload failed: $e');
      if (_items.isEmpty) _error = 'Could not load notifications.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Used by the Try again button. Starts the stream again, then fetches.
  Future<void> retry() async {
    _loading = true;
    _error = null;
    notifyListeners();
    _attach();
    await reload();
  }

  /// Marks one notice read or unread.
  Future<void> setRead(AppNotification n, {required bool read}) async {
    if (n.isRead == read) return;
    final previous = n;
    _replace(n.id, n.withReadAt(read ? DateTime.now() : null));
    try {
      await _client.from('notifications').update({
        'read_at': read ? DateTime.now().toUtc().toIso8601String() : null,
      }).eq('id', n.id);
    } catch (e) {
      debugPrint('Mark notification failed: $e');
      _replace(n.id, previous);
      throw const NotificationsException(
        'Could not update this notification. Please try again.',
      );
    }
  }

  /// Marks every unread notice as read.
  Future<void> markAllRead() async {
    final me = _currentUserId;
    if (me == null || unreadCount == 0) return;

    final before = _items;
    final now = DateTime.now();
    _items = [for (final n in _items) n.isRead ? n : n.withReadAt(now)];
    notifyListeners();

    try {
      await _client
          .from('notifications')
          .update({'read_at': now.toUtc().toIso8601String()})
          .eq('user_id', me)
          .isFilter('read_at', null);
    } catch (e) {
      debugPrint('Mark all read failed: $e');
      _items = before;
      notifyListeners();
      throw const NotificationsException(
        'Could not mark everything as read. Please try again.',
      );
    }
  }

  /// Deletes one notice. This cannot be undone.
  Future<void> delete(AppNotification n) async {
    final before = _items;
    _items = [for (final e in _items) if (e.id != n.id) e];
    notifyListeners();

    try {
      await _client.from('notifications').delete().eq('id', n.id);
    } catch (e) {
      debugPrint('Delete notification failed: $e');
      _items = before;
      notifyListeners();
      throw const NotificationsException(
        'Could not delete this notification. Please try again.',
      );
    }
  }

  /// Deletes every read notice. Unread ones stay. Returns how many were removed.
  Future<int> clearRead() async {
    final me = _currentUserId;
    final before = _items;
    final removed = before.where((n) => n.isRead).length;
    if (me == null || removed == 0) return 0;

    _items = [for (final n in before) if (!n.isRead) n];
    notifyListeners();

    try {
      await _client
          .from('notifications')
          .delete()
          .eq('user_id', me)
          .not('read_at', 'is', null);
      return removed;
    } catch (e) {
      debugPrint('Clear read notifications failed: $e');
      _items = before;
      notifyListeners();
      throw const NotificationsException(
        'Could not clear read notifications. Please try again.',
      );
    }
  }

  void _replace(String id, AppNotification value) {
    _items = [for (final n in _items) if (n.id == id) value else n];
    notifyListeners();
  }

  static List<AppNotification> _parse(List<Map<String, dynamic>> rows) {
    final parsed = <AppNotification>[];
    for (final row in rows) {
      final n = AppNotification.fromJson(row);
      if (n != null) parsed.add(n);
    }
    return parsed;
  }
}