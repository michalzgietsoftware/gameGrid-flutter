import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/connectivity_probe.dart';

/// Whether the backend answers. Starts online: the banner appears only after a failed probe.
enum ConnectivityStatus { online, offline }

/// Offline banner state and reconnect hook (S52).
///
/// Probe schedule:
/// - online: one probe every [onlineInterval] (20 s). A single failed periodic probe is not enough;
///   [failureThreshold] failures in a row (retried every [offlineInterval]) take the banner on.
/// - offline: one probe every [offlineInterval] (3 s) until one succeeds.
/// - on demand: [check], [onNetworkFailure] (a request failed with Network) and [resume] run one
///   probe at once, and one failed probe is enough to show the banner.
///
/// Only one probe runs at a time: a call while a probe is unfinished returns that probe. [pause]
/// stops every timer (the app is hidden or in the background); [resume] runs one probe at once.
///
/// On an offline-to-online change the reconnect listeners run once, after the status is updated:
/// list controllers register with [addReconnectListener] and reload silently. [start] is called once
/// by the app; tests call [check] directly.
class ConnectivityController extends ChangeNotifier {
  ConnectivityController(
    this._probe, {
    this.onlineInterval = const Duration(seconds: 20),
    this.offlineInterval = const Duration(seconds: 3),
    this.probeTimeout = const Duration(seconds: 5),
    this.failureThreshold = 2,
  });

  final ConnectivityProbe _probe;
  final Duration onlineInterval;
  final Duration offlineInterval;
  final Duration probeTimeout;

  /// Consecutive failed periodic probes that take the banner on while online.
  final int failureThreshold;

  ConnectivityStatus _status = ConnectivityStatus.online;
  final List<VoidCallback> _reconnectListeners = [];
  Future<void>? _inFlight;
  Timer? _timer;
  int _failures = 0;
  bool _started = false;
  bool _paused = false;
  bool _disposed = false;

  ConnectivityStatus get status => _status;

  bool get isOffline => _status == ConnectivityStatus.offline;

  /// Starts the periodic probe. A second call does nothing.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    _schedule();
  }

  /// Stops the timers. Called when the app is not resumed (hidden tab, background).
  void pause() {
    _paused = true;
    _timer?.cancel();
    _timer = null;
  }

  /// Leaves the paused state and runs one probe at once, so a stale status is corrected without
  /// waiting for the next timer. Does nothing when not paused or not started.
  void resume() {
    if (!_paused) return;
    _paused = false;
    if (_started) unawaited(check());
  }

  /// Runs one probe now and applies its result. A failed probe takes the banner on at once. While a
  /// probe is unfinished, returns that probe instead of starting another one. Does nothing while
  /// paused or disposed.
  Future<void> check() => _run(periodic: false);

  /// Called when a service request failed with Network (wired by `bootstrapApp`). Probes at once.
  void onNetworkFailure() => unawaited(check());

  /// Calls [listener] on every offline-to-online change. Remove it when the owner is disposed.
  void addReconnectListener(VoidCallback listener) =>
      _reconnectListeners.add(listener);

  void removeReconnectListener(VoidCallback listener) =>
      _reconnectListeners.remove(listener);

  Future<void> _run({required bool periodic}) {
    if (_disposed || _paused) return Future<void>.value();
    final running = _inFlight;
    if (running != null) return running;
    _timer?.cancel();
    _timer = null;
    final run = _probeOnce(periodic: periodic).whenComplete(() {
      _inFlight = null;
      _schedule();
    });
    _inFlight = run;
    return run;
  }

  Future<void> _probeOnce({required bool periodic}) async {
    var online = false;
    try {
      online = await _probe.isOnline().timeout(
        probeTimeout,
        onTimeout: () => false,
      );
    } catch (_) {
      online = false;
    }
    _apply(online, periodic: periodic);
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || _paused || !_started) return;
    // While offline, or after a failed periodic probe, retry on the short interval.
    final delay = (isOffline || _failures > 0)
        ? offlineInterval
        : onlineInterval;
    _timer = Timer(delay, () => unawaited(_run(periodic: true)));
  }

  void _apply(bool online, {required bool periodic}) {
    if (_disposed) return;
    if (online) {
      _failures = 0;
      _setStatus(ConnectivityStatus.online);
      return;
    }
    _failures++;
    if (!periodic || _failures >= failureThreshold) {
      _setStatus(ConnectivityStatus.offline);
    }
  }

  void _setStatus(ConnectivityStatus next) {
    if (next == _status) return;
    final reconnected = isOffline && next == ConnectivityStatus.online;
    _status = next;
    notifyListeners();
    if (reconnected) {
      for (final listener in List.of(_reconnectListeners)) {
        listener();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _reconnectListeners.clear();
    super.dispose();
  }
}
