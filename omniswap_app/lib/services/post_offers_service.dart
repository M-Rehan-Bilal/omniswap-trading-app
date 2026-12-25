import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/item_condition.dart';
import '../models/offer_summary.dart';
import '../models/post_details.dart';
import '../models/post_offer.dart';

/// Reads every offer on a post.
///
/// get_post_offers() returns snapshot ids and photo counts, never storage
/// keys. Photo keys come from get_offer_photo_keys(), which returns only the
/// photos this user may read. Each key is then signed. Storage RLS checks the
/// same rule again, so a signed URL is refused if the rule no longer holds.
class PostOffersService {
  PostOffersService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  /// Same limit as get_offer_photo_keys() in the database.
  static const int _idsPerCall = 200;

  /// Pending offers, and accepted offers whose trade is in progress.
  /// Newest first.
  Future<List<PostOffer>> fetchOffersForPost(String postId) async {
    final raw = await _client.rpc(
      'get_post_offers',
      params: {'p_post_id': postId},
    );
    final rows = _maps(raw);

    // Only snapshots that have photos need a key lookup.
    final snapshotIds = <String>{
      for (final row in rows)
        for (final item in _maps(row['items']))
          if ((item['photo_count'] as num? ?? 0) > 0)
            item['snapshot_id'] as String,
    };
    final keysBySnapshot = await _photoKeysFor(snapshotIds);

    // Sign every photo in one batch, so the list loads quickly.
    final urls = await _signPaths({
      for (final keys in keysBySnapshot.values) ...keys,
    });

    return [for (final row in rows) _toOffer(row, keysBySnapshot, urls)];
  }

  /// Photo keys for each snapshot the user may read. Asks in batches, because
  /// the database accepts at most 200 ids per call.
  Future<Map<String, List<String>>> _photoKeysFor(
      Set<String> snapshotIds,
      ) async {
    final ids = snapshotIds.toList();
    final keysBySnapshot = <String, List<String>>{};

    for (var start = 0; start < ids.length; start += _idsPerCall) {
      final end = start + _idsPerCall < ids.length
          ? start + _idsPerCall
          : ids.length;
      final raw = await _client.rpc(
        'get_offer_photo_keys',
        params: {'p_snapshot_ids': ids.sublist(start, end)},
      );
      for (final row in _maps(raw)) {
        keysBySnapshot[row['snapshot_id'] as String] = _strings(row['keys']);
      }
    }
    return keysBySnapshot;
  }

  PostOffer _toOffer(
      Map<String, dynamic> row,
      Map<String, List<String>> keysBySnapshot,
      Map<String, String> urls,
      ) {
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
      items: [
        for (final item in _maps(row['items']))
          _toItem(item, keysBySnapshot, urls),
      ],
    );
  }

  PostDetailItem _toItem(
      Map<String, dynamic> raw,
      Map<String, List<String>> keysBySnapshot,
      Map<String, String> urls,
      ) {
    final snapshotId = raw['snapshot_id'] as String;
    final paths = keysBySnapshot[snapshotId] ?? const <String>[];

    return PostDetailItem(
      // The snapshot id stands in for the item id. Offers show history, so
      // the live item id is not used.
      id: snapshotId,
      title: raw['title'] as String,
      description: raw['description'] as String? ?? '',
      condition: ItemCondition.fromDb(raw['condition'] as String),
      manufactureYear: (raw['manufacture_year'] as num?)?.toInt(),
      // Skip any photo whose signed URL failed.
      photoUrls: [
        for (final path in paths)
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