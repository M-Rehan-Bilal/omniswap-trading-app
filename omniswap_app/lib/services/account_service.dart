import 'package:supabase_flutter/supabase_flutter.dart';

/// An error the user can read. The message is shown as-is.
class AccountException implements Exception {
  const AccountException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// What deleting the account would touch. Read it before confirming.
class AccountDeletionSummary {
  const AccountDeletionSummary({
    required this.openTrades,
    required this.activePosts,
    required this.pendingOffers,
    required this.unpostedItems,
  });

  factory AccountDeletionSummary.fromJson(Map<String, dynamic> json) {
    return AccountDeletionSummary(
      openTrades: (json['open_trades'] as num? ?? 0).toInt(),
      activePosts: (json['active_posts'] as num? ?? 0).toInt(),
      pendingOffers: (json['pending_offers'] as num? ?? 0).toInt(),
      unpostedItems: (json['unposted_items'] as num? ?? 0).toInt(),
    );
  }

  final int openTrades;
  final int activePosts;
  final int pendingOffers;
  final int unpostedItems;

  /// Deletion is refused while any trade is still in progress.
  bool get canDelete => openTrades == 0;
}

class AccountService {
  AccountService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String _photoBucket = 'item-images';
  static const String _avatarBucket = 'avatars';

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) throw const AccountException('You are not signed in.');
    return user.id;
  }

  /// Ends the session on this device only.
  Future<void> logOut() => _client.auth.signOut(scope: SignOutScope.local);

  Future<AccountDeletionSummary> fetchDeletionSummary() async {
    try {
      final data = await _client.rpc('get_account_deletion_summary');
      return AccountDeletionSummary.fromJson(
        Map<String, dynamic>.from(data as Map),
      );
    } on PostgrestException catch (e) {
      throw AccountException(_messageFor(e));
    }
  }

  /// Deletes the account. The database step is atomic. Afterwards the photo
  /// files are removed (best effort) and the session ends.
  Future<void> deleteAccount() async {
    final userId = _userId;

    final List<String> photoPaths;
    try {
      final data = await _client.rpc('delete_my_account');
      photoPaths = [for (final p in (data as List? ?? const [])) p as String];
    } on PostgrestException catch (e) {
      throw AccountException(_messageFor(e));
    }

    // A file that fails to delete stays in storage and harms nothing.
    if (photoPaths.isNotEmpty) {
      try {
        await _client.storage.from(_photoBucket).remove(photoPaths);
      } catch (_) {}
    }
    try {
      await _client.storage.from(_avatarBucket).remove(['$userId/avatar.jpg']);
    } catch (_) {}

    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // The login is already deleted on the server, so this is only cleanup.
    }
  }

  /// Errors raised by our SQL functions (code P0001) carry readable messages.
  static String _messageFor(PostgrestException e) {
    if (e.code == 'P0001' && e.message.isNotEmpty) return e.message;
    return 'Something went wrong. Please try again.';
  }
}