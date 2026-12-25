// lib/services/app_events.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The kinds of data the app can change. A screen reloads only for the kinds
/// it shows, so a change that cannot affect it costs nothing.
enum AppDataKind { listings, offers, trades }

/// One place that tells screens "this kind of data changed".
///
/// Fed by two sources:
///  * markChanged(), called by the app after a save. Without a set it means
///    "everything changed", so older call sites keep working.
///  * realtime changes to offers and trades. RLS sends these only to the
///    people in the offer or trade.
///
/// Changes are merged for [_coalesce] and then sent once. Listeners read
/// [changed] to see which kinds the send contained.
class AppEvents extends ChangeNotifier {
  AppEvents._();

  static final AppEvents instance = AppEvents._();

  static const Duration _coalesce = Duration(milliseconds: 300);

  final Set<AppDataKind> _pending = {};
  Set<AppDataKind> _changed = {};
  Timer? _timer;
  RealtimeChannel? _channel;

  /// The kinds sent by the last notification. Read it inside a listener.
  Set<AppDataKind> get changed => _changed;

  void markChanged([Set<AppDataKind>? kinds]) {
    _pending.addAll(kinds ?? AppDataKind.values);
    _timer?.cancel();
    _timer = Timer(_coalesce, _flush);
  }

  void _flush() {
    _timer = null;
    if (_pending.isEmpty) return;
    _changed = Set.of(_pending);
    _pending.clear();
    notifyListeners();
  }

  /// Starts the realtime feed for the signed-in user. Safe to call twice.
  void start() {
    if (_channel != null) return;
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;

    _channel = client
        .channel('app-events-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'offers',
      callback: (_) => markChanged({AppDataKind.offers}),
    )
        .onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'trades',
      // A trade starting or ending also closes posts and frees items.
      callback: (_) =>
          markChanged({AppDataKind.trades, AppDataKind.listings}),
    )
        .subscribe();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _pending.clear();
    _changed = {};
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
  }
}