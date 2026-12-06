import '../config/app_limits.dart';
import '../models/post_listing.dart';
import '../models/trade_match.dart';

/// Shortest cycle that is not a direct trade. Two posts that want each
/// other are a direct trade, and direct matching already covers them.
/// The database (propose_cycle) allows 3 to 5 posts.
const int kMinCycleLength = 3;

/// One cycle of posts that can trade in turn.
///
/// The items of posts[i] go to the owner of posts[i + 1], and the items of
/// the last post go back to the first.
class TradeCycle {
  const TradeCycle(this.posts);

  final List<PostListing> posts;

  /// Number of traders (and posts) in the cycle.
  int get length => posts.length;
}

/// Finds direct trades and trade cycles among active posts.
///
/// Only posted items take part. Wants exist only on posts, and a cycle
/// member must receive something, so unposted inventory cannot be used.
///
/// Leg rule: a leg A -> B means A's whole post goes to B's owner. B must
/// accept every item of A, the same rule create_offer applies:
///   - B accepts outside wants, or
///   - every item of A is on one of B's wanted entries, and at least one
///     wanted entry of B is fully covered by A's items.
/// A bundle counts only when every one of its items is present.
///
/// The search is bounded by [maxCycles] results and [maxWork] steps, so a
/// dense set of posts cannot freeze the app.
class TradeCycleFinder {
  TradeCycleFinder({
    required this.posts,
    required this.userId,
    this.maxCycles = 100,
    this.maxWork = 200000,
  });

  /// Every active post the search may use, including the user's own.
  final List<PostListing> posts;

  /// The signed-in user. Their posts never count as other traders.
  final String userId;

  final int maxCycles;
  final int maxWork;

  /// Remembers leg results, keyed by "giver>receiver".
  final Map<String, bool> _legMemo = {};

  /// Steps taken by the current search.
  int _work = 0;

  // ---------------------------------------------------------------------------
  // Matches for you
  // ---------------------------------------------------------------------------

  /// Direct matches and cycles for one of the user's posts.
  ///
  /// Direct: another post that accepts all of [start]'s items. The user
  /// chooses the post when making the offer, so the return side is not
  /// checked here.
  /// Cycle: another post on a cycle through [start] where every leg is
  /// valid, including the leg that brings items back to [start].
  List<TradeMatch> matchesFor(PostListing start) {
    if (start.hasLockedItem) return const [];
    final direct = [
      for (final post in posts)
        if (post.ownerId != userId && _accepts(post, start.itemKeys))
          TradeMatch(post: post),
    ];

    final cycles = [
      for (final cycle in _search(start, (last) => _canReceive(start, last)))
        for (final post in cycle.posts.skip(1))
          TradeMatch(
            post: post,
            cycleLength: cycle.length,
            ring: cycle.posts,
          ),
    ];

    return mergeTradeMatches([...direct, ...cycles]);
  }

  // ---------------------------------------------------------------------------
  // Find Trade
  // ---------------------------------------------------------------------------

  /// Direct trades and cycles that give the user an item matching [wantKey]
  /// (a normalised model key) in exchange for [start]'s post.
  ///
  /// Direct: another post holds a matching item and accepts all of
  /// [start]'s items.
  /// Cycle: start -> X1 -> ... -> Y -> start, where Y holds a matching item.
  /// Every leg except the last (Y -> start) must be valid. The last leg is
  /// not checked, because the user is searching for that item and so accepts
  /// it. Those cycles are marked fromSearch, and propose_cycle skips the same
  /// leg when p_search_closing is true.
  List<TradeMatch> searchFor(PostListing start, String wantKey) {
    if (wantKey.isEmpty || start.hasLockedItem) return const [];

    final direct = [
      for (final post in posts)
        if (post.ownerId != userId &&
            _holds(post, wantKey) &&
            _accepts(post, start.itemKeys))
          TradeMatch(post: post),
    ];

    final cycles = [
      for (final cycle in _search(start, (last) => _holds(last, wantKey)))
        TradeMatch(
          post: cycle.posts.last,
          cycleLength: cycle.length,
          ring: cycle.posts,
          fromSearch: true,
          wantKey: wantKey,
        ),
    ];

    return mergeTradeMatches([...direct, ...cycles]);
  }

  // ---------------------------------------------------------------------------
  // Search
  // ---------------------------------------------------------------------------

  /// Depth-first search for simple cycles that start and end at [start].
  ///
  /// [closes] decides whether the path can end at its last post. Each leg
  /// is checked when the path is extended, so the first leg out of [start]
  /// is always valid.
  List<TradeCycle> _search(
      PostListing start,
      bool Function(PostListing last) closes,
      ) {
    final found = <TradeCycle>[];
    final path = <PostListing>[start];
    final owners = <String>{start.ownerId};
    _work = 0;

    void extend() {
      final last = path.last;
      if (path.length >= kMinCycleLength && closes(last)) {
        found.add(TradeCycle(List.unmodifiable(path)));
      }
      if (path.length >= kMaxCycleLength) return;

      for (final next in posts) {
        if (found.length >= maxCycles || _work >= maxWork) return;
        _work++;

        // Each owner appears at most once. This also excludes start's owner.
        if (owners.contains(next.ownerId)) continue;
        // A post with an item in a trade cannot join a new cycle.
        if (next.hasLockedItem) continue;
        if (!_canReceive(next, last)) continue;

        path.add(next);
        owners.add(next.ownerId);
        extend();
        path.removeLast();
        owners.remove(next.ownerId);
      }
    }

    extend();
    return found;
  }

  // ---------------------------------------------------------------------------
  // Rules
  // ---------------------------------------------------------------------------

  /// True if [giver]'s whole post can go to [receiver]'s owner.
  bool _canReceive(PostListing receiver, PostListing giver) {
    if (receiver.ownerId == giver.ownerId) return false;
    final key = '${giver.postId}>${receiver.postId}';
    return _legMemo.putIfAbsent(
      key,
          () => _accepts(receiver, giver.itemKeys),
    );
  }

  /// The create_offer rule, applied to a whole set of items.
  static bool _accepts(PostListing receiver, Set<String> giverKeys) {
    if (receiver.acceptsOutsideWants) return true;
    if (giverKeys.isEmpty) return false;

    final wanted = {for (final want in receiver.wants) ...want.keys};
    if (!giverKeys.every(wanted.contains)) return false;

    return receiver.wants.any((want) => want.isCoveredBy(giverKeys));
  }

  /// True if the post holds an item whose model key contains [wantKey].
  /// This matches the ilike '%key%' search used by the database.
  static bool _holds(PostListing post, String wantKey) =>
      post.items.any((item) => item.modelKey.contains(wantKey));
}

/// Removes duplicate posts, keeping the best match for each one. A direct
/// trade beats any cycle, and a shorter cycle beats a longer one. Direct
/// matches are listed first, then cycles from shortest to longest.
List<TradeMatch> mergeTradeMatches(Iterable<TradeMatch> input) {
  final best = <String, TradeMatch>{};
  for (final match in input) {
    final id = match.post.postId;
    final current = best[id];
    if (current == null || _rank(match) < _rank(current)) {
      best[id] = match;
    }
  }

  final direct = [
    for (final match in best.values)
      if (!match.isCycle) match,
  ];
  final cycles = [
    for (final match in best.values)
      if (match.isCycle) match,
  ]..sort((a, b) => _rank(a).compareTo(_rank(b)));

  return [...direct, ...cycles];
}

int _rank(TradeMatch match) => match.cycleLength ?? 0;