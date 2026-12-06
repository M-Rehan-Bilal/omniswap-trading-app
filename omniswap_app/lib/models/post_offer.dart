import 'offer_summary.dart';
import 'post_details.dart';

/// The public side of the person who made an offer. No contact details.
class PostOfferer {
  const PostOfferer({
    required this.name,
    required this.avatarUrl,
    required this.rating,
  });

  final String name;
  final String? avatarUrl;

  /// Null when the rating is not available.
  final double? rating;
}

/// One offer on a post, as shown on the product page. It is either pending,
/// or accepted while its trade is in progress.
class PostOffer {
  const PostOffer({
    required this.id,
    required this.offererId,
    required this.createdAt,
    required this.isMine,
    required this.offerer,
    required this.items,
    this.status = OfferStatus.pending,
    this.isBlocked = false,
  });

  final String id;
  final String offererId;
  final DateTime createdAt;

  /// True if the signed-in user made this offer.
  final bool isMine;

  final PostOfferer offerer;

  /// The items the offerer gives, with photos.
  final List<PostDetailItem> items;

  /// pending, or accepted (its trade is in progress).
  final OfferStatus status;

  /// True for a pending offer that cannot be accepted yet, because one of its
  /// items, or an item in the post, is in a trade.
  final bool isBlocked;

  /// True while the offer can still be accepted, declined or cancelled.
  bool get isPending => status == OfferStatus.pending;

  /// True when the owner can accept this offer right now.
  bool get canAccept => isPending && !isBlocked;

  int get itemCount => items.length;

  String get itemsLabel => items.map((i) => i.title).join(' + ');

  /// Converts this offer for OfferDetailsScreen, which accepts, declines
  /// or cancels it. Only the owner and the offerer may open that screen.
  OfferSummary toSummary({required PostDetails post}) {
    return OfferSummary(
      id: id,
      postId: post.postId,
      status: status,
      createdAt: createdAt,
      isSent: isMine,
      otherUserId: isMine ? post.ownerId : offererId,
      otherName: isMine ? post.owner.name : offerer.name,
      offered: [for (final item in items) _entryOf(item)],
      postItems: [for (final item in post.items) _entryOf(item)],
      isBlocked: isBlocked,
    );
  }

  static OfferEntry _entryOf(PostDetailItem item) => OfferEntry(
    title: item.title,
    url: item.coverUrl,
    conditionLabel: item.condition.label,
  );
}