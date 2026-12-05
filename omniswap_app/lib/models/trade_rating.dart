import 'package:flutter/material.dart';

/// One quick feedback option. [key] is stored in the database, so it must
/// match the list in rate_trade_partner().
class RatingTag {
  const RatingTag({
    required this.key,
    required this.label,
    required this.icon,
    required this.positive,
  });

  final String key;
  final String label;
  final IconData icon;

  /// Positive tags use the primary colour. Negative tags use the error colour.
  final bool positive;
}

/// The feedback options a rater can pick. Keep in sync with the database.
const List<RatingTag> kRatingTags = [
  RatingTag(
    key: 'as_described',
    label: 'As described',
    icon: Icons.verified_outlined,
    positive: true,
  ),
  RatingTag(
    key: 'good_condition',
    label: 'Good condition',
    icon: Icons.auto_awesome_outlined,
    positive: true,
  ),
  RatingTag(
    key: 'punctual',
    label: 'On time',
    icon: Icons.schedule_rounded,
    positive: true,
  ),
  RatingTag(
    key: 'friendly',
    label: 'Friendly',
    icon: Icons.emoji_emotions_outlined,
    positive: true,
  ),
  RatingTag(
    key: 'not_as_described',
    label: 'Not as described',
    icon: Icons.report_outlined,
    positive: false,
  ),
  RatingTag(
    key: 'no_show',
    label: 'Did not show up',
    icon: Icons.person_off_outlined,
    positive: false,
  ),
];

/// Words for 1 to 5 stars. Index 0 is one star.
const List<String> kStarLabels = [
  'Terrible',
  'Poor',
  'Okay',
  'Good',
  'Excellent',
];

/// The tag for a stored key, or null if the key is unknown.
RatingTag? ratingTagByKey(String key) {
  for (final tag in kRatingTags) {
    if (tag.key == key) return tag;
  }
  return null;
}

/// The trader who gave the signed-in user items in one trade.
class RatingPartner {
  const RatingPartner({
    required this.userId,
    required this.name,
    required this.avatarUrl,
    required this.rating,
  });

  final String userId;
  final String name;
  final String? avatarUrl;

  /// Community average. Null when it is not available.
  final double? rating;

  factory RatingPartner.fromJson(Map<String, dynamic> json) {
    return RatingPartner(
      userId: json['user_id'] as String,
      name: (json['name'] as String?) ?? 'Trader',
      avatarUrl: json['avatar_url'] as String?,
      rating: (json['rating'] as num?)?.toDouble(),
    );
  }
}

/// What the rating screen and the trade page need for one trade.
///
/// [reason] is one of:
///   open           the prompt can be answered now (rate or close)
///   rated          a rating was already saved
///   closed         the user closed the prompt, so it cannot be rated
///   window_closed  the trade ended more than a day ago, undecided
///   not_eligible   the trade cannot be rated (declined, changed mind, etc.)
class TradeRatingState {
  const TradeRatingState({
    required this.applicable,
    required this.status,
    required this.cancelReason,
    required this.reason,
    required this.giver,
    required this.myStars,
    required this.myTags,
  });

  /// False when the signed-in user receives nothing in this trade.
  final bool applicable;

  /// The trade status: completed, cancelled, and so on.
  final String status;

  /// Stored cancel reason, or null when the trade was not cancelled.
  final String? cancelReason;

  final String? reason;

  /// The person who gives the signed-in user items.
  final RatingPartner? giver;

  /// The saved rating, or null if not rated.
  final int? myStars;

  final List<String> myTags;

  /// True only while the prompt can still be answered.
  bool get canRate => reason == 'open';

  bool get rated => myStars != null;

  factory TradeRatingState.fromJson(Map<String, dynamic> json) {
    final giverJson = json['giver'] as Map<String, dynamic>?;

    return TradeRatingState(
      applicable: json['applicable'] as bool? ?? false,
      status: (json['status'] as String?) ?? '',
      cancelReason: json['cancel_reason'] as String?,
      reason: json['reason'] as String?,
      giver: giverJson == null ? null : RatingPartner.fromJson(giverJson),
      myStars: (json['my_stars'] as num?)?.toInt(),
      myTags: [
        for (final tag in (json['my_tags'] as List<dynamic>? ?? const []))
          tag as String,
      ],
    );
  }
}