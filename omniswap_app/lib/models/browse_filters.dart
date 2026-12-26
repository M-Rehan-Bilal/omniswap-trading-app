// lib/models/browse_filters.dart
import '../services/trade_service.dart' show normalizeModelKey;
import 'item_condition.dart';
import 'post_listing.dart';

/// Listing shape: one item, a bundle (two or more items), or either.
enum ListingShape { any, single, bundle }

/// How a post relates to what the signed-in user can offer.
enum SwapMatch {
  /// No relation filter.
  anything,

  /// The post asks for something the user can offer now. A bundle entry
  /// counts only when the user holds every item in it.
  wantsMine,

  /// The post accepts items it did not list, so any of the user's items works.
  acceptsAny,
}

/// One item the signed-in user can offer right now.
class StockItem {
  const StockItem({required this.id, required this.title, required this.key});

  final String id;
  final String title;

  /// Normalised title. The database stores wants with the same key.
  final String key;
}

/// The items the signed-in user can offer: available and not in a trade.
/// An item in a pending offer still counts, because offers never lock items.
class MyStock {
  MyStock(this.items, {this.loaded = true})
      : keys = {for (final item in items) item.key};

  /// Before the first read finishes.
  static final MyStock empty = MyStock(const [], loaded: false);

  final List<StockItem> items;

  /// False until the stock has been read at least once.
  final bool loaded;

  /// Keys of every offerable item, for matching against wants.
  final Set<String> keys;

  bool get isEmpty => items.isEmpty;
}

/// What one post offers the signed-in user, worked out from its wants and
/// the user's stock.
class SwapFit {
  const SwapFit({
    required this.wantsMine,
    required this.takes,
    required this.acceptsAny,
  });

  /// True when at least one wants entry is fully covered by the user's stock.
  /// An offer built from items the post asked for is then valid.
  final bool wantsMine;

  /// The user's items this post would take, by title. Empty unless
  /// [wantsMine] is true, because a closed post rejects an offer that
  /// covers no entry.
  final List<String> takes;

  /// True when the post accepts items it did not list.
  final bool acceptsAny;

  factory SwapFit.of(PostListing post, MyStock stock) {
    final wantsMine = post.wants.any((want) => want.isCoveredBy(stock.keys));

    // Every item that appears in any wants entry is valid to offer, because
    // the offer also needs one covered entry (checked above).
    final List<String> takes;
    if (wantsMine) {
      final wantedKeys = {for (final want in post.wants) ...want.keys};
      final titles = {
        for (final item in stock.items)
          if (wantedKeys.contains(item.key)) item.title,
      };
      takes = titles.toList()..sort(_byName);
    } else {
      takes = const [];
    }

    return SwapFit(
      wantsMine: wantsMine,
      takes: takes,
      acceptsAny: post.acceptsOutsideWants,
    );
  }
}

int _byName(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

/// A post that passed the filters, with its swap fit.
class PostMatch {
  const PostMatch(this.post, this.fit);

  final PostListing post;
  final SwapFit fit;
}

/// Every filter the Browse screen can apply. Each one narrows the list, and
/// none is required. Sort is applied on the server, so it is not part of
/// [applyBrowseFilters].
class BrowseFilters {
  const BrowseFilters({
    this.newestFirst = true,
    this.shape = ListingShape.any,
    this.minCondition,
    this.swapMatch = SwapMatch.anything,
  });

  /// Sort order. Changing it requires a fresh query.
  final bool newestFirst;

  final ListingShape shape;

  /// The weakest acceptable condition. Null means any condition. A post
  /// passes only if every one of its items is at least this good, so a
  /// bundle is judged by its weakest item.
  final ItemCondition? minCondition;

  final SwapMatch swapMatch;

  /// Number of narrowing filters that are set. Sort is not counted.
  int get activeCount =>
      (shape == ListingShape.any ? 0 : 1) +
          (minCondition == null ? 0 : 1) +
          (swapMatch == SwapMatch.anything ? 0 : 1);

  bool get hasActive => activeCount > 0;

  BrowseFilters copyWith({
    bool? newestFirst,
    ListingShape? shape,
    ItemCondition? minCondition,
    bool clearCondition = false,
    SwapMatch? swapMatch,
  }) {
    return BrowseFilters(
      newestFirst: newestFirst ?? this.newestFirst,
      shape: shape ?? this.shape,
      minCondition: clearCondition ? null : (minCondition ?? this.minCondition),
      swapMatch: swapMatch ?? this.swapMatch,
    );
  }

  /// Removes every narrowing filter and keeps the sort order.
  BrowseFilters cleared() => BrowseFilters(newestFirst: newestFirst);
}

/// The posts that pass [filters], in their loaded order.
List<PostMatch> applyBrowseFilters(
    List<PostListing> posts,
    BrowseFilters filters,
    MyStock stock,
    ) {
  final matches = <PostMatch>[];
  for (final post in posts) {
    if (!_shapeFits(post, filters.shape)) continue;
    if (!_conditionFits(post, filters.minCondition)) continue;

    final fit = SwapFit.of(post, stock);
    if (!_swapFits(fit, filters.swapMatch)) continue;

    matches.add(PostMatch(post, fit));
  }
  return matches;
}

bool _shapeFits(PostListing post, ListingShape shape) => switch (shape) {
  ListingShape.any => true,
  ListingShape.single => !post.isBundle,
  ListingShape.bundle => post.isBundle,
};

/// Every item must meet the minimum, so the weakest item decides.
bool _conditionFits(PostListing post, ItemCondition? minimum) {
  if (minimum == null) return true;
  return post.items.every(
        (item) => ItemCondition.fromDb(item.condition).index <= minimum.index,
  );
}

bool _swapFits(SwapFit fit, SwapMatch match) => switch (match) {
  SwapMatch.anything => true,
  SwapMatch.wantsMine => fit.wantsMine,
  SwapMatch.acceptsAny => fit.acceptsAny,
};