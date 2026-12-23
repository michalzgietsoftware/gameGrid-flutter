import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/my_referee_assignment.dart';
import 'package:game_grid/services/match_referee_service.dart';

import 'fake_supabase_helpers.dart';

/// Scriptable [MatchRefereeService] for controller and page tests (S64).
///
/// [rows] is what [listForLeague] returns (one entry per match). [assign] stores a pending row for the user
/// (name and avatar null, as the RPC returns them) and refuses a match that already has an active row;
/// [unassign] turns the active row into revoked. [capability] is the referee role of the signed-in user.
/// Set an `*Error` field to make that method fail. Every call is recorded in [recorder].
class FakeMatchRefereeService implements MatchRefereeService {
  FakeMatchRefereeService({
    List<MatchReferee>? rows,
    this.capability = false,
    CallRecorder? recorder,
  }) : rows = rows ?? <MatchReferee>[],
       recorder = recorder ?? CallRecorder();

  final CallRecorder recorder;

  /// The assignments [listForLeague] returns, one per match.
  List<MatchReferee> rows;

  /// The referee role of the signed-in user.
  bool capability;

  AppError? listError;
  AppError? assignError;
  AppError? unassignError;
  AppError? capabilityError;
  AppError? setCapabilityError;
  AppError? myAssignmentsError;
  AppError? respondError;

  /// The rows [myAssignments] returns (the signed-in referee's list).
  List<MyRefereeAssignment> myRows = <MyRefereeAssignment>[];

  @override
  Future<Result<List<MatchReferee>>> listForLeague(String leagueId) async {
    recorder.record('listForLeague', [leagueId]);
    if (listError != null) return Err(listError!);
    return Ok(List.of(rows));
  }

  @override
  Future<Result<MatchReferee>> assign(
    String matchId,
    String refereeUserId,
  ) async {
    recorder.record('assign', [matchId, refereeUserId]);
    if (assignError != null) return Err(assignError!);
    final busy = rows.any((r) => r.matchId == matchId && r.status.isActive);
    if (busy) return const Err(Conflict(ConflictKind.matchAlreadyHasReferee));
    final row = MatchReferee(
      matchId: matchId,
      userId: refereeUserId,
      status: RefereeStatus.pending,
    );
    rows = [...rows.where((r) => r.matchId != matchId), row];
    return Ok(row);
  }

  @override
  Future<Result<void>> unassign(String matchId) async {
    recorder.record('unassign', [matchId]);
    if (unassignError != null) return Err(unassignError!);
    rows = [
      for (final r in rows)
        r.matchId == matchId && r.status.isActive
            ? MatchReferee(
                matchId: r.matchId,
                userId: r.userId,
                displayName: r.displayName,
                avatarUrl: r.avatarUrl,
                status: RefereeStatus.revoked,
              )
            : r,
    ];
    return okVoid();
  }

  @override
  Future<Result<bool>> hasRefereeCapability() async {
    recorder.record('hasRefereeCapability');
    if (capabilityError != null) return Err(capabilityError!);
    return Ok(capability);
  }

  @override
  Future<Result<void>> setRefereeCapability(bool on) async {
    recorder.record('setRefereeCapability', [on]);
    if (setCapabilityError != null) return Err(setCapabilityError!);
    capability = on;
    return okVoid();
  }

  @override
  Future<Result<List<MyRefereeAssignment>>> myAssignments() async {
    recorder.record('myAssignments');
    if (myAssignmentsError != null) return Err(myAssignmentsError!);
    return Ok(List.of(myRows));
  }

  /// Accepting keeps the row as confirmed; declining removes it from the list (the database hides
  /// declined rows from `my_referee_assignments`).
  @override
  Future<Result<void>> respond(String matchId, {required bool accept}) async {
    recorder.record('respond', [matchId, accept]);
    if (respondError != null) return Err(respondError!);
    myRows = [
      for (final r in myRows)
        if (r.matchId != matchId)
          r
        else if (accept)
          MyRefereeAssignment(
            matchId: r.matchId,
            leagueName: r.leagueName,
            seasonName: r.seasonName,
            homeTeamName: r.homeTeamName,
            awayTeamName: r.awayTeamName,
            scheduledAt: r.scheduledAt,
            status: RefereeStatus.confirmed,
          ),
    ];
    return okVoid();
  }
}
