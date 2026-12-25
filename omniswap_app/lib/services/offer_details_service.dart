import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/item_condition.dart';
import '../models/offer_details.dart';
import '../models/post_details.dart';

const OfferPerson _unknownPerson = OfferPerson(
  name: 'Unknown user',
  avatarUrl: null,
  rating: null,
  area: '',
  city: '',
);

/// Loads everything for one offer you are part of.
///
/// Items come from get_offer_items(), which reads the snapshots taken when the
/// offer was made. Later edits, photo changes, trades or deletions never
/// change what an offer shows. A failure to load the items is reported, not
/// hidden, so the screen can offer a retry.
class OfferDetailsService {
  OfferDetailsService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  Future<OfferDetails> fetchOffer(String offerId) async {
    final me = _client.auth.currentUser?.id;
    if (me == null) throw StateError('No signed-in user.');

    final offer = await _client
        .from('offers')
        .select('offerer_id, target_owner_id, target_post_id')
        .eq('id', offerId)
        .single();

    final offererId = offer['offerer_id'] as String;
    final ownerId = offer['target_owner_id'] as String;
    final postId = offer['target_post_id'] as String;
    final isFromMe = offererId == me;
    final otherId = isFromMe ? ownerId : offererId;

    // Start every request now, then collect the results.
    final personFuture = _loadPerson(otherId);
    final contactFuture = _loadContact(offerId);
    final itemsFuture = _loadItems(offerId);

    final person = await personFuture;
    final contact = await contactFuture;
    final items = await itemsFuture;

    return OfferDetails(
      offerId: offerId,
      postId: postId,
      isFromMe: isFromMe,
      counterparty: person,
      whatsappNumber: contact,
      offeredItems: items.offered,
      postItems: items.postItems,
    );
  }

  /// The items this offer gave and the items it asked for, from snapshots.
  Future<({List<PostDetailItem> offered, List<PostDetailItem> postItems})>
  _loadItems(String offerId) async {
    final raw = await _client.rpc(
      'get_offer_items',
      params: {'p_offer_ids': [offerId]},
    );
    final rows = _maps(raw);
    if (rows.isEmpty) {
      return (
      offered: const <PostDetailItem>[],
      postItems: const <PostDetailItem>[],
      );
    }

    final row = rows.first;
    final offeredRaw = _maps(row['offered']);
    final postRaw = _maps(row['post_items']);

    final paths = <String>{
      for (final item in [...offeredRaw, ...postRaw])
        ..._strings(item['photo_keys']),
    };
    final urls = await _signPaths(paths);

    return (
    offered: _toItems(offeredRaw, urls),
    postItems: _toItems(postRaw, urls),
    );
  }

  List<PostDetailItem> _toItems(
      List<Map<String, dynamic>> rows,
      Map<String, String> urls,
      ) {
    final items = [
      for (final raw in rows)
        PostDetailItem(
          id: raw['snapshot_id'] as String,
          title: raw['title'] as String,
          description: (raw['description'] as String?) ?? '',
          // The snapshot always exists (a foreign key), so the condition is set.
          condition: ItemCondition.fromDb(raw['condition'] as String),
          manufactureYear: (raw['manufacture_year'] as num?)?.toInt(),
          isLegacy: raw['is_legacy'] as bool? ?? false,
          // Skip any photo whose signed URL failed.
          photoUrls: [
            for (final path in _strings(raw['photo_keys']))
              if (urls[path] != null) urls[path]!,
          ],
        ),
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return items;
  }

  /// Public profile of the other person. Never includes the phone number.
  Future<OfferPerson> _loadPerson(String userId) async {
    try {
      final row = await _client
          .from('public_profiles')
          .select('display_name, avatar_url, rating, area, city')
          .eq('id', userId)
          .maybeSingle();
      if (row == null) return _unknownPerson;

      return OfferPerson(
        name: row['display_name'] as String,
        avatarUrl: row['avatar_url'] as String?,
        rating: (row['rating'] as num?)?.toDouble(),
        area: (row['area'] as String?) ?? '',
        city: (row['city'] as String?) ?? '',
      );
    } catch (e) {
      debugPrint('Offer person load failed: $e');
      return _unknownPerson;
    }
  }

  /// WhatsApp number, or null if it is not available for this offer.
  Future<String?> _loadContact(String offerId) async {
    try {
      final number = await _client.rpc(
        'get_offer_contact',
        params: {'p_offer_id': offerId},
      );
      if (number is String && number.isNotEmpty) return number;
      return null;
    } catch (e) {
      debugPrint('Offer contact not available: $e');
      return null;
    }
  }

  /// Signed URL for each private photo path. Paths that fail are left out.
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