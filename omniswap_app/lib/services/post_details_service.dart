import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/item_condition.dart';
import '../models/post_details.dart';
import '../models/post_listing.dart';
import 'photo_urls.dart';

class PostDetailsService {
  PostDetailsService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  // `wants` carries group_id so single wants and bundles can be told apart.
  static const String _postSelect = 'id, owner_id, accepts_outside_wants, '
      'items(id, title, description, item_condition, manufacture_year, status, '
      'item_images(position, storage_key)), '
      'wants(group_id, model_name, model_key)';

  static const String _itemSelect =
      'id, title, description, item_condition, manufacture_year, status, '
      'item_images(position, storage_key)';

  static const String _ownerSelect =
      'display_name, avatar_url, rating, country, area, city';

  String? get currentUserId => _client.auth.currentUser?.id;

  /// Loads one active post with all its items, photos, wanted entries and
  /// owner. Returns null if the post does not exist or is no longer active.
  ///
  /// An id starting with [PostListing.inventoryLegPrefix] is one of the
  /// signed-in user's own unposted items, used as a trade leg. It is loaded
  /// from inventory instead.
  Future<PostDetails?> fetchPost(String postId) async {
    if (postId.startsWith(PostListing.inventoryLegPrefix)) {
      return _fetchInventoryLeg(
        postId.substring(PostListing.inventoryLegPrefix.length),
      );
    }

    final row = await _client
        .from('posts')
        .select(_postSelect)
        .eq('id', postId)
        .eq('status', 'active')
        .maybeSingle();
    if (row == null) return null;

    // Same rule as the rest of the app: items sorted by title.
    final rawItems = _maps(row['items'])
      ..sort((a, b) => _lower(a['title']).compareTo(_lower(b['title'])));
    if (rawItems.isEmpty) return null;

    final ownerId = row['owner_id'] as String;
    final isOwner = ownerId == currentUserId;

    // Start the photo, owner and contact requests together. All photos are
    // signed in one batch. The owner does not need their own contact number.
    final urlFuture = PhotoUrls.instance.signAll(_photoPaths(rawItems));
    final ownerFuture = _fetchOwner(ownerId);
    final phoneFuture =
    isOwner ? Future<String?>.value(null) : _fetchContact(postId);

    final urls = await urlFuture;
    final owner = await ownerFuture;
    final phone = await phoneFuture;

    // Single wants and bundles, sorted by label.
    final bundles = WantBundle.fromRows(_maps(row['wants']));

    return PostDetails(
      postId: row['id'] as String,
      ownerId: ownerId,
      owner: _toOwner(owner, phone),
      acceptsOutsideWants: row['accepts_outside_wants'] as bool,
      items: [for (final raw in rawItems) _toItem(raw, urls)],
      wants: [for (final bundle in bundles) bundle.label],
      wantGroups: [for (final bundle in bundles) bundle.names],
    );
  }

  /// One unposted inventory item of the signed-in user, shown as a trade leg.
  /// It has no wants, and it has no contact number because it is the user's own.
  Future<PostDetails?> _fetchInventoryLeg(String itemId) async {
    final me = currentUserId;
    if (me == null) return null;

    final row = await _client
        .from('items')
        .select(_itemSelect)
        .eq('id', itemId)
        .eq('owner_id', me)
        .isFilter('post_id', null)
        .eq('status', 'available')
        .isFilter('deleted_at', null)
        .maybeSingle();
    if (row == null) return null;

    final urlFuture = PhotoUrls.instance.signAll(_photoPaths([row]));
    final owner = await _fetchOwner(me);
    final urls = await urlFuture;

    return PostDetails(
      postId: '${PostListing.inventoryLegPrefix}$itemId',
      ownerId: me,
      owner: _toOwner(owner, null),
      acceptsOutsideWants: false,
      items: [_toItem(row, urls)],
      wants: const [],
      wantGroups: const [],
    );
  }

  /// The public profile of the post owner. Never includes a phone number.
  Future<Map<String, dynamic>> _fetchOwner(String ownerId) async {
    return _client
        .from('public_profiles')
        .select(_ownerSelect)
        .eq('id', ownerId)
        .single();
  }

  /// The owner's WhatsApp number, or null when it is not available. A failure
  /// here must not hide the post, so errors become null.
  Future<String?> _fetchContact(String postId) async {
    try {
      final number = await _client.rpc(
        'get_post_contact',
        params: {'p_post_id': postId},
      );
      return number is String && number.isNotEmpty ? number : null;
    } catch (_) {
      return null;
    }
  }

  PostOwner _toOwner(Map<String, dynamic> row, String? phone) => PostOwner(
    name: row['display_name'] as String,
    avatarUrl: row['avatar_url'] as String?,
    rating: (row['rating'] as num).toDouble(),
    // Deleted accounts show no location, so these can be null.
    country: (row['country'] as String?) ?? '',
    area: (row['area'] as String?) ?? '',
    city: (row['city'] as String?) ?? '',
    phone: phone,
  );

  /// Every storage path of the photos in these item rows.
  static List<String> _photoPaths(List<Map<String, dynamic>> items) => [
    for (final item in items)
      for (final image in _maps(item['item_images']))
        image['storage_key'] as String,
  ];

  PostDetailItem _toItem(Map<String, dynamic> raw, Map<String, String> urls) {
    final images = _maps(raw['item_images'])
      ..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));

    final photoUrls = <String>[];
    for (final image in images) {
      final url = urls[image['storage_key'] as String];
      if (url != null) photoUrls.add(url);
    }

    return PostDetailItem(
      id: raw['id'] as String,
      title: raw['title'] as String,
      description: raw['description'] as String,
      condition: ItemCondition.fromDb(raw['item_condition'] as String),
      manufactureYear: raw['manufacture_year'] as int?,
      status: (raw['status'] as String?) ?? 'available',
      photoUrls: photoUrls,
    );
  }
}

List<Map<String, dynamic>> _maps(Object? value) => [
  for (final e in (value as List<dynamic>? ?? const <dynamic>[]))
    e as Map<String, dynamic>,
];

String _lower(Object? value) => (value as String).toLowerCase();