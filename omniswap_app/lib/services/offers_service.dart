import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/item_condition.dart';
import '../models/offer_summary.dart';
import 'offer_service.dart' show OfferException;

/// Reads and updates the signed-in user's offers (sent and received).
///
/// Offer rows come from the offers table. Items come from get_offer_items(),
/// which reads the snapshots taken when each offer was made. Snapshots never
/// change, so an offer keeps showing what was offered, even after the items
/// are edited, re-photographed, traded or deleted. Live item rows are read
/// only to decide whether a pending offer can be accepted right now.
class OffersService {
  OffersService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  /// Same limit as get_offer_items() in the database.
  static const int _idsPerCall = 200;

  static const String _offerColumns =
      'id, offerer_id, target_post_id, target_owner_id, status, created_at';

  String get currentUserId {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('No signed-in user.');
    return user.id;
  }

  /// Every offer I sent or received, newest first.
  Future<List<OfferSummary>> fetchOffers() async {
    final rows = _maps(await _client
        .from('offers')
        .select(_offerColumns)
        .order('created_at', ascending: false));
    return _summarize(rows);
  }

  /// Pending and accepted offers made on one post, newest first.
  Future<List<OfferSummary>> fetchOffersForPost(String postId) async {
    final rows = _maps(await _client
        .from('offers')
        .select(_offerColumns)
        .eq('target_post_id', postId)
        .inFilter('status', ['pending', 'accepted'])
        .order('created_at', ascending: false));
    return _summarize(rows);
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
  // Mapping offer rows to summaries
  // ---------------------------------------------------------------------------

  Future<List<OfferSummary>> _summarize(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return [];
    final me = currentUserId;

    final offerIds = [for (final row in rows) row['id'] as String];
    final userIds = <String>{};
    final postIds = <String>{};
    for (final row in rows) {
      userIds.add(row['offerer_id'] == me
          ? row['target_owner_id'] as String
          : row['offerer_id'] as String);
      postIds.add(row['target_post_id'] as String);
    }

    final history = await _fetchHistory(offerIds);
    final names = await _fetchNames(userIds);

    // Items I was offered that are no longer free, for the "Accept" lock.
    final offeredItemIds = {
      for (final h in history.values)
        for (final item in h.offered) item.itemId,
    };
    final unavailable = await _fetchUnavailableItems(offeredItemIds);
    final lockedPosts = await _fetchPostsWithLockedItems(postIds);

    final coverPaths = {
      for (final h in history.values)
        for (final item in [...h.offered, ...h.postItems])
          if (item.coverPath != null) item.coverPath!,
    };
    final urls = await _signPaths(coverPaths);

    OfferEntry entry(_HistoryItem item) => OfferEntry(
      title: item.title,
      url: item.coverPath == null ? null : urls[item.coverPath],
      conditionLabel: item.conditionLabel,
    );

    final summaries = <OfferSummary>[];
    for (final row in rows) {
      final id = row['id'] as String;
      final isSent = row['offerer_id'] == me;
      final otherId = isSent
          ? row['target_owner_id'] as String
          : row['offerer_id'] as String;
      final postId = row['target_post_id'] as String;
      final status = OfferStatus.fromDb(row['status'] as String);
      final h = history[id] ?? _OfferHistory.empty;

      // A pending offer is blocked while one of its items is in a trade, or
      // the post it was made to holds an item in a trade. Same rule as
      // accept_offer, so the Accept button can be disabled.
      final isBlocked = status == OfferStatus.pending &&
          (h.offered.any((item) => unavailable.contains(item.itemId)) ||
              lockedPosts.contains(postId));

      summaries.add(OfferSummary(
        id: id,
        postId: postId,
        status: status,
        createdAt: DateTime.parse(row['created_at'] as String),
        isSent: isSent,
        otherUserId: otherId,
        otherName: names[otherId] ?? 'Unknown user',
        offered: [for (final item in h.offered) entry(item)],
        postItems: [for (final item in h.postItems) entry(item)],
        isBlocked: isBlocked,
      ));
    }
    return summaries;
  }

  /// The items of each offer, from its snapshots. An offer missing from the
  /// result has no recorded items (never happens for a real offer).
  Future<Map<String, _OfferHistory>> _fetchHistory(List<String> offerIds) async {
    final result = <String, _OfferHistory>{};

    for (var start = 0; start < offerIds.length; start += _idsPerCall) {
      final end = start + _idsPerCall < offerIds.length
          ? start + _idsPerCall
          : offerIds.length;
      final raw = await _client.rpc(
        'get_offer_items',
        params: {'p_offer_ids': offerIds.sublist(start, end)},
      );
      for (final row in _maps(raw)) {
        result[row['offer_id'] as String] = _OfferHistory(
          offered: _items(row['offered']),
          postItems: _items(row['post_items']),
        );
      }
    }
    return result;
  }

  /// Items in this set that are in a trade or deleted right now.
  Future<Set<String>> _fetchUnavailableItems(Set<String> ids) async {
    if (ids.isEmpty) return {};
    final rows = await _client
        .from('items')
        .select('id, status, deleted_at')
        .inFilter('id', ids.toList());

    return {
      for (final row in _maps(rows))
        if (row['status'] != 'available' || row['deleted_at'] != null)
          row['id'] as String,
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
      for (final row in _maps(rows))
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
      for (final row in _maps(rows))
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
}

/// The two sides of one offer, from its snapshots.
class _OfferHistory {
  const _OfferHistory({required this.offered, required this.postItems});

  static const _OfferHistory empty =
  _OfferHistory(offered: [], postItems: []);

  final List<_HistoryItem> offered;
  final List<_HistoryItem> postItems;
}

/// One item of an offer, read from its snapshot.
class _HistoryItem {
  const _HistoryItem({
    required this.itemId,
    required this.title,
    required this.conditionLabel,
    required this.coverPath,
  });

  /// The live item it was taken from. Used only for the availability check.
  final String itemId;
  final String title;
  final String? conditionLabel;

  /// The first stored photo, or null when the snapshot has none.
  final String? coverPath;
}

List<_HistoryItem> _items(Object? value) {
  final items = [
    for (final raw in _maps(value))
      _HistoryItem(
        itemId: raw['item_id'] as String,
        title: raw['title'] as String,
        conditionLabel:
        ItemCondition.fromDb(raw['condition'] as String).label,
        coverPath: _firstKey(raw['photo_keys']),
      ),
  ];
  items.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  return items;
}

String? _firstKey(Object? value) {
  final keys = _strings(value);
  return keys.isEmpty ? null : keys.first;
}

List<Map<String, dynamic>> _maps(Object? value) => [
  for (final e in (value as List<dynamic>? ?? const <dynamic>[]))
    e as Map<String, dynamic>,
];

List<String> _strings(Object? value) => [
  for (final e in (value as List<dynamic>? ?? const <dynamic>[])) e as String,
];