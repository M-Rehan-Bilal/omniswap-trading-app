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

/// One pending offer on a post, as shown on the product page.
class PostOffer {
  const PostOffer({
    required this.id,
    required this.offererId,
    required this.createdAt,
    required this.isMine,
    required this.offerer,
    required this.items,
  });

  final String id;
  final String offererId;
  final DateTime createdAt;

  /// True if the signed-in user made this offer.
  final bool isMine;

  final PostOfferer offerer;

  /// The items the offerer gives, with photos.
  final List<PostDetailItem> items;

  int get itemCount => items.length;

  String get itemsLabel => items.map((i) => i.title).join(' + ');

  /// Converts this offer for OfferDetailsScreen, which accepts, declines
  /// or cancels it. Only the owner and the offerer may open that screen.
  OfferSummary toSummary({required PostDetails post}) {
    return OfferSummary(
      id: id,
      postId: post.postId,
      status: OfferStatus.pending,
      createdAt: createdAt,
      isSent: isMine,
      otherUserId: isMine ? post.ownerId : offererId,
      otherName: isMine ? post.owner.name : offerer.name,
      offered: [for (final item in items) _entryOf(item)],
      postItems: [for (final item in post.items) _entryOf(item)],
    );
  }

  static OfferEntry _entryOf(PostDetailItem item) => OfferEntry(
    title: item.title,
    url: item.coverUrl,
    conditionLabel: item.condition.label,
  );
}