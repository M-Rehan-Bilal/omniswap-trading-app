// lib/services/offers_store.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/offer_summary.dart';
import 'app_events.dart';
import 'offers_service.dart';

/// The signed-in user's pending offers, shared by Home and the Trades tab.
///
/// One copy, reloaded when offers or trades change, and right after any
/// action that succeeds or fails (see forget() and refresh()). Screens listen
/// to this object and never keep their own copy of the offers.
class OffersStore extends ChangeNotifier {
  OffersStore._();

  static final OffersStore instance = OffersStore._();

  final OffersService _service = OffersService();

  List<OfferSummary> _pending = const [];
  bool _started = false;
  bool _loading = true;
  bool _failed = false;
  bool _running = false;
  bool _again = false;

  List<OfferSummary> get pending => _pending;

  List<OfferSummary> get received =>
      [for (final offer in _pending) if (!offer.isSent) offer];

  List<OfferSummary> get sent =>
      [for (final offer in _pending) if (offer.isSent) offer];

  bool get loading => _loading;
  bool get failed => _failed;

  /// Starts listening for changes and loads once. Called by MainShell.
  void start() {
    if (_started) return;
    _started = true;
    AppEvents.instance.addListener(_onChanged);
    unawaited(refresh());
  }

  /// Stops listening and clears the data. Called when the shell goes away.
  void stop() {
    if (!_started) return;
    _started = false;
    AppEvents.instance.removeListener(_onChanged);
    _pending = const [];
    _loading = true;
    _failed = false;
    notifyListeners();
  }

  /// Reloads only when offers or trades changed, because only those change
  /// what this list shows.
  void _onChanged() {
    final kinds = AppEvents.instance.changed;
    if (!kinds.contains(AppDataKind.offers) &&
        !kinds.contains(AppDataKind.trades)) {
      return;
    }
    unawaited(refresh());
  }

  /// Hides one offer at once, before the reload finishes. Used right after
  /// an accept, decline or cancel, so the list never shows a stale row.
  void forget(String offerId) {
    final before = _pending.length;
    _pending = [for (final offer in _pending) if (offer.id != offerId) offer];
    if (_pending.length != before) notifyListeners();
  }

  /// Reloads the pending offers. Calls made while a reload runs are merged
  /// into one more reload when it finishes.
  Future<void> refresh() async {
    if (_running) {
      _again = true;
      return;
    }

    if (Supabase.instance.client.auth.currentUser == null) {
      _pending = const [];
      _loading = false;
      notifyListeners();
      return;
    }

    _running = true;
    try {
      _pending = await _service.fetchOffers(statuses: const ['pending']);
      _failed = false;
    } catch (e) {
      debugPrint('Offers reload failed: $e');
      _failed = true;
    } finally {
      _loading = false;
      _running = false;
      notifyListeners();
    }

    if (_again) {
      _again = false;
      await refresh();
    }
  }
}