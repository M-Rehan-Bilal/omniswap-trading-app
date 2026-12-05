/// One person in a trade, as shown on the trade screen. Built from
/// get_trade_participants(). It never holds a verification code.
class TradeParticipant {
  const TradeParticipant({
    required this.userId,
    required this.name,
    required this.avatarUrl,
    required this.rating,
    required this.accepted,
    required this.verified,
    required this.isMe,
  });

  final String userId;
  final String name;
  final String? avatarUrl;

  /// Null when the rating is not available.
  final double? rating;

  /// Has accepted the trade (proposal stage).
  final bool accepted;

  /// Has confirmed receiving their items (pending stage).
  final bool verified;

  final bool isMe;

  factory TradeParticipant.fromJson(Map<String, dynamic> json) {
    return TradeParticipant(
      userId: json['user_id'] as String,
      name: (json['name'] as String?) ?? 'Trader',
      avatarUrl: json['avatar_url'] as String?,
      rating: (json['rating'] as num?)?.toDouble(),
      accepted: json['accepted'] as bool? ?? false,
      verified: json['verified'] as bool? ?? false,
      isMe: json['is_me'] as bool? ?? false,
    );
  }
}