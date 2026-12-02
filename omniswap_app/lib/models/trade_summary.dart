/// Matches the trade_status enum in the database.
enum TradeStatus {
  proposed('In progress'),
  pending('In progress'),
  completed('Completed'),
  cancelled('Cancelled'),
  expired('Expired');

  const TradeStatus(this.label);

  final String label;

  /// Still open: both people can still meet and verify.
  bool get isActive => this == proposed || this == pending;

  static TradeStatus fromDb(String value) => TradeStatus.values.firstWhere(
        (s) => s.name == value,
    orElse: () => TradeStatus.pending,
  );
}

/// One item in a trade, with its first photo's storage path resolved to a URL.
class TradeEntry {
  const TradeEntry({required this.title, required this.url});

  final String title;
  final String? url;
}

/// One trade, from my side.
class TradeSummary {
  const TradeSummary({
    required this.id,
    required this.status,
    required this.createdAt,
    required this.endedAt,
    required this.verifyBy,
    required this.cancelReason,
    required this.counterpartName,
    required this.giving,
    required this.receiving,
    required this.iVerified,
  });

  final String id;
  final TradeStatus status;

  /// When the offer was accepted, which is when the trade was created.
  final DateTime createdAt;

  /// Set once the trade completed, cancelled or expired.
  final DateTime? endedAt;

  /// Deadline for verification. Set only while the trade is open.
  final DateTime? verifyBy;

  /// Matches the cancel_reason enum. Null unless the trade was cancelled.
  final String? cancelReason;

  final String counterpartName;

  /// Items I hand over.
  final List<TradeEntry> giving;

  /// Items I receive.
  final List<TradeEntry> receiving;

  /// True once I have entered the other person's code.
  final bool iVerified;

  bool get isActive => status.isActive;

  /// The first 4 characters of the id, as shown on the trade screen.
  String get shortId => id.substring(0, 4).toUpperCase();

  /// "Accepted 2 Dec" while open, or "Completed 3 Dec" once closed.
  String get dateLine {
    if (isActive) return 'Accepted ${shortDate(createdAt)}';
    return '${status.label} ${shortDate(endedAt ?? createdAt)}';
  }

  /// "Verify by 9 Dec" while open, otherwise null.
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