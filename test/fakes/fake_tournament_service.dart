import 'dart:async';

import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/services/tournament_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [TournamentService]. [generatePlayoffBracket] returns [matchesCreated], or [error] when it is set; [gate], when
/// set, holds the call until it completes. Every call is recorded in [recorder] as `generatePlayoffBracket` with args `[leagueId]`.
class FakeTournamentService implements TournamentService {
  final CallRecorder recorder = CallRecorder();

  AppError? error;
  int matchesCreated = 0;
  Completer<void>? gate;

  @override
  Future<Result<int>> generatePlayoffBracket(String leagueId) async {
    recorder.record('generatePlayoffBracket', [leagueId]);
    if (gate != null) await gate!.future;
    if (error != null) return Err(error!);
    return Ok(matchesCreated);
  }
}
