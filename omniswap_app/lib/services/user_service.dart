import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SessionExpiredException implements Exception {
  @override
  String toString() => 'Your Google session has expired. Tap Add Gmail again.';
}

/// An error the user can read. The message is shown as-is.
class UserException implements Exception {
  const UserException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UserService {
  final SupabaseClient _client = Supabase.instance.client;

  /// The name suggested from the Google account: the full name, or the
  /// part of the email before the @ if no name is available.
  static String suggestedDisplayName(User user) {
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final fullName =
    (meta['full_name'] ?? meta['name'] ?? '').toString().trim();
    if (fullName.isNotEmpty) return fullName;
    return (user.email ?? '').split('@').first;
  }

  /// The Google profile photo, or null if there is none.
  static String? suggestedAvatarUrl(User user) {
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final url = meta['avatar_url'] ?? meta['picture'];
    return url is String && url.isNotEmpty ? url : null;
  }

  /// True if the logged-in user already has a row in `users`.
  Future<bool> hasProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return false;

    final row = await _client
        .from('users')
        .select('id')
        .eq('id', user.id)
        .maybeSingle();
    return row != null;
  }

  /// Creates or updates the logged-in user's profile.
  /// [whatsappNumber] must be in international format, e.g. +923001234567.
  Future<void> saveProfile({
    required String displayName,
    required String whatsappNumber,
    required String country,
    required String city,
    required String area,
  }) async {
    final user = await _confirmedUser();
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final name = displayName.trim();
    final location = {
      'country': country.trim(),
      'city': city.trim(),
      'area': area.trim(),
    };

    try {
      final existing = await _client
          .from('users')
          .select('id')
          .eq('id', user.id)
          .maybeSingle();

      if (existing == null) {
        await _client.from('users').insert({
          'id': user.id,
          'google_subject': (meta['sub'] ?? user.id).toString(),
          'email': user.email ?? '',
          'display_name': name,
          'avatar_url': suggestedAvatarUrl(user),
          'whatsapp_number': whatsappNumber,
          ...location,
        });
      } else {
        await _client.from('users').update({
          'display_name': name,
          'whatsapp_number': whatsappNumber,
          ...location,
        }).eq('id', user.id);
      }
    } on PostgrestException catch (e) {
      debugPrint('Postgrest error: code=${e.code}, message=${e.message}, '
          'details=${e.details}, hint=${e.hint}');

      if (e.code == '23503') {
        // The user row points to a login that no longer exists.
        await _clearStaleSession();
        throw SessionExpiredException();
      }
      if (e.code == '23505') {
        throw const UserException(
          'This WhatsApp number is already registered.',
        );
      }
      if (e.code == '23514') {
        throw const UserException(
          'Please check your name, country, city and area.',
        );
      }
      throw const UserException(
        'Could not save your profile. Please try again.',
      );
    }
  }

  /// Confirms with the server that the current login still exists.
  Future<User> _confirmedUser() async {
    try {
      final response = await _client.auth.getUser();
      final user = response.user;
      if (user == null) {
        await _clearStaleSession();
        throw SessionExpiredException();
      }
      return user;
    } on AuthRetryableFetchException {
      // Offline: keep the session and let the user retry.
      rethrow;
    } on AuthException {
      await _clearStaleSession();
      throw SessionExpiredException();
    }
  }

  /// Signs out on this device only, without contacting the server.
  Future<void> _clearStaleSession() async {
    await _client.auth.signOut(scope: SignOutScope.local);
  }
}