import 'dart:async';

import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/result_policy.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';
import 'package:game_grid/models/result_input.dart';
import 'package:game_grid/models/result_proposal.dart';
import 'package:game_grid/services/match_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [MatchService]. Returns [matches] (filtered by status, ordered by kick-off time), or
/// [listError] when it is set. [gate], when set, holds the call until it completes, so a test can
/// observe the loading state. [detailResult] answers `getDetail`. Every call is recorded in [recorder]
/// as `listByLeague`, `getDetail` or `submitResult` (arguments: leagueId, matchId, input,
/// allowOverwrite).
class FakeMatchService implements MatchService {
  FakeMatchService({List<Match>? matches}) : matches = matches ?? <Match>[];

  final CallRecorder recorder = CallRecorder();

  /// Every match; a match carries no league id, so the fake answers for any league.
  final List<Match> matches;

  AppError? listError;
  Completer<void>? gate;

  /// Answer of every `getDetail` call. Null means NotFound (no detail is stored in this fake).
  Result<MatchDetail>? detailResult;

  /// Answer of the next `submitResult` call. Null means: the stored match is updated with the input
  /// (FINISHED, scores), or NotFound when no match has that id.
  Result<Match>? submitResultResult;

  @override
  Future<Result<List<Match>>> listByLeague(
    String leagueId, {
    MatchStatus? status,
  }) async {
    recorder.record('listByLeague', [leagueId, status]);
    if (gate != null) await gate!.future;
    if (listError != null) return Err(listError!);
    final rows =
        matches.where((m) => status == null || m.status == status).toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return Ok(rows);
  }

  @override
  Future<Result<MatchDetail>> getDetail(String matchId) async {
    recorder.record('getDetail', [matchId]);
    return detailResult ?? const Err(NotFound());
  }

  @override
  Future<Result<Match>> submitResult(
    String leagueId,
    String matchId,
    ResultInput input, {
    bool allowOverwrite = kAllowResultOverwrite,
  }) async {
    recorder.record('submitResult', [leagueId, matchId, input, allowOverwrite]);
    if (submitResultResult != null) return submitResultResult!;
    final index = matches.indexWhere((m) => m.id == matchId);
    if (index < 0) return const Err(NotFound());
    final current = matches[index];
    final updated = Match(
      id: current.id,
      scheduledAt: current.scheduledAt,
      status: MatchStatus.finished,
      homeTeam: current.homeTeam,
      awayTeam: current.awayTeam,
      homeScore: input.homeScore,
      awayScore: input.awayScore,
      setScores: input.setScores ?? current.setScores,
    );
    matches[index] = updated;
    return Ok(updated);
  }

  /// Answer of the next `correctResult` call. Null means: the stored match takes the input scores
  /// (FINISHED), or NotFound when no match has that id.
  Result<Match>? correctResultResult;

  @override
  Future<Result<Match>> correctResult(
    String leagueId,
    String matchId,
    ResultInput input, {
    required String reason,
  }) async {
    recorder.record('correctResult', [leagueId, matchId, input, reason]);
    if (correctResultResult != null) return correctResultResult!;
    final index = matches.indexWhere((m) => m.id == matchId);
    if (index < 0) return const Err(NotFound());
    final current = matches[index];
    final updated = Match(
      id: current.id,
      scheduledAt: current.scheduledAt,
      status: MatchStatus.finished,
      homeTeam: current.homeTeam,
      awayTeam: current.awayTeam,
      homeScore: input.homeScore,
      awayScore: input.awayScore,
      setScores: input.setScores ?? current.setScores,
    );
    matches[index] = updated;
    return Ok(updated);
  }

  /// Answer of the next `recordWalkover` call. Null means: the stored match becomes a FINISHED walkover for the winner
  /// (3:0, no set scores), or NotFound when no match has that id.
  Result<Match>? walkoverResult;

  @override
  Future<Result<Match>> recordWalkover(
    String matchId,
    String winnerTeamId,
  ) async {
    recorder.record('recordWalkover', [matchId, winnerTeamId]);
    if (walkoverResult != null) return walkoverResult!;
    final index = matches.indexWhere((m) => m.id == matchId);
    if (index < 0) return const Err(NotFound());
    final current = matches[index];
    final homeWins = current.homeTeam.id == winnerTeamId;
    final updated = Match(
      id: current.id,
      scheduledAt: current.scheduledAt,
      status: MatchStatus.finished,
      homeTeam: current.homeTeam,
      awayTeam: current.awayTeam,
      homeScore: homeWins ? 3 : 0,
      awayScore: homeWins ? 0 : 3,
      walkover: true,
    );
    matches[index] = updated;
    return Ok(updated);
  }

  /// Answer of the next `clearWalkover` call. Null means: the stored match is SCHEDULED again without a result, or
  /// NotFound when no match has that id.
  Result<Match>? clearWalkoverResult;

  @override
  Future<Result<Match>> clearWalkover(
    String matchId, {
    required String reason,
  }) async {
    recorder.record('clearWalkover', [matchId, reason]);
    if (clearWalkoverResult != null) return clearWalkoverResult!;
    final index = matches.indexWhere((m) => m.id == matchId);
    if (index < 0) return const Err(NotFound());
    final current = matches[index];
    final updated = Match(
      id: current.id,
      scheduledAt: current.scheduledAt,
      status: MatchStatus.scheduled,
      homeTeam: current.homeTeam,
      awayTeam: current.awayTeam,
    );
    matches[index] = updated;
    return Ok(updated);
  }

  /// Answer of every `setsToWin` call. Default: best of 5 (3).
  Result<int> setsToWinResult = const Ok<int>(3);

  @override
  Future<Result<int>> setsToWin(String matchId) async {
    recorder.record('setsToWin', [matchId]);
    return setsToWinResult;
  }

  /// Answer of every `proposalFor` call. Default: nothing pending.
  Result<ResultProposal?> proposalResult = const Ok<ResultProposal?>(null);

  /// Answer of every `approveProposal` call.
  Result<void> approveResult = const Ok<void>(null);

  /// Answer of every `rejectProposal` call.
  Result<void> rejectResult = const Ok<void>(null);

  /// Answer of every `pendingProposalMatchIds` call.
  Result<Set<String>> pendingIdsResult = const Ok<Set<String>>(<String>{});

  @override
  Future<Result<ResultProposal?>> proposalFor(String matchId) async {
    recorder.record('proposalFor', [matchId]);
    return proposalResult;
  }

  @override
  Future<Result<void>> approveProposal(String matchId) async {
    recorder.record('approveProposal', [matchId]);
    return approveResult;
  }

  @override
  Future<Result<void>> rejectProposal(String matchId, {String? reason}) async {
    recorder.record('rejectProposal', [matchId, reason]);
    return rejectResult;
  }

  @override
  Future<Result<Set<String>>> pendingProposalMatchIds(String leagueId) async {
    recorder.record('pendingProposalMatchIds', [leagueId]);
    return pendingIdsResult;
  }
}
