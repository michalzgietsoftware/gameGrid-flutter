import 'dart:async';

import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/services/schedule_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [ScheduleService]. Returns [matchesCreated] for a success, or [error] when it is set.
/// [gate], when set, holds the call until it completes, so a test can observe the in-flight state.
/// Every call is recorded in [recorder] as `generate`.
class FakeScheduleService implements ScheduleService {
  final CallRecorder recorder = CallRecorder();

  AppError? error;
  int matchesCreated = 0;
  Completer<void>? gate;

  @override
  Future<Result<int>> generate(String leagueId) async {
    recorder.record('generate', [leagueId]);
    if (gate != null) await gate!.future;
    if (error != null) return Err(error!);
    return Ok(matchesCreated);
  }
}
