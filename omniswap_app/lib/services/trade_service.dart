import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/post_listing.dart';

/// Mirrors the database's model_key expression:
/// regexp_replace(lower(model_name), '[^a-z0-9]', '', 'g')
String normalizeModelKey(String input) =>
    input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// One item that people are asking for, with how many posts want it.
class TrendingWant {
  const TrendingWant({required this.label, required this.posts});

  final String label;
  final int posts;

  factory TrendingWant.fromJson(Map<String, dynamic> json) {
    return TrendingWant(
      label: json['label'] as String,
      posts: _int(json['posts']),
    );
  }
}

/// Counts and trends for the Home screen, from get_home_summary().
class HomeSummary {
  const HomeSummary({
    required this.rating,
    required this.memberSince,
    required this.completedTrades,
    required this.activeTrades,
    required this.lastTradeAt,
    required this.itemsAvailable,
    required this.itemsInDemand,
    required this.activePosts,
    required this.pendingReceived,
    required this.newPosts24h,
    required this.postsInCity,
    required this.tradersInCity,
    required this.trending,
  });

  final double rating;
  final DateTime? memberSince;
  final int completedTrades;
  final int activeTrades;
  final DateTime? lastTradeAt;
  final int itemsAvailable;

  /// My available items that other people's active posts want.
  final int itemsInDemand;
  final int activePosts;

  /// Offers made to me that are waiting for my answer.
  final int pendingReceived;

  final int newPosts24h;
  final int postsInCity;
  final int tradersInCity;
  final List<TrendingWant> trending;

  factory HomeSummary.fromJson(Map<String, dynamic> json) {
    final trendingRows = json['trending_wants'] as List<dynamic>? ?? const [];

    return HomeSummary(
      rating: (json['rating'] as num?)?.toDouble() ?? 3.0,
      memberSince: _date(json['member_since']),
      completedTrades: _int(json['completed_trades']),
      activeTrades: _int(json['active_trades']),
      lastTradeAt: _date(json['last_trade_at']),
      itemsAvailable: _int(json['items_available']),
      itemsInDemand: _int(json['items_in_demand']),
      activePosts: _int(json['active_posts']),
      pendingReceived: _int(json['pending_received']),
      newPosts24h: _int(json['new_posts_24h']),
      postsInCity: _int(json['posts_in_city']),
      tradersInCity: _int(json['traders_in_city']),
      trending: [
        for (final row in trendingRows)
          TrendingWant.fromJson(row as Map<String, dynamic>),
      ],
    );
  }
}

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

  /// Counts and trends for the Home screen. One call to the database.
  Future<HomeSummary> fetchHomeSummary() async {
    final raw = await _client.rpc('get_home_summary');
    return HomeSummary.fromJson(Map<String, dynamic>.from(raw as Map));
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

int _int(Object? value) => (value as num?)?.toInt() ?? 0;

DateTime? _date(Object? value) =>
    value == null ? null : DateTime.parse(value as String);