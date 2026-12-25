/// Matches the trade_status enum in the database.
enum TradeStatus {
  proposed('Waiting for acceptance'),
  pending('In progress'),
  completed('Completed'),
  cancelled('Cancelled'),
  expired('Expired');

  const TradeStatus(this.label);

  final String label;

  /// Still open: not finished yet. A proposal counts too, because people
  /// can still accept, decline or meet.
  bool get isActive => this == proposed || this == pending;

  static TradeStatus fromDb(String value) => TradeStatus.values.firstWhere(
        (s) => s.name == value,
    orElse: () => TradeStatus.pending,
  );
}

/// One item in a trade, with its first photo's storage path resolved to a URL.
class TradeEntry {
  const TradeEntry({
    required this.title,
    required this.url,
    this.isLegacy = false,
  });

  final String title;
  final String? url;

  /// True when the original details were never recorded for this item.
  final bool isLegacy;
}

/// One trade (direct or cycle), from my side.
class TradeSummary {
  const TradeSummary({
    required this.id,
    required this.status,
    required this.isCycle,
    required this.createdAt,
    required this.endedAt,
    required this.verifyBy,
    required this.cancelReason,
    required this.otherNames,
    required this.giving,
    required this.receiving,
    required this.iAccepted,
    required this.iVerified,
  });

  final String id;
  final TradeStatus status;

  /// True for a cycle with 3 to 5 people. False for a direct trade.
  final bool isCycle;

  /// When the trade was proposed (for a proposal) or created (accepted).
  final DateTime createdAt;

  /// Set once the trade completed, cancelled or expired.
  final DateTime? endedAt;

  /// Deadline for verification. Set only once the trade is pending.
  final DateTime? verifyBy;

  /// Matches the cancel_reason enum. Null unless the trade was cancelled.
  final String? cancelReason;

  /// Everyone else in the trade, in display order. One name for a direct
  /// trade, two or more for a cycle.
  final List<String> otherNames;

  /// Items I hand over.
  final List<TradeEntry> giving;

  /// Items I receive.
  final List<TradeEntry> receiving;

  /// True once I have accepted the trade (proposal stage).
  final bool iAccepted;

  /// True once I have entered the code of the person giving me items.
  final bool iVerified;

  bool get isActive => status.isActive;
  bool get isProposed => status == TradeStatus.proposed;

  /// Everyone in the trade, including me.
  int get participantCount => otherNames.length + 1;

  /// "With Ali", "With Ali and Sara", or "With Ali, Sara +2" for a cycle.
  String get headline {
    if (otherNames.isEmpty) return 'Trade';
    if (!isCycle) return 'With ${otherNames.first}';
    if (otherNames.length <= 2) return 'With ${otherNames.join(' and ')}';
    return 'With ${otherNames.take(2).join(', ')} +${otherNames.length - 2}';
  }

  /// The first 4 characters of the id, as shown on the trade screen.
  String get shortId => id.substring(0, 4).toUpperCase();

  /// "Proposed 2 Dec", "Accepted 2 Dec" while open, or "Completed 3 Dec".
  String get dateLine {
    if (isProposed) return 'Proposed ${shortDate(createdAt)}';
    if (isActive) return 'Accepted ${shortDate(createdAt)}';
    return '${status.label} ${shortDate(endedAt ?? createdAt)}';
  }

  /// "Verify by 9 Dec" while pending, otherwise null.
  String? get deadlineLabel {
    final due = verifyBy;
    if (!isActive || due == null) return null;
    return 'Verify by ${shortDate(due)}';
  }

  /// Human text for the cancel reason, or null if the trade was not cancelled.
  String? get cancelReasonLabel {
    final reason = cancelReason;
    if (reason == null) return null;
    return _cancelLabels[reason] ?? 'Other';
  }
}

const Map<String, String> _cancelLabels = {
  'changed_mind': 'Changed mind',
  'item_unavailable': 'Item not available',
  'no_show': 'The other person did not show up',
  'verification_failed': 'Code or item did not match',
  'other': 'Other',
};

const List<String> _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "2 Dec", in local time.
String shortDate(DateTime value) {
  final d = value.toLocal();
  return '${d.day} ${_monthNames[d.month - 1]}';
}