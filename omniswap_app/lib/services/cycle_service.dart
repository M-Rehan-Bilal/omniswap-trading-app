import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_limits.dart' show kMaxCycleLength;
import '../models/post_listing.dart';
import '../models/trade_participant.dart';
import 'trade_cycle_finder.dart' show kMinCycleLength;

/// An error the user can read. The message is shown as-is.
class CycleException implements Exception {
  const CycleException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Everything a trade cycle needs from the database. Declining or
/// withdrawing a proposal uses TradeActionService.cancelTrade.
class CycleService {
  CycleService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get currentUserId {
    final user = _client.auth.currentUser;
    if (user == null) throw const CycleException('You are not signed in.');
    return user.id;
  }

  /// Proposes a cycle and returns the trade id.
  ///
  /// [ring] starts with the signed-in user's own starting point, which is
  /// either one of their posts or one of their unposted inventory items
  /// (PostListing.isInventoryOnly). The ring closes back to the first leg.
  ///
  /// [fromSearch] is true for Find Trade cycles (TradeMatch.fromSearch).
  /// [wantedKey] is the normalised searched item. Required when fromSearch
  /// is true, because the database checks that the last post holds it.
  Future<String> proposeCycle({
    required List<PostListing> ring,
    required bool fromSearch,
    String? wantedKey,
  }) async {
    if (ring.length < kMinCycleLength || ring.length > kMaxCycleLength) {
      throw CycleException(
        'A trade cycle needs between $kMinCycleLength and '
            '$kMaxCycleLength people.',
      );
    }

    final start = ring.first;
    if (start.ownerId != currentUserId) {
      throw const CycleException('A cycle must start with your own post or item.');
    }
    if (start.isInventoryOnly && !fromSearch) {
      // An unposted item has no wants. Only Find Trade can close the cycle.
      throw const CycleException(
        'Search for the item you want first, so the trade can close.',
      );
    }
    if (fromSearch && (wantedKey == null || wantedKey.isEmpty)) {
      throw const CycleException(
        'Search for the item again, then propose this trade.',
      );
    }

    final isInventoryStart = start.isInventoryOnly;

    // A post start is listed in p_post_ids. An inventory start is passed as
    // p_start_item_id, and only the other legs are listed in p_post_ids.
    final postIds = [
      for (final leg in ring.skip(isInventoryStart ? 1 : 0)) leg.postId,
    ];

    try {
      final tradeId = await _client.rpc('propose_cycle', params: {
        'p_post_ids': postIds,
        'p_search_closing': fromSearch,
        'p_wanted_key': fromSearch ? wantedKey : null,
        'p_start_item_id': isInventoryStart ? start.inventoryItemId : null,
      });
      return tradeId as String;
    } on PostgrestException catch (e) {
      throw CycleException(_messageFor(e));
    }
  }

  /// Accepts a proposed cycle. Returns true when this was the last
  /// acceptance, so the trade has started. Returns false while others are
  /// still to accept.
  Future<bool> acceptCycle(String tradeId) async {
    try {
      final started = await _client.rpc(
        'accept_cycle',
        params: {'p_trade_id': tradeId},
      );
      return started == true;
    } on PostgrestException catch (e) {
      throw CycleException(_messageFor(e));
    }
  }

  /// Everyone in one trade, with progress. Codes and phone numbers are
  /// never included. Only participants may call this.
  Future<List<TradeParticipant>> fetchParticipants(String tradeId) async {
    try {
      final raw = await _client.rpc(
        'get_trade_participants',
        params: {'p_trade_id': tradeId},
      );
      return [
        for (final row in (raw as List<dynamic>? ?? const <dynamic>[]))
          TradeParticipant.fromJson(row as Map<String, dynamic>),
      ];
    } on PostgrestException catch (e) {
      throw CycleException(_messageFor(e));
    }
  }

  /// WhatsApp number of another person in the same trade, or null if it is
  /// not available. Available while the trade is proposed or pending.
  Future<String?> fetchContact({
    required String tradeId,
    required String userId,
  }) async {
    try {
      final number = await _client.rpc('get_trade_contact', params: {
        'p_trade_id': tradeId,
        'p_other_user_id': userId,
      });
      return number is String && number.isNotEmpty ? number : null;
    } on PostgrestException catch (e) {
      throw CycleException(_messageFor(e));
    }
  }

  /// Errors raised by our SQL functions (code P0001) carry readable messages.
  static String _messageFor(PostgrestException e) {
    if (e.code == 'P0001' && e.message.isNotEmpty) return e.message;
    return 'Something went wrong. Please try again.';
  }
}