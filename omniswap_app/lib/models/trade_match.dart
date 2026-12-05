import 'post_listing.dart';

/// One post to show in the Matches or Find Trade list.
class TradeMatch {
  const TradeMatch({
    required this.post,
    this.cycleLength,
    this.ring,
    this.fromSearch = false,
    this.wantKey,
  });

  final PostListing post;

  /// Null for a direct trade. Otherwise the number of traders in the cycle
  /// that contains this post.
  final int? cycleLength;

  /// For a cycle: every post in the ring, starting with the signed-in user's
  /// own post. Null for a direct trade. The trade chain screen needs this to
  /// propose the cycle.
  final List<PostListing>? ring;

  /// True when the match came from Find Trade. The user chose the wanted
  /// item, so the leg that brings items into their own post is accepted by
  /// that choice, not by a wants check. Passed on to propose_cycle().
  final bool fromSearch;

  /// The normalised key of the item searched for. Set only for Find Trade
  /// cycles. propose_cycle() requires it when fromSearch is true.
  final String? wantKey;

  bool get isCycle => cycleLength != null;
}