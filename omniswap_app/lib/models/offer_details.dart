import 'post_details.dart';

/// The public profile of the other person in an offer.
/// Comes from public_profiles, which never includes phone numbers.
class OfferPerson {
  const OfferPerson({
    required this.name,
    required this.avatarUrl,
    required this.rating,
    required this.area,
    required this.city,
  });

  final String name;
  final String? avatarUrl;

  /// Null when the rating could not be loaded.
  final double? rating;
  final String area;
  final String city;

  /// "DHA Phase 5, Lahore". Empty parts are skipped.
  String get location => [area, city].where((s) => s.isNotEmpty).join(', ');
}

/// Everything the offer details screen shows.
class OfferDetails {
  const OfferDetails({
    required this.offerId,
    required this.postId,
    required this.isFromMe,
    required this.counterparty,
    required this.whatsappNumber,
    required this.offeredItems,
    required this.postItems,
  });

  final String offerId;
  final String postId;

  /// True if I made this offer. False if it was made to me.
  final bool isFromMe;

  /// The other person: the post owner if I sent the offer, otherwise the offerer.
  final OfferPerson counterparty;

  /// WhatsApp number in international format. Null when contact is not
  /// available for this offer (closed offer, or no active trade).
  final String? whatsappNumber;

  /// What the offerer gives, with full details and photos.
  final List<PostDetailItem> offeredItems;

  /// The items in the target post (what the post owner gives), with full details.
  final List<PostDetailItem> postItems;

  bool get hasContact => whatsappNumber != null;
}