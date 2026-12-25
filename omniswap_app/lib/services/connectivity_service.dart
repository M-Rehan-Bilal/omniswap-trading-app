// lib/services/connectivity_service.dart
import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

/// Tells the app whether it can reach its backend.
///
/// The OS reports network changes, but a phone can say it is on Wi-Fi with no
/// internet. So every check confirms the Supabase host with a DNS lookup.
///
/// Listeners are told only when the answer changes between online and offline.
/// Background checks are silent, so the UI never redraws just because a check ran.
class ConnectivityService extends ChangeNotifier with WidgetsBindingObserver {
  ConnectivityService._();

  static final ConnectivityService instance = ConnectivityService._();

  static const Duration _lookupLimit = Duration(seconds: 4);

  /// Gaps between checks while offline. They grow, then stop at the last value.
  static const List<Duration> _backoff = [
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<dynamic>? _changes;
  Timer? _nextCheck;
  Future<bool>? _inFlight;
  String? _host;
  bool _started = false;
  bool _online = true;
  int _failures = 0;
  int _backoffStep = 0;

  bool get isOnline => _online;

  /// Starts watching the connection. [supabaseUrl] is the backend the app
  /// needs, so its host must be reachable. Calling this again does nothing.
  void start(String supabaseUrl) {
    if (_started) return;
    _started = true;
    _host = Uri.tryParse(supabaseUrl)?.host;

    WidgetsBinding.instance.addObserver(this);
    _changes = _connectivity.onConnectivityChanged.listen((_) => checkNow());
    checkNow();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) checkNow();
  }

  /// Checks the connection now and returns the result. A check that is
  /// already running is shared, not repeated.
  Future<bool> checkNow() {
    final running = _inFlight;
    if (running != null) return running;

    _nextCheck?.cancel();
    _nextCheck = null;

    final check = _lookupBackend().then(_record);
    _inFlight = check;
    return check.whenComplete(() => _inFlight = null);
  }

  Future<bool> _lookupBackend() async {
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

  /// Applies one check result and schedules the next check if needed.
  bool _record(bool reachable) {
    if (reachable) {
      _failures = 0;
      _backoffStep = 0;
      _nextCheck?.cancel();
      _nextCheck = null;
      _setOnline(true);
      return true;
    }

    _failures++;
    // When online, one miss is not enough to go offline. A slow lookup is
    // common on a weak signal, and it should not flash the offline screen.
    if (!(_online && _failures < 2)) _setOnline(false);
    _scheduleRecheck();
    return false;
  }

  void _scheduleRecheck() {
    _nextCheck?.cancel();
    final delay = _backoff[_backoffStep];
    if (_backoffStep < _backoff.length - 1) _backoffStep++;
    _nextCheck = Timer(delay, checkNow);
  }

  void _setOnline(bool value) {
    if (_online == value) return;
    _online = value;
    notifyListeners();
  }
}