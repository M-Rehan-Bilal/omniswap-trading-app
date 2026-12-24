// lib/controllers/profile_avatar_controller.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/profile_service.dart';

/// The signed-in user's display name and photo, shared by the app bar on
/// every root screen and by the Home greeting. Loads once per user, and
/// refreshes after the profile or photo is saved.
class ProfileAvatarController extends ChangeNotifier {
  ProfileAvatarController._();

  static final ProfileAvatarController instance = ProfileAvatarController._();

  final ProfileService _service = ProfileService();

  String _displayName = '';
  String? _avatarUrl;
  String? _userId;
  int _requestId = 0;

  String get displayName => _displayName;
  String? get avatarUrl => _avatarUrl;

  /// Loads the profile if it is not loaded for the signed-in user yet.
  /// Safe to call from initState: it does not notify listeners synchronously.
  Future<void> ensureLoaded() async {
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null || me == _userId) return;
    await refresh();
  }

  /// Reloads the profile. Call after the profile or photo is saved.
  Future<void> refresh() async {
    final id = ++_requestId;
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null) return;

    try {
      final profile = await _service.fetchMyProfile();
      if (id != _requestId) return; // A newer refresh has started.
      _displayName = profile.displayName;
      _avatarUrl = profile.avatarUrl;
      _userId = me;
      notifyListeners();
    } catch (e) {
      debugPrint('Profile avatar load failed: $e');
    }
  }
}