import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds the user's light/dark choice and remembers it between launches.
/// The default is ThemeMode.system, so the app follows the phone until the
/// user taps the toggle.
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();

  static const String _prefsKey = 'theme_mode';

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  /// Reads the saved choice. Call once before runApp. If storage fails,
  /// the default stays in place.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _mode = _fromName(prefs.getString(_prefsKey));
      notifyListeners();
    } catch (_) {
      // Keep ThemeMode.system if storage is unavailable.
    }
  }

  /// Applies the new mode straight away and saves it in the background.
  void setMode(ThemeMode mode) {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    _save(mode);
  }

  Future<void> _save(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, _toName(mode));
    } catch (_) {
      // The choice still applies for this session.
    }
  }

  static ThemeMode _fromName(String? name) => switch (name) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  static String _toName(ThemeMode mode) => switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
}