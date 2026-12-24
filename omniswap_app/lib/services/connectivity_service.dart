// lib/services/connectivity_service.dart
import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

/// Tells the app whether it can reach its backend.
///
/// Network-change events from the OS are only a hint: a phone can say it is on
/// Wi-Fi with no internet. So each check confirms the Supabase host with a real
/// DNS lookup. While offline, the check repeats every few seconds, so the app
/// recovers without the user doing anything.
class ConnectivityService extends ChangeNotifier with WidgetsBindingObserver {
  ConnectivityService._();

  static final ConnectivityService instance = ConnectivityService._();

  static const Duration _lookupLimit = Duration(seconds: 5);
  static const Duration _retryEvery = Duration(seconds: 3);

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<dynamic>? _changes;
  Timer? _retryTimer;
  String? _host;
  bool _started = false;
  bool _online = true;
  bool _checking = false;
  DateTime? _lastChecked;

  bool get isOnline => _online;
  bool get isChecking => _checking;

  /// When the connection was last checked, or null before the first check.
  DateTime? get lastChecked => _lastChecked;

  /// Starts watching the connection. [supabaseUrl] is the backend the app
  /// needs, and its host is the one that must be reachable. Calling it again
  /// does nothing.
  void start(String supabaseUrl) {
    if (_started) return;
    _started = true;
    _host = Uri.tryParse(supabaseUrl)?.host;

    WidgetsBinding.instance.addObserver(this);
    _changes = _connectivity.onConnectivityChanged.listen((_) => refresh());
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  /// Checks the connection now. A check that is already running is reused.
  Future<void> refresh() async {
    if (_checking) return;
    _checking = true;
    notifyListeners();

    final reachable = await _canReachBackend();

    _checking = false;
    _online = reachable;
    _lastChecked = DateTime.now();
    _updateRetryTimer();
    notifyListeners();
  }

  Future<bool> _canReachBackend() async {
    final host = _host;
    if (host == null || host.isEmpty) return true;

    try {
      final addresses =
      await InternetAddress.lookup(host).timeout(_lookupLimit);
      return addresses.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void _updateRetryTimer() {
    if (_online) {
      _retryTimer?.cancel();
      _retryTimer = null;
    } else {
      _retryTimer ??= Timer.periodic(_retryEvery, (_) => refresh());
    }
  }
}