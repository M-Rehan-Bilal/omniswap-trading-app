import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/post_listing.dart';

/// Mirrors the database's model_key expression:
/// regexp_replace(lower(model_name), '[^a-z0-9]', '', 'g')
String normalizeModelKey(String input) =>
    input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

class TradeService {
  TradeService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _imageBucket = 'item-images';
  static const int _signedUrlSeconds = 60 * 60;

  /// Most other users' posts loaded for matching. Cycles are only found
  /// among the posts that were loaded.
  static const int otherPostsLimit = 1000;

  // item_images is embedded so each post can report its cover photo path.
  static const String _postSelect = 'id, owner_id, accepts_outside_wants, '
      'items(id, title, model_name, model_key, item_condition, status, '
      'item_images(position, storage_key)), '
      'wants(group_id, model_name, model_key)';

  String get currentUserId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('No signed-in user.');
    }
    return user.id;
  }

  /// The current user's active posts, newest first.
  Future<List<PostListing>> fetchMyActivePosts() async {
    final rows = await _client
        .from('posts')
        .select(_postSelect)
        .eq('owner_id', currentUserId)
        .eq('status', 'active')
        .order('created_at', ascending: false);

    return [
      for (final row in rows) PostListing.fromRow(row as Map<String, dynamic>),
    ];
  }

  /// Active posts from other users, newest first, up to [otherPostsLimit].
  /// Row level security already allows every signed-in user to read these
  /// posts, their items and their wants.
  Future<List<PostListing>> fetchOtherActivePosts() async {
    final rows = await _client
        .from('posts')
        .select(_postSelect)
        .eq('status', 'active')
        .neq('owner_id', currentUserId)
        .order('created_at', ascending: false)
        .limit(otherPostsLimit);

    return [
      for (final row in rows as List)
        PostListing.fromRow(row as Map<String, dynamic>),
    ].where((post) => post.items.isNotEmpty).toList();
  }

  /// Signs each private photo path. Paths that fail are left out, and the
  /// card keeps its placeholder.
  Future<Map<String, String>> signPaths(Set<String> paths) async {
    if (paths.isEmpty) return {};

    final storage = _client.storage.from(_imageBucket);
    final urls = <String, String>{};

    await Future.wait(paths.map((path) async {
      try {
        urls[path] = await storage.createSignedUrl(path, _signedUrlSeconds);
      } catch (_) {
        // Skip this photo.
      }
    }));

    return urls;
  }
}