import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/item_condition.dart';
import '../models/offer_summary.dart';
import 'offer_service.dart' show OfferException;

/// Reads and updates the signed-in user's offers (sent and received).
/// Creating an offer lives in OfferService.
class OffersService {
  OffersService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  /// offer_post_items is a snapshot of the post's items, taken when the offer
  /// was made. It stays correct after the post closes.
  static const String _offerSelect =
      'id, offerer_id, target_post_id, target_owner_id, status, created_at, '
      'offer_items(item_id), offer_post_items(item_id)';

  String get currentUserId {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('No signed-in user.');
    return user.id;
  }

  /// Every offer I sent or received, newest first.
  /// Row level security already limits the rows to my own offers.
  Future<List<OfferSummary>> fetchOffers() async {
    final response = await _client
        .from('offers')
        .select(_offerSelect)
        .order('created_at', ascending: false);

    return _summarize(response as List);
  }

  /// Pending and accepted offers made on one post, newest first.
  /// Row level security shows the post owner every offer made to the post,
  /// and anyone else only the offers they made themselves.
  /// Declined and cancelled offers are left out, because their items are
  /// no longer visible to the parties.
  Future<List<OfferSummary>> fetchOffersForPost(String postId) async {
    final response = await _client
        .from('offers')
        .select(_offerSelect)
        .eq('target_post_id', postId)
        .inFilter('status', ['pending', 'accepted'])
        .order('created_at', ascending: false);

    return _summarize(response as List);
  }

  /// I made this offer and now take it back.
  Future<void> cancelOffer(String offerId) =>
      _closeOffer(offerId, 'cancelled');

  /// Someone made this offer to me and I turn it down.
  Future<void> declineOffer(String offerId) =>
      _closeOffer(offerId, 'declined');

  Future<void> _closeOffer(String offerId, String status) async {
    final rows = await _client
        .from('offers')
        .update({
      'status': status,
      'responded_at': DateTime.now().toUtc().toIso8601String(),
    })
        .eq('id', offerId)
        .eq('status', 'pending')
        .select('id');

    // Row level security matches nothing if the offer is no longer pending.
    if (rows.isEmpty) {
      throw const OfferException('This offer can no longer be changed.');
    }
  }

  // ---------------------------------------------------------------------------
  // Shared mapping from offer rows to summaries
  // ---------------------------------------------------------------------------

  Future<List<OfferSummary>> _summarize(List<dynamic> response) async {
    final me = currentUserId;

    final rows = [
      for (final row in response) row as Map<String, dynamic>,
    ];
    if (rows.isEmpty) return [];

    final itemIds = <String>{};
    final userIds = <String>{};
    final postIds = <String>{};
    for (final row in rows) {
      itemIds.addAll(_itemIdsOf(row['offer_items']));
      itemIds.addAll(_itemIdsOf(row['offer_post_items']));
      userIds.add(row['offerer_id'] == me
          ? row['target_owner_id'] as String
          : row['offerer_id'] as String);
      postIds.add(row['target_post_id'] as String);
    }

    final items = await _fetchItems(itemIds);
    final names = await _fetchNames(userIds);
    final lockedPosts = await _fetchPostsWithLockedItems(postIds);

    final paths = <String>{
      for (final i in items.values)
        if (i.coverPath != null) i.coverPath!,
    };
    final urls = await _signPaths(paths);

    OfferEntry entry(_RawItem raw) => OfferEntry(
      title: raw.title,
      url: raw.coverPath == null ? null : urls[raw.coverPath],
      conditionLabel: raw.conditionLabel,
    );

    /// The items linked to one offer, sorted by title. Items that cannot be
    /// read (for example, deleted) are skipped.
    List<_RawItem> resolve(Object? link) {
      final found = [
        for (final id in _itemIdsOf(link))
          if (items[id] != null) items[id]!,
      ];
      found.sort(
              (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      return found;
    }

    final summaries = <OfferSummary>[];
    for (final row in rows) {
      final isSent = row['offerer_id'] == me;
      final otherId = isSent
          ? row['target_owner_id'] as String
          : row['offerer_id'] as String;
      final postId = row['target_post_id'] as String;
      final status = OfferStatus.fromDb(row['status'] as String);
      final offered = resolve(row['offer_items']);

      // A pending offer is blocked while one of its items is in a trade, or
      // the post it was made to holds an item in a trade. Same rule as the
      // database's accept_offer, so the Accept button can be disabled.
      final isBlocked = status == OfferStatus.pending &&
          (offered.any((raw) => !raw.available) ||
              lockedPosts.contains(postId));

      summaries.add(OfferSummary(
        id: row['id'] as String,
        postId: postId,
        status: status,
        createdAt: DateTime.parse(row['created_at'] as String),
        isSent: isSent,
        otherUserId: otherId,
        otherName: names[otherId] ?? 'Unknown user',
        offered: [for (final raw in offered) entry(raw)],
        postItems: [
          for (final raw in resolve(row['offer_post_items'])) entry(raw),
        ],
        isBlocked: isBlocked,
      ));
    }
    return summaries;
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// The item ids in an embedded list such as offer_items or offer_post_items.
  static List<String> _itemIdsOf(Object? link) => [
    for (final e in (link as List<dynamic>? ?? const <dynamic>[]))
      (e as Map<String, dynamic>)['item_id'] as String,
  ];

  Future<Map<String, _RawItem>> _fetchItems(Set<String> ids) async {
    if (ids.isEmpty) return {};
    final rows = await _client
        .from('items')
        .select(
      'id, title, item_condition, status, deleted_at, '
          'item_images(position, storage_key)',
    )
        .inFilter('id', ids.toList());

    return {
      for (final row in rows)
        row['id'] as String: _RawItem(
          title: row['title'] as String,
          coverPath: _cover(row),
          conditionLabel: _conditionLabel(row['item_condition']),
          available: row['status'] == 'available' && row['deleted_at'] == null,
        ),
    };
  }

  /// Posts that hold at least one item in a trade. A post in this set cannot
  /// accept an offer until that trade ends.
  Future<Set<String>> _fetchPostsWithLockedItems(Set<String> postIds) async {
    if (postIds.isEmpty) return {};
    final rows = await _client
        .from('items')
        .select('post_id')
        .inFilter('post_id', postIds.toList())
        .neq('status', 'available');

    return {
      for (final row in rows)
        if (row['post_id'] != null) row['post_id'] as String,
    };
  }

  /// public_profiles hides phone numbers and emails.
  Future<Map<String, String>> _fetchNames(Set<String> ids) async {
    if (ids.isEmpty) return {};
    final rows = await _client
        .from('public_profiles')
        .select('id, display_name')
        .inFilter('id', ids.toList());

    return {
      for (final row in rows)
        row['id'] as String: row['display_name'] as String,
    };
  }

  Future<Map<String, String>> _signPaths(Set<String> paths) async {
    if (paths.isEmpty) return {};
    final storage = _client.storage.from(_imageBucket);
    final urls = <String, String>{};

    await Future.wait(paths.map((path) async {
      try {
        urls[path] = await storage.createSignedUrl(path, _signedUrlSeconds);
      } catch (_) {
        // Skip this photo. The tile shows a placeholder.
      }
    }));
    return urls;
  }

  static String? _cover(Map<String, dynamic> row) {
    final images = [
      for (final raw in (row['item_images'] as List<dynamic>? ?? const []))
        raw as Map<String, dynamic>,
    ]..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));
    return images.isEmpty ? null : images.first['storage_key'] as String;
  }

  static String? _conditionLabel(Object? value) =>
      value == null ? null : ItemCondition.fromDb(value as String).label;
}

class _RawItem {
  const _RawItem({
    required this.title,
    required this.coverPath,
    required this.conditionLabel,
    required this.available,
  });

  final String title;
  final String? coverPath;
  final String? conditionLabel;

  /// True when the item is free to trade: available and not deleted.
  final bool available;
}