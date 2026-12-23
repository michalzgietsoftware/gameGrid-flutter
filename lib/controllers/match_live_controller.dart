import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/match_display_status.dart';
import '../domain/match_qr_payload.dart';
import '../domain/result.dart';
import '../models/match_live.dart';
import '../models/referee_invite.dart';
import '../services/match_live_service.dart';
import 'match_detail_controller.dart';

/// Starts a repeating timer that calls [onTick]. The default is `Timer.periodic`; tests pass a fake, so
/// no test waits on real time.
typedef PollScheduler = Timer Function(
  Duration interval,
  void Function() onTick,
);

Timer _periodicTimer(Duration interval, void Function() onTick) =>
    Timer.periodic(interval, (_) => onTick());

/// Live state of the match page (S86): the `match_live` row, the owner's referee invite and abort, and
/// the 10 s poll that keeps a public or owner page current.
///
/// Composed with the page's [MatchDetailController], which owns the match and the league: this
/// controller reads the display status and the owner check from it and asks it to refresh. The page
/// creates both and disposes both.
///
/// Polling: [startLivePolling] refreshes at once and then every [pollInterval]. Each tick refreshes the
/// detail (so a started match flips to live), then reads the live row only while the match is live. A tick
/// that finds the match FINISHED stops the timer. [stopLivePolling] (the page calls it when the app is
/// hidden) and [dispose] cancel the timer. A tick never overlaps the one before it.
class MatchLiveController extends ChangeNotifier {
  MatchLiveController(
    this._service,
    this.detail, {
    required this.siteUrl,
    this.pollInterval = const Duration(seconds: 10),
    PollScheduler? schedule,
  }) : _schedule = schedule ?? _periodicTimer;

  final MatchLiveService _service;

  /// The page's match controller: match, league, owner check and the silent refresh.
  final MatchDetailController detail;

  /// `SITE_URL`. The referee QR is built from it, so an empty value means no referee code.
  final String siteUrl;

  final Duration pollInterval;
  final PollScheduler _schedule;

  /// The live row of the match, null when it is not live (or not loaded yet). The page listens to it.
  final ValueNotifier<MatchLive?> live = ValueNotifier<MatchLive?>(null);

  /// True while a referee result of the match awaits the owner's decision (S107): the public page shows
  /// the "awaiting confirmation" label. Read with the live row, only while the match is live.
  final ValueNotifier<bool> awaitingConfirmation = ValueNotifier<bool>(false);

  Timer? _timer;
  bool _pollInFlight = false;
  bool _disposed = false;

  RefereeInvite? _invite;
  String? _refereeQrData;
  AppError? _inviteError;
  bool _inviteInFlight = false;
  bool _abortInFlight = false;
  AppError? _abortError;

  /// The display status of the loaded match, or null while no match is loaded.
  MatchDisplayStatus? get displayStatus {
    final match = detail.detail?.match;
    return match == null ? null : matchDisplayStatus(match);
  }

  /// True while the poll timer runs.
  bool get isPolling => _timer != null;

  /// Owner and not started: the referee code may be created (S86 rule `isOwner && SCHEDULED`).
  bool get showRefereeQr =>
      detail.isOwner && displayStatus == MatchDisplayStatus.scheduled;

  /// [showRefereeQr] and a `SITE_URL` to build the link from. The page shows the referee block with this.
  bool get canShowRefereeQr => showRefereeQr && siteUrl.isNotEmpty;

  /// The invite of the last [showRefereeQrCode] call, or null.
  RefereeInvite? get invite => _invite;

  /// The v2 referee URL built from [invite], or null (no invite, or none could be built).
  String? get refereeQrData => _refereeQrData;

  /// The error of the last failed [showRefereeQrCode], or null.
  AppError? get inviteError => _inviteError;

  bool get isCreatingInvite => _inviteInFlight;

  /// The error of the last failed [abortLive], or null.
  AppError? get abortError => _abortError;

  bool get isAborting => _abortInFlight;

  /// Creates a referee invite and builds its v2 URL. Does nothing when [canShowRefereeQr] is false or a
  /// request is already in flight. A failure is kept in [inviteError]; the page offers a retry.
  Future<void> showRefereeQrCode() async {
    if (!canShowRefereeQr || _inviteInFlight) return;
    _inviteInFlight = true;
    _inviteError = null;
    _notify();
    final result = await _service.createRefereeInvite(detail.matchId);
    if (_disposed) return;
    _inviteInFlight = false;
    switch (result) {
      case Ok<RefereeInvite>(:final value):
        final url = _refereeUrl(value.token);
        _invite = url == null ? null : value;
        _refereeQrData = url;
        _inviteError = url == null
            ? const Unknown('referee token is not base64url')
            : null;
      case Err<RefereeInvite>(:final error):
        _invite = null;
        _refereeQrData = null;
        _inviteError = error;
    }
    _notify();
  }

  String? _refereeUrl(String token) {
    try {
      return matchQrPayloadV2(siteUrl, detail.matchId, token);
    } on ArgumentError {
      return null;
    }
  }

  /// Owner only, while live: undoes a mistaken start. The live row and the invite are cleared at once,
  /// then the detail is refreshed so the page flips back to scheduled. Returns the service result.
  ///
  /// A non-owner gets `Forbidden` and a match that is not live gets `Conflict(matchNotStarted)`, both
  /// without a call. A second call while one is in flight returns `Conflict(businessRuleViolation)`.
  Future<Result<void>> abortLive() async {
    if (!detail.isOwner) return const Err<void>(Forbidden());
    if (displayStatus != MatchDisplayStatus.live) {
      return const Err<void>(Conflict(ConflictKind.matchNotStarted));
    }
    if (_abortInFlight) {
      return const Err<void>(Conflict(ConflictKind.businessRuleViolation));
    }
    _abortInFlight = true;
    _abortError = null;
    _notify();
    final result = await _service.abortLiveMatch(detail.matchId);
    if (_disposed) return result;
    _abortInFlight = false;
    switch (result) {
      case Ok<void>():
        live.value = null;
        _invite = null;
        _refereeQrData = null;
        _inviteError = null;
        _notify();
        await detail.refresh();
      case Err<void>(:final error):
        _abortError = error;
        _notify();
    }
    return result;
  }

  /// Starts polling (see the class comment). A second call while running does nothing. Called by the
  /// page after the first load, and again when the app comes back to the foreground.
  void startLivePolling() {
    if (_disposed || _timer != null) return;
    _timer = _schedule(pollInterval, _onTimer);
    unawaited(_tick());
  }

  /// Stops the poll timer. A tick already in flight finishes and changes nothing after dispose.
  void stopLivePolling() {
    _timer?.cancel();
    _timer = null;
  }

  void _onTimer() => unawaited(_tick());

  Future<void> _tick() async {
    if (_disposed || _pollInFlight) return;
    // No loaded match (the first load failed or is still running): nothing to poll.
    if (detail.detail == null) {
      stopLivePolling();
      return;
    }
    _pollInFlight = true;
    try {
      await detail.refresh();
      if (_disposed) return;
      final status = displayStatus;
      if (status == MatchDisplayStatus.finished) {
        stopLivePolling();
        live.value = null;
        awaitingConfirmation.value = false;
        return;
      }
      if (status != MatchDisplayStatus.live) {
        live.value = null;
        awaitingConfirmation.value = false;
        return;
      }
      final result = await _service.getLive(detail.matchId);
      if (_disposed) return;
      // A failed read keeps the last live row on screen; the next tick tries again.
      if (result case Ok<MatchLive?>(:final value)) live.value = value;
      final awaiting = await _service.isAwaitingConfirmation(detail.matchId);
      if (_disposed) return;
      if (awaiting case Ok<bool>(:final value)) {
        awaitingConfirmation.value = value;
      }
    } finally {
      _pollInFlight = false;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopLivePolling();
    live.dispose();
    awaitingConfirmation.dispose();
    super.dispose();
  }
}
