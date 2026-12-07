import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';

/// Lifecycle of a controller's main load or save action.
enum ViewState { idle, loading, ready, error }

/// Adds explicit loading / error / ready state to a [ChangeNotifier] controller.
///
/// [run] wraps one service call: it sets [ViewState.loading], maps an [Err] to [error]
/// and notifies. Notifications after [dispose] are dropped, so a slow call that finishes
/// after the page is gone does not throw.
///
/// Contract: the action must return a [Result] and must not throw. A thrown error would leave
/// the state at [ViewState.loading]. Services already return `Result` (see `agent_docs/architecture.md`).
/// If runs overlap, only the most recently started run may set the state; an older result is ignored.
mixin LoadableController on ChangeNotifier {
  ViewState _state = ViewState.idle;
  AppError? _error;
  bool _disposed = false;
  int _runId = 0;

  ViewState get state => _state;

  /// The error of the last failed [run], or null.
  AppError? get error => _error;

  /// Runs [action] and sets the state from its result, unless a newer [run] started meanwhile.
  ///
  /// With [showLoading] false (a background refresh of data already on screen) the state stays as it
  /// was until the result arrives, so the screen does not flash its loading state.
  Future<void> run(
    Future<Result<void>> Function() action, {
    bool showLoading = true,
  }) async {
    final id = ++_runId;
    if (showLoading) _update(ViewState.loading, null);
    final result = await action();
    if (id != _runId) return;
    switch (result) {
      case Ok<void>():
        _update(ViewState.ready, null);
      case Err<void>(:final error):
        _update(ViewState.error, error);
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _update(ViewState state, AppError? error) {
    if (_disposed) return;
    _state = state;
    _error = error;
    notifyListeners();
  }
}
