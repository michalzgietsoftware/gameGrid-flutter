import 'dart:async';

import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/schedule_options.dart';
import 'package:game_grid/services/schedule_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [ScheduleService]. Returns [matchesCreated] for a success, or [error] when it is set.
/// [gate], when set, holds the call until it completes, so a test can observe the in-flight state.
/// Every call is recorded in [recorder] as `generate` with args `[leagueId, options]`; the last
/// options received are also kept in [lastOptions].
class FakeScheduleService implements ScheduleService {
  final CallRecorder recorder = CallRecorder();

  AppError? error;
  int matchesCreated = 0;
  Completer<void>? gate;
  ScheduleOptions? lastOptions;

  @override
  Future<Result<int>> generate(
    String leagueId, {
    required ScheduleOptions options,
  }) async {
    lastOptions = options;
    recorder.record('generate', [leagueId, options]);
    if (gate != null) await gate!.future;
    if (error != null) return Err(error!);
    return Ok(matchesCreated);
  }
}
