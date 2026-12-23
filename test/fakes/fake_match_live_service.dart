import 'dart:async';

import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match_live.dart';
import 'package:game_grid/models/referee_invite.dart';
import 'package:game_grid/services/match_live_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [MatchLiveService] (S86). [liveResult] answers `getLive`, [inviteResult] answers
/// `createRefereeInvite` and [abortResult] answers `abortLiveMatch`. [liveGate] and [inviteGate] hold
/// the call until completed, so a test can observe in-flight state or overlapping calls. Every call is
/// recorded in [recorder] as `getLive`, `createRefereeInvite` or `abortLiveMatch` with the match id.
class FakeMatchLiveService implements MatchLiveService {
  final CallRecorder recorder = CallRecorder();

  /// Answer of every `getLive` call. Default: not live.
  Result<MatchLive?> liveResult = const Ok<MatchLive?>(null);

  /// Answer of every `createRefereeInvite` call.
  Result<RefereeInvite> inviteResult = Ok(
    RefereeInvite(
      token: 'abcDEF123_-xyzABC0987',
      expiresAt: DateTime.utc(2026, 12, 8, 18, 30),
    ),
  );

  /// Answer of every `abortLiveMatch` call.
  Result<void> abortResult = const Ok<void>(null);

  Completer<void>? liveGate;
  Completer<void>? inviteGate;

  @override
  Future<Result<MatchLive?>> getLive(String matchId) async {
    recorder.record('getLive', [matchId]);
    if (liveGate != null) await liveGate!.future;
    return liveResult;
  }

  /// Answer of every `isAwaitingConfirmation` call. Default: nothing awaits.
  Result<bool> awaitingResult = const Ok<bool>(false);

  @override
  Future<Result<bool>> isAwaitingConfirmation(String matchId) async {
    recorder.record('isAwaitingConfirmation', [matchId]);
    return awaitingResult;
  }

  @override
  Future<Result<RefereeInvite>> createRefereeInvite(String matchId) async {
    recorder.record('createRefereeInvite', [matchId]);
    if (inviteGate != null) await inviteGate!.future;
    return inviteResult;
  }

  @override
  Future<Result<void>> abortLiveMatch(String matchId) async {
    recorder.record('abortLiveMatch', [matchId]);
    return abortResult;
  }
}

/// A [MatchLive] row for tests: the given points and sets on set [currentSet] of match [matchId].
MatchLive fakeLiveRow({
  String matchId = 'm1',
  int rev = 3,
  int currentSet = 2,
  int homePoints = 12,
  int awayPoints = 10,
  int homeSets = 1,
  int awaySets = 0,
}) => MatchLive(
  matchId: matchId,
  rev: rev,
  homeIsTeamA: true,
  currentSet: currentSet,
  homePoints: homePoints,
  awayPoints: awayPoints,
  homeSets: homeSets,
  awaySets: awaySets,
  updatedAt: DateTime.utc(2026, 12, 8, 17, 5),
);
