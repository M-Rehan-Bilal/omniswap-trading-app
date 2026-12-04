import 'post_listing.dart';

/// One post to show in the Matches or Find Trade list.
class TradeMatch {
  const TradeMatch({required this.post, this.cycleLength});

  final PostListing post;

  /// Null for a direct trade. Otherwise the number of traders in the cycle
  /// that contains this post.
  final int? cycleLength;

  bool get isCycle => cycleLength != null;
}