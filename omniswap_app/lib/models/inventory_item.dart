import 'item_condition.dart';

class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.title,
    required this.description,
    required this.condition,
    required this.manufactureYear,
    required this.postId,
    required this.status,
    required this.tradeId,
    required this.photoPaths,
    required this.urlByPath,
  });

  final String id;
  final String title;
  final String description;
  final ItemCondition condition;
  final int? manufactureYear;

  /// The post this item is in, or null.
  final String? postId;

  /// available or in_trade. Traded items are not shown in inventory.
  final String status;

  /// The trade that has started and holds this item, or null.
  final String? tradeId;

  /// Storage paths in display order. The first one is the cover.
  final List<String> photoPaths;

  /// Signed URL for each path that could be signed.
  final Map<String, String> urlByPath;

  bool get inTrade => status == 'in_trade';
  bool get isPosted => postId != null;

  /// One item can be in one post, and only while it is not in a trade.
  bool get canPost => !isPosted && !inTrade;

  /// An item can be offered to any post, unless a trade holds it.
  bool get canOffer => !inTrade;

  /// Editing needs the item unposted and not in a trade.
  bool get canEdit => !isPosted && !inTrade;

  /// Deleting is allowed for a posted item, but not for one in a trade.
  bool get canDelete => !inTrade;

  String get stateLabel => inTrade
      ? 'In a trade'
      : isPosted
      ? 'In a post'
      : 'Not posted yet';

  String? get coverUrl =>
      photoPaths.isEmpty ? null : urlByPath[photoPaths.first];

  /// Storage paths for one item row from Supabase, sorted by position.
  static List<String> photoPathsFrom(Map<String, dynamic> row) {
    final images = [
      for (final image in (row['item_images'] as List<dynamic>? ?? const []))
        image as Map<String, dynamic>,
    ]..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));

    return [for (final image in images) image['storage_key'] as String];
  }

  factory InventoryItem.fromRow(
      Map<String, dynamic> row,
      Map<String, String> urlByPath, {
        String? tradeId,
      }) {
    return InventoryItem(
      id: row['id'] as String,
      title: row['title'] as String,
      description: row['description'] as String,
      condition: ItemCondition.fromDb(row['item_condition'] as String),
      manufactureYear: row['manufacture_year'] as int?,
      postId: row['post_id'] as String?,
      status: row['status'] as String? ?? 'available',
      tradeId: tradeId,
      photoPaths: photoPathsFrom(row),
      urlByPath: urlByPath,
    );
  }
}