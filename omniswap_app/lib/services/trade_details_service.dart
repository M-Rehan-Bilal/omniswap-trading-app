import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/item_condition.dart';
import '../models/offer_details.dart';
import '../models/post_details.dart';
import 'package:flutter/foundation.dart';

/// One item moving in a trade, with its full details and every photo,
/// plus who gives it and who receives it.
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

/// Loads what the trade screen shows beyond the trade row itself: every item
/// with full details, and the public profile of each person. Phone numbers
/// are never read here. They come from get_trade_contact.
class TradeDetailsService {
  TradeDetailsService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  /// Every item in the trade, with full details and all photos, sorted by title.
  Future<List<TradeExchange>> fetchExchanges(String tradeId) async {
    final rows = await _client
        .from('trade_items')
        .select('giver_user_id, receiver_user_id, '
        'items(id, title, description, item_condition, manufacture_year, '
        'item_images(position, storage_key))')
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
    final item = await _toItem(row['items'] as Map<String, dynamic>);
    return TradeExchange(
      item: item,
      giverId: row['giver_user_id'] as String,
      receiverId: row['receiver_user_id'] as String,
    );
  }

  Future<PostDetailItem> _toItem(Map<String, dynamic> raw) async {
    final images = _maps(raw['item_images'])
      ..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));

    final urls = await Future.wait(
      images.map((image) => _signPath(image['storage_key'] as String)),
    );

    return PostDetailItem(
      id: raw['id'] as String,
      title: raw['title'] as String,
      description: (raw['description'] as String?) ?? '',
      condition: ItemCondition.fromDb(raw['item_condition'] as String),
      manufactureYear: raw['manufacture_year'] as int?,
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