import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/trade_rating.dart';
import 'app_events.dart';

/// An error the user can read. The message is shown as-is.
class RatingException implements Exception {
  const RatingException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads the rating state of a trade, saves a rating, and records a skip.
/// The database checks every rule again, so the app only forwards the choice.
class RatingService {
  RatingService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// The rating state for the trade, as seen by the signed-in user.
  Future<TradeRatingState> fetchState(String tradeId) async {
    try {
      final raw = await _client.rpc(
        'get_trade_rating',
        params: {'p_trade_id': tradeId},
      );
      return TradeRatingState.fromJson(Map<String, dynamic>.from(raw as Map));
    } on PostgrestException catch (e) {
      throw _failure('get_trade_rating', e);
    }
  }

  /// Saves the one rating. The database also records the decision, so the
  /// prompt cannot be reopened afterwards.
  Future<void> submit({
    required String tradeId,
    required int stars,
    required List<String> tags,
  }) async {
    if (stars < 1 || stars > 5) {
      throw const RatingException('Choose between 1 and 5 stars.');
    }
    try {
      await _client.rpc('rate_trade_partner', params: {
        'p_trade_id': tradeId,
        'p_stars': stars,
        'p_tags': tags,
      });
    } on PostgrestException catch (e) {
      throw _failure('rate_trade_partner', e);
    }
    AppEvents.instance.markChanged({AppDataKind.trades});
  }

  /// The user skipped the rating. This is final.
  Future<void> close(String tradeId) async {
    try {
      await _client.rpc('close_trade_rating', params: {
        'p_trade_id': tradeId,
      });
    } on PostgrestException catch (e) {
      throw _failure('close_trade_rating', e);
    }
  }

  /// Logs the real database error, then returns the message for the user.
  static RatingException _failure(String function, PostgrestException e) {
    debugPrint('$function failed: code=${e.code}, message=${e.message}, '
        'details=${e.details}, hint=${e.hint}');
    return RatingException(_messageFor(e));
  }

  /// Errors raised by our SQL functions (code P0001) carry readable messages.
  static String _messageFor(PostgrestException e) {
    if (e.code == 'P0001' && e.message.isNotEmpty) return e.message;
    return 'Something went wrong. Please try again.';
  }
}