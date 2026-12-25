import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/item_condition.dart';
import '../models/offer_details.dart';
import '../models/post_details.dart';

/// One item moving in a trade, with the details and photos it had when the
/// trade was made, plus who gives it and who receives it.
class TradeExchange {
  const TradeExchange({
    required this.item,
    required this.giverId,
    required this.receiverId,
  });

  final PostDetailItem item;
  final String giverId;
  final String receiverId;
}

/// Loads what the trade screen shows beyond the trade row itself.
///
/// Items come from the snapshots taken when the trade started, so a later
/// edit, photo change or deletion never alters a trade. Phone numbers are
/// never read here. They come from get_trade_contact.
class TradeDetailsService {
  TradeDetailsService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  static const String _snapshotFields =
      'title, description, item_condition, manufacture_year, photo_keys, is_legacy';

  /// Every item in the trade, with the details and photos it had when the
  /// trade was made, sorted by title.
  Future<List<TradeExchange>> fetchExchanges(String tradeId) async {
    final rows = await _client
        .from('trade_items')
        .select('item_id, giver_user_id, receiver_user_id, '
        'item_snapshots($_snapshotFields)')
        .eq('trade_id', tradeId);

    final exchanges = await Future.wait<TradeExchange>([
      for (final row in _maps(rows)) _toExchange(row),
    ]);

    exchanges.sort((a, b) => a.item.title
        .toLowerCase()
        .compareTo(b.item.title.toLowerCase()));
    return exchanges;
  }

  /// Public profile details (name, photo, rating, area, city) for each
  /// person. Never includes a phone number or email. Returns an empty map
  /// on failure, because location is secondary information.
  Future<Map<String, OfferPerson>> fetchProfiles(List<String> ids) async {
    if (ids.isEmpty) return {};
    try {
      final rows = await _client
          .from('public_profiles')
          .select('id, display_name, avatar_url, rating, area, city')
          .inFilter('id', ids);

      return {
        for (final row in _maps(rows))
          row['id'] as String: OfferPerson(
            name: (row['display_name'] as String?) ?? 'Trader',
            avatarUrl: row['avatar_url'] as String?,
            rating: (row['rating'] as num?)?.toDouble(),
            area: (row['area'] as String?) ?? '',
            city: (row['city'] as String?) ?? '',
          ),
      };
    } catch (e) {
      debugPrint('Trade profiles load failed: $e');
      return {};
    }
  }

  Future<TradeExchange> _toExchange(Map<String, dynamic> row) async {
    final snapshot = row['item_snapshots'] as Map<String, dynamic>;
    final item = await _toItem({...snapshot, 'id': row['item_id']});
    return TradeExchange(
      item: item,
      giverId: row['giver_user_id'] as String,
      receiverId: row['receiver_user_id'] as String,
    );
  }

  Future<PostDetailItem> _toItem(Map<String, dynamic> raw) async {
    final keys = [
      for (final key in (raw['photo_keys'] as List<dynamic>? ?? const []))
        key as String,
    ];
    final urls = await Future.wait(keys.map(_signPath));

    return PostDetailItem(
      id: raw['id'] as String,
      title: raw['title'] as String,
      description: (raw['description'] as String?) ?? '',
      condition: ItemCondition.fromDb(raw['item_condition'] as String),
      manufactureYear: raw['manufacture_year'] as int?,
      isLegacy: raw['is_legacy'] as bool? ?? false,
      // Skip any photo whose signed URL failed.
      photoUrls: [for (final url in urls) if (url != null) url],
    );
  }

  /// Signed URL for one private photo, or null if signing fails.
  Future<String?> _signPath(String path) async {
    try {
      return await _client.storage
          .from(_imageBucket)
          .createSignedUrl(path, _signedUrlSeconds);
    } catch (_) {
      return null;
    }
  }
}

List<Map<String, dynamic>> _maps(Object? value) => [
  for (final e in (value as List<dynamic>? ?? const <dynamic>[]))
    e as Map<String, dynamic>,
];