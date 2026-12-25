import '../config/app_limits.dart';
import '../models/post_listing.dart';
import '../models/trade_match.dart';

/// Shortest cycle that is not a direct trade. Two posts that want each
/// other are a direct trade, and direct matching already covers them.
/// The database (propose_cycle) allows 3 to 5 people.
const int kMinCycleLength = 3;

/// One cycle that can trade in turn.
///
/// The items of posts[i] go to the owner of posts[i + 1], and the items of
/// the last one go back to the first. The first may be an inventory-only leg.
class TradeCycle {
  const TradeCycle(this.posts);

  final List<PostListing> posts;

  /// Number of traders (and legs) in the cycle.
  int get length => posts.length;
}

/// Finds direct trades and trade cycles.
///
/// Who can be a starting point:
///   - the user's own posts, and
///   - the user's own unposted inventory items (see PostListing.isInventoryOnly).
/// Every other trader is seen only through their posts. Their inventory is
/// private and never read here.
///
/// Leg rule: a leg A -> B means A's whole give-set goes to B's owner. B must
/// accept every item of A, the same rule create_offer applies:
///   - B accepts outside wants, or
///   - every item of A is on one of B's wanted entries, and at least one
///     wanted entry of B is fully covered by A's items.
/// A bundle counts only when every one of its items is present.
///
/// Matches for you use the explicit rule only. A post that is open to any
/// item but lists no matching wants is not a match for your items. The
/// first post of a cycle must explicitly want your items, because it is the
/// one that receives them directly.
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

  /// Remembers leg results, keyed by "giver>receiver" and a rule tag.
  final Map<String, bool> _legMemo = {};

  /// Steps taken by the current search.
  int _work = 0;

  // ---------------------------------------------------------------------------
  // Matches for you
  // ---------------------------------------------------------------------------

  /// Direct trades only: other users' posts that explicitly want [start].
  /// This works for posted and unposted starts alike.
  List<TradeMatch> directMatchesFor(PostListing start) {
    if (start.hasLockedItem) return const [];
    return [
      for (final post in posts)
        if (post.ownerId != userId &&
            _explicitlyWants(post, start.itemKeys))
          TradeMatch(post: post),
    ];
  }

  /// Direct matches and cycles for one starting point.
  ///
  /// Direct: another user's post that lists what [start] holds.
  /// Cycle: a ring through [start] whose first post explicitly wants the
  /// items of [start]. The card shows that first post. The other posts in
  /// the ring are reached through the chain screen.
  ///
  /// An unposted inventory item has no wants, so no cycle can close on it
  /// here. Cycles through an unposted item come from Find Trade (searchFor).
  List<TradeMatch> matchesFor(PostListing start) {
    if (start.hasLockedItem) return const [];

    final direct = directMatchesFor(start);
    if (start.isInventoryOnly) return mergeTradeMatches(direct);

    final cycles = [
      for (final cycle in _search(
        start,
            (last) => _canReceive(start, last),
        explicitFirstHop: true,
      ))
        TradeMatch(
          post: cycle.posts[1],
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
  /// (a normalised model key) in exchange for [start].
  ///
  /// [start] may be a post or one unposted inventory item.
  ///
  /// Direct: another post holds a matching item and accepts all of [start].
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
      for (final cycle in _search(
        start,
            (last) => _holds(last, wantKey),
        explicitFirstHop: false,
      ))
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
  /// [closes] decides whether the path can end at its last leg. Each leg is
  /// checked when the path is extended, so the first leg out of [start] is
  /// always valid.
  ///
  /// When [explicitFirstHop] is true, the first leg must be a post that
  /// explicitly wants the items of [start]. Used by Matches for you.
  List<TradeCycle> _search(
      PostListing start,
      bool Function(PostListing last) closes, {
        required bool explicitFirstHop,
      }) {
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

        final isFirstLeg = path.length == 1;
        final legAllowed = isFirstLeg && explicitFirstHop
            ? _explicitFirstHop(start, next)
            : _canReceive(next, last);
        if (!legAllowed) continue;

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

  /// True if [giver]'s whole give-set can go to [receiver]'s owner, under
  /// the create_offer rule (open posts accept anything).
  bool _canReceive(PostListing receiver, PostListing giver) {
    if (receiver.ownerId == giver.ownerId) return false;
    final key = '${giver.postId}>${receiver.postId}';
    return _legMemo.putIfAbsent(
      key,
          () => _accepts(receiver, giver.itemKeys),
    );
  }

  /// True if [next] explicitly wants the items of [start]. Used for the
  /// first leg of Matches for you.
  bool _explicitFirstHop(PostListing start, PostListing next) {
    if (next.ownerId == start.ownerId) return false;
    final key = '${start.postId}>${next.postId}:explicit';
    return _legMemo.putIfAbsent(
      key,
          () => _explicitlyWants(next, start.itemKeys),
    );
  }

  /// The create_offer rule, applied to a whole set of items. An open post
  /// accepts anything.
  static bool _accepts(PostListing receiver, Set<String> giverKeys) {
    if (receiver.acceptsOutsideWants) return true;
    return _explicitlyWants(receiver, giverKeys);
  }

  /// The wants rule alone, ignoring whether the post is open to others.
  /// Every item must be on a wanted entry, and one entry must be fully
  /// covered. A bundle needs every one of its items.
  static bool _explicitlyWants(PostListing receiver, Set<String> giverKeys) {
    if (giverKeys.isEmpty) return false;

    final wanted = {for (final want in receiver.wants) ...want.keys};
    if (!giverKeys.every(wanted.contains)) return false;

    return receiver.wants.any((want) => want.isCoveredBy(giverKeys));
  }

  /// True if the leg holds an item whose model key contains [wantKey].
  /// This matches the ilike '%key%' search used by the database.
  static bool _holds(PostListing post, String wantKey) =>
      post.items.any((item) => item.modelKey.contains(wantKey));
}

/// Removes duplicate starting legs, keeping the best match for each one.
/// A direct trade beats any cycle, and a shorter cycle beats a longer one.
/// Direct matches are listed first, then cycles from shortest to longest.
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

/// Matches for every starting leg. Runs on a background isolate (see Home),
/// so it must stay a plain top-level function.
Map<String, List<TradeMatch>> matchAllLegs(
    List<PostListing> posts,
    String userId,
    List<PostListing> legs,
    ) {
  // One finder for all legs, so its leg memo is shared.
  final finder = TradeCycleFinder(posts: posts, userId: userId);
  return {for (final leg in legs) leg.postId: finder.matchesFor(leg)};
}