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
    this.isHeld = false,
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

  /// True while a pending offer or a proposed trade holds this item. The
  /// other trader agreed to what they saw, so the content is frozen.
  final bool isHeld;

  bool get inTrade => status == 'in_trade';
  bool get isPosted => postId != null;

  /// One item can be in one post, and only while it is not in a trade.
  bool get canPost => !isPosted && !inTrade;

  /// An item can be offered to any post, unless a trade holds it.
  bool get canOffer => !inTrade;

  /// Editing needs the item unposted, not in a trade, and not held by an
  /// offer or proposal. Matches the RLS policy and the database trigger.
  bool get canEdit => !isPosted && !inTrade && !isHeld;

  /// Deleting is allowed for a posted or held item, but not for one in a trade.
  bool get canDelete => !inTrade;

  /// Why editing is off, or null when the item can be edited.
  String? get editLockReason {
    if (inTrade) {
      return 'This item is in a trade right now, so it cannot be edited.';
    }
    if (isPosted) return 'Remove the item from its post to edit it.';
    if (isHeld) {
      return 'This item is in a pending offer or a proposed trade. '
          'You can edit it once that offer or trade ends.';
    }
    return null;
  }

  String get stateLabel {
    if (inTrade) return 'In a trade';
    if (isPosted) return 'In a post';
    if (isHeld) return 'In an offer';
    return 'Not posted yet';
  }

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
        bool isHeld = false,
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
      isHeld: isHeld,
    );
  }
}