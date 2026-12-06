import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/item_condition.dart';
import '../models/offer_summary.dart';
import '../models/post_details.dart';
import '../models/post_offer.dart';

/// Reads every offer on a post through get_post_offers().
class PostOffersService {
  PostOffersService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  /// Pending offers, and accepted offers whose trade is in progress.
  /// Newest first.
  Future<List<PostOffer>> fetchOffersForPost(String postId) async {
    final raw = await _client.rpc(
      'get_post_offers',
      params: {'p_post_id': postId},
    );
    final rows = _maps(raw);

    // Sign every photo in one batch, so the list loads quickly.
    final paths = <String>{};
    for (final row in rows) {
      for (final item in _maps(row['items'])) {
        paths.addAll(_strings(item['photos']));
      }
    }
    final urls = await _signPaths(paths);

    return [for (final row in rows) _toOffer(row, urls)];
  }

  PostOffer _toOffer(Map<String, dynamic> row, Map<String, String> urls) {
    final offerer = row['offerer'] as Map<String, dynamic>;

    return PostOffer(
      id: row['id'] as String,
      offererId: row['offerer_id'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      isMine: row['is_mine'] as bool? ?? false,
      status: OfferStatus.fromDb(row['status'] as String? ?? 'pending'),
      isBlocked: row['is_blocked'] as bool? ?? false,
      offerer: PostOfferer(
        name: offerer['name'] as String? ?? 'Trader',
        avatarUrl: offerer['avatar_url'] as String?,
        rating: (offerer['rating'] as num?)?.toDouble(),
      ),
      items: [for (final item in _maps(row['items'])) _toItem(item, urls)],
    );
  }

  PostDetailItem _toItem(Map<String, dynamic> raw, Map<String, String> urls) {
    return PostDetailItem(
      id: raw['id'] as String,
      title: raw['title'] as String,
      description: raw['description'] as String? ?? '',
      condition: ItemCondition.fromDb(raw['condition'] as String),
      manufactureYear: (raw['manufacture_year'] as num?)?.toInt(),
      // Skip any photo whose signed URL failed.
      photoUrls: [
        for (final path in _strings(raw['photos']))
          if (urls[path] != null) urls[path]!,
      ],
    );
  }

  Future<Map<String, String>> _signPaths(Set<String> paths) async {
    if (paths.isEmpty) return {};

    final storage = _client.storage.from(_imageBucket);
    final urls = <String, String>{};

    await Future.wait(paths.map((path) async {
      try {
        urls[path] = await storage.createSignedUrl(path, _signedUrlSeconds);
      } catch (_) {
        // Skip this photo. The item shows a placeholder.
      }
    }));

    return urls;
  }
}

List<Map<String, dynamic>> _maps(Object? value) => [
  for (final e in (value as List<dynamic>? ?? const <dynamic>[]))
    e as Map<String, dynamic>,
];

List<String> _strings(Object? value) => [
  for (final e in (value as List<dynamic>? ?? const <dynamic>[])) e as String,
];