// lib/services/browse_service.dart
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/browse_filters.dart';
import '../models/post_listing.dart';
import 'photo_urls.dart';
import 'trade_service.dart' show normalizeModelKey;

/// One page of browse results, plus what the screen needs to load the next one.
class BrowsePage {
  const BrowsePage({
    required this.posts,
    required this.urlByPath,
    required this.hasMore,
    required this.nextOffset,
  });

  static const BrowsePage empty = BrowsePage(
    posts: [],
    urlByPath: {},
    hasMore: false,
    nextOffset: 0,
  );

  final List<PostListing> posts;

  /// Signed URL for each cover photo path. Missing paths show a placeholder.
  final Map<String, String> urlByPath;

  /// True when another page exists after this one.
  final bool hasMore;

  /// Offset to pass to the next fetchPage call.
  final int nextOffset;
}

/// Reads browse pages through browse_post_ids() (Paging.txt). The database
/// filters and orders the ids, so search covers every post, not only the
/// ones already on screen. The function also hides the signed-in user's own
/// posts and posts with no items.
class BrowseService {
  BrowseService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  static const int pageSize = 20;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  static const String _select = 'id, owner_id, accepts_outside_wants, '
      'items(id, title, model_name, model_key, item_condition, status, '
      'item_images(position, storage_key)), '
      'wants(group_id, model_name, model_key)';

  final SupabaseClient _client;

  /// One page of active posts from other users, starting at [offset].
  Future<BrowsePage> fetchPage({
    String search = '',
    bool newestFirst = true,
    int offset = 0,
    int limit = pageSize,
  }) async {
    final me = _client.auth.currentUser?.id;
    if (me == null) return BrowsePage.empty;

    // One extra id tells us whether another page exists.
    final ids = await _pageIds(
      search: search,
      newestFirst: newestFirst,
      offset: offset,
      limit: limit + 1,
    );
    final hasMore = ids.length > limit;
    final pageIds = hasMore ? ids.sublist(0, limit) : ids;

    if (pageIds.isEmpty) {
      return BrowsePage(
        posts: const [],
        urlByPath: const {},
        hasMore: false,
        nextOffset: offset,
      );
    }

    final posts = await _loadPosts(pageIds);
    final urls = await _signPaths({
      for (final post in posts)
        for (final item in post.items)
          if (item.photos.isNotEmpty) item.photos.first,
    });

    return BrowsePage(
      posts: posts,
      urlByPath: urls,
      hasMore: hasMore,
      nextOffset: offset + pageIds.length,
    );
  }

  /// The signed-in user's items that can be offered right now: available,
  /// not deleted, and not in a trade. Read on its own so it stays light.
  Future<MyStock> fetchMyStock() async {
    final me = _client.auth.currentUser?.id;
    if (me == null) return MyStock.empty;

    final rows = await _client
        .from('items')
        .select('id, title')
        .eq('owner_id', me)
        .eq('status', 'available')
        .isFilter('deleted_at', null);

    final items = <StockItem>[];
    for (final raw in rows as List) {
      final row = raw as Map<String, dynamic>;
      final title = row['title'] as String;
      items.add(StockItem(
        id: row['id'] as String,
        title: title,
        key: normalizeModelKey(title),
      ));
    }
    return MyStock(items);
  }

  /// Post ids for one page, in the order the database returns them.
  Future<List<String>> _pageIds({
    required String search,
    required bool newestFirst,
    required int offset,
    required int limit,
  }) async {
    final raw = await _client.rpc('browse_post_ids', params: {
      'p_search': search.trim(),
      'p_newest': newestFirst,
      'p_limit': limit,
      'p_offset': offset,
    });

    return [
      for (final row in (raw as List<dynamic>? ?? const <dynamic>[]))
        _idOf(row),
    ];
  }

  /// The function returns plain uuids. A table-shaped result is also accepted.
  static String _idOf(Object? row) {
    if (row is Map) return row.values.first as String;
    return row as String;
  }

  /// Loads the full post rows for these ids. The filter on status matches the
  /// database rule, and it covers a post removed after the id list was read.
  Future<List<PostListing>> _loadPosts(List<String> ids) async {
    final rows = await _client
        .from('posts')
        .select(_select)
        .inFilter('id', ids)
        .eq('status', 'active');

    final byId = <String, PostListing>{};
    for (final row in rows as List) {
      final post = PostListing.fromRow(row as Map<String, dynamic>);
      if (post.items.isNotEmpty) byId[post.postId] = post;
    }

    // Keep the order the database gave.
    return [
      for (final id in ids)
        if (byId[id] != null) byId[id]!,
    ];
  }

  /// Creates a signed URL for each private photo path. Paths that fail are
  /// left out, and the card shows a placeholder.
  Future<Map<String, String>> _signPaths(Set<String> paths) =>
      PhotoUrls.instance.signAll(paths);
}