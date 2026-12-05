/// What a notice is about. Matches the notification_type enum in the database.
enum NotificationType {
  offerReceived('offer_received'),
  offerAccepted('offer_accepted'),
  offerDeclined('offer_declined'),
  offerWithdrawn('offer_withdrawn'),
  offerClosed('offer_closed'),
  cycleInvite('cycle_invite'),
  cycleStarted('cycle_started'),
  tradeCancelled('trade_cancelled'),
  tradeCompleted('trade_completed'),
  tradeExpired('trade_expired'),
  verifyReminder('verify_reminder'),
  itemsConfirmed('items_confirmed'),
  ratingReceived('rating_received');

  const NotificationType(this.dbValue);

  final String dbValue;

  /// Null for a type this app version does not know. Such rows are skipped
  /// rather than shown with the wrong text.
  static NotificationType? fromDb(String value) {
    for (final type in values) {
      if (type.dbValue == value) return type;
    }
    return null;
  }

  /// True for the notices that are about an offer.
  bool get isOfferNotice => switch (this) {
    NotificationType.offerReceived ||
    NotificationType.offerAccepted ||
    NotificationType.offerDeclined ||
    NotificationType.offerWithdrawn ||
    NotificationType.offerClosed =>
    true,
    _ => false,
  };
}

/// One row of the notifications table, as the app shows it.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.readAt,
    required this.offerId,
    required this.tradeId,
    required this.postId,
  });

  final String id;
  final NotificationType type;
  final String title;
  final String body;
  final DateTime createdAt;

  /// Null while the notice is unread.
  final DateTime? readAt;

  final String? offerId;
  final String? tradeId;
  final String? postId;

  bool get isRead => readAt != null;

  /// A copy with a new read time. Pass null to mark it unread.
  AppNotification withReadAt(DateTime? value) => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    createdAt: createdAt,
    readAt: value,
    offerId: offerId,
    tradeId: tradeId,
    postId: postId,
  );

  /// Returns null for an unknown type, so the caller can skip the row.
  static AppNotification? fromJson(Map<String, dynamic> json) {
    final type = NotificationType.fromDb((json['type'] as String?) ?? '');
    if (type == null) return null;

    final readAt = json['read_at'] as String?;
    return AppNotification(
      id: json['id'] as String,
      type: type,
      title: (json['title'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
      readAt: readAt == null ? null : DateTime.parse(readAt),
      offerId: json['offer_id'] as String?,
      tradeId: json['trade_id'] as String?,
      postId: json['post_id'] as String?,
    );
  }
}