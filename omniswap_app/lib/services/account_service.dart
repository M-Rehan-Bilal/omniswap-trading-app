import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';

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

  /// Signs out of every device, revoking all sessions on the server.
  /// Returns how far the sign-out reached.
  Future<SignOutOutcome> logOut() => AuthService(_client).signOutEverywhere();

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

  /// Deletes the account in the database. The database returns the photo
  /// files that nothing refers to any more. The app removes those files and
  /// the avatar, then ends the session. The session is still valid for these
  /// storage calls, and the storage policies check the same user.
  Future<void> deleteAccount() async {
    final userId = _client.auth.currentUser?.id;

    final List<String> photoPaths;
    try {
      final data = await _client.rpc('delete_my_account');
      photoPaths = [for (final p in (data as List? ?? const [])) p as String];
    } on PostgrestException catch (e) {
      throw AccountException(_messageFor(e));
    }

    if (photoPaths.isNotEmpty) {
      try {
        await _client.storage.from('item-images').remove(photoPaths);
      } catch (_) {
        // A file that stays only costs a little storage.
      }
    }
    if (userId != null) {
      try {
        await _client.storage.from('avatars').remove(['$userId/avatar.jpg']);
      } catch (_) {}
    }

    try {
      // The server login is already deleted, so a global sign-out would fail
      // here. Only this device needs clearing.
      await AuthService(_client).signOut();
    } catch (_) {
      // Cleanup only. The login no longer exists on the server.
    }
  }

  /// Errors raised by our SQL functions (code P0001) carry readable messages.
  static String _messageFor(PostgrestException e) {
    if (e.code == 'P0001' && e.message.isNotEmpty) return e.message;
    return 'Something went wrong. Please try again.';
  }
}