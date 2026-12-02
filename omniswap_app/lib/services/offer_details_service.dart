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
/// Every helper handles its own errors, so one failing part never hides the rest.
class OfferDetailsService {
  OfferDetailsService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  static const String _itemSelect =
      'id, title, description, item_condition, manufacture_year, '
      'item_images(position, storage_key)';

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
    final offeredFuture = _loadOfferedItems(offerId);
    final postFuture = _loadPostItems(offerId);

    return OfferDetails(
      offerId: offerId,
      postId: postId,
      isFromMe: isFromMe,
      counterparty: await personFuture,
      whatsappNumber: await contactFuture,
      offeredItems: await offeredFuture,
      postItems: await postFuture,
    );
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

  /// The items the offerer gives.
  Future<List<PostDetailItem>> _loadOfferedItems(String offerId) async {
    try {
      final links = await _client
          .from('offer_items')
          .select('item_id')
          .eq('offer_id', offerId);

      final ids = [
        for (final row in _maps(links)) row['item_id'] as String,
      ];
      if (ids.isEmpty) return const [];

      final rows = await _client
          .from('items')
          .select(_itemSelect)
          .inFilter('id', ids);

      return _toItems(_maps(rows));
    } catch (e) {
      debugPrint('Offered items load failed: $e');
      return const [];
    }
  }

  /// The items in the target post (what the post owner gives).
  /// The items of the post as they were when the offer was made. These come
  /// from offer_post_items, so the list stays correct after the post closes.
  Future<List<PostDetailItem>> _loadPostItems(String offerId) async {
    try {
      final links = await _client
          .from('offer_post_items')
          .select('item_id')
          .eq('offer_id', offerId);

      final ids = [for (final row in _maps(links)) row['item_id'] as String];
      if (ids.isEmpty) return const [];

      final rows = await _client
          .from('items')
          .select(_itemSelect)
          .inFilter('id', ids);

      return _toItems(_maps(rows));
    } catch (e) {
      debugPrint('Post items load failed: $e');
      return const [];
    }
  }

  Future<List<PostDetailItem>> _toItems(List<Map<String, dynamic>> rows) {
    final sorted = [...rows]
      ..sort((a, b) => _lower(a['title']).compareTo(_lower(b['title'])));
    return Future.wait(sorted.map(_toItem));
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
      description: raw['description'] as String,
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

String _lower(Object? value) => (value as String).toLowerCase();