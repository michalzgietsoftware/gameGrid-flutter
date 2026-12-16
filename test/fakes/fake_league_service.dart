import 'dart:async';

import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_summary.dart';
import 'package:game_grid/services/league_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [LeagueService] that applies the same owner and state rules as the Supabase service:
/// only leagues of [userId] are visible, archived leagues are hidden from [listMine], archive refuses
/// PLANNED leagues and delete refuses leagues that are not PLANNED (Conflict kinds, as S23).
///
/// Set [listMineError] and the other `*Error` fields to make a method fail with that [AppError].
/// Every call is recorded in [recorder].
class FakeLeagueService implements LeagueService {
  FakeLeagueService({
    this.userId = 'user-1',
    List<League>? leagues,
    DateTime Function()? now,
  }) : leagues = leagues ?? <League>[],
       _now = now ?? (() => DateTime.utc(2026, 12, 7, 12));

  final CallRecorder recorder = CallRecorder();

  /// The signed-in owner. Rows of other users are kept but never returned.
  String userId;

  /// Every league, including other users' and archived ones.
  final List<League> leagues;

  final DateTime Function() _now;
  int _nextId = 1;

  AppError? listMineError;
  AppError? getMineError;
  AppError? getPublicError;
  AppError? createError;
  AppError? archiveError;
  AppError? transitionError;
  AppError? deleteError;
  AppError? setPublicError;
  AppError? updateStartDateError;

  /// When set, [updateStartDate] waits for this completer before it answers (holds a request in flight).
  Completer<void>? updateStartDateGate;

  /// When set, [setPublic] waits for this completer before it answers (holds a request in flight).
  Completer<void>? setPublicGate;

  @override
  Future<Result<GroupedLeagues>> listMine() async {
    recorder.record('listMine');
    if (listMineError != null) return Err(listMineError!);
    final mine =
        leagues
            .where((l) => l.userId == userId && l.archivedAt == null)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return Ok(
      GroupedLeagues.fromList(
        mine.map(
          (l) => LeagueSummary(
            id: l.id,
            name: l.name,
            seasonName: l.seasonName,
            createdAt: l.createdAt,
            status: l.status,
            startDate: l.startDate,
            isPublic: l.isPublic,
            version: l.version,
          ),
        ),
      ),
    );
  }

  @override
  Future<Result<League>> getMine(String leagueId) async {
    recorder.record('getMine', [leagueId]);
    if (getMineError != null) return Err(getMineError!);
    // A league the caller is a member of (S133): its own leagues, or one with a role set on the fake.
    final index = leagues.indexWhere(
      (l) => l.id == leagueId && (l.userId == userId || l.myRole != null),
    );
    return index == -1 ? const Err(NotFound()) : Ok(leagues[index]);
  }

  /// Public read (S45): any user, signed in or not; a private league is NotFound.
  @override
  Future<Result<League>> getPublic(String leagueId) async {
    recorder.record('getPublic', [leagueId]);
    if (getPublicError != null) return Err(getPublicError!);
    final index = leagues.indexWhere((l) => l.id == leagueId);
    if (index == -1 || !leagues[index].isPublic) return const Err(NotFound());
    return Ok(leagues[index]);
  }

  @override
  Future<Result<League>> create(CreateLeagueInput input) async {
    recorder.record('create', [input]);
    if (createError != null) return Err(createError!);
    final now = _now();
    final league = League(
      id: 'league-${_nextId++}',
      userId: userId,
      name: input.name,
      seasonName: input.seasonName,
      status: LeagueStatus.planned,
      startDate: input.startDate,
      isPublic: input.isPublic,
      createdAt: now,
      updatedAt: now,
      version: 1,
    );
    leagues.add(league);
    return Ok(league);
  }

  /// Compare-and-set on [expectedVersion] (S24): a stale version is refused and nothing is written.
  /// A write bumps the version, as the database trigger does.
  @override
  Future<Result<void>> archive(String leagueId, int expectedVersion) async {
    recorder.record('archive', [leagueId, expectedVersion]);
    if (archiveError != null) return Err(archiveError!);
    final index = _indexOwned(leagueId);
    if (index == null) return const Err(NotFound());
    final league = leagues[index];
    if (league.version != expectedVersion) {
      return const Err(Conflict(ConflictKind.versionMismatch));
    }
    if (league.status == LeagueStatus.planned) {
      return const Err(Conflict(ConflictKind.leagueStateForbidsArchive));
    }
    leagues[index] = league.copyWith(
      archivedAt: _now(),
      version: league.version + 1,
    );
    return const Ok<void>(null);
  }

  /// Mirrors `transition_league_status_safe` (S24): stale version, same status and backward moves are
  /// refused; otherwise the status changes, the version is bumped and the new version is returned.
  @override
  Future<Result<int>> transitionStatus(
    String leagueId,
    int expectedVersion,
    LeagueStatus to,
  ) async {
    recorder.record('transitionStatus', [leagueId, expectedVersion, to]);
    if (transitionError != null) return Err(transitionError!);
    final index = _indexOwned(leagueId);
    if (index == null) return const Err(NotFound());
    final league = leagues[index];
    if (league.version != expectedVersion) {
      return const Err(Conflict(ConflictKind.versionMismatch));
    }
    if (league.status == to) {
      return const Err(Conflict(ConflictKind.invalidStatusTransition));
    }
    if ((league.status == LeagueStatus.started && to == LeagueStatus.planned) ||
        (league.status == LeagueStatus.finished &&
            (to == LeagueStatus.planned || to == LeagueStatus.started))) {
      return const Err(Conflict(ConflictKind.invalidStatusTransition));
    }
    final next = league.version + 1;
    leagues[index] = league.copyWith(status: to, version: next);
    return Ok(next);
  }

  @override
  Future<Result<void>> delete(String leagueId) async {
    recorder.record('delete', [leagueId]);
    if (deleteError != null) return Err(deleteError!);
    final index = _indexOwned(leagueId);
    if (index == null) return const Err(NotFound());
    if (leagues[index].status != LeagueStatus.planned) {
      return const Err(Conflict(ConflictKind.leagueStateForbidsDelete));
    }
    leagues.removeAt(index);
    return const Ok<void>(null);
  }

  /// Sets `is_public` on an owned league (S87). Unknown or other users' leagues are NotFound.
  @override
  Future<Result<League>> setPublic(String leagueId, bool isPublic) async {
    recorder.record('setPublic', [leagueId, isPublic]);
    final gate = setPublicGate;
    if (gate != null) await gate.future;
    if (setPublicError != null) return Err(setPublicError!);
    final index = _indexOwned(leagueId);
    if (index == null) return const Err(NotFound());
    leagues[index] = leagues[index].copyWith(isPublic: isPublic);
    return Ok(leagues[index]);
  }

  int? _indexOwned(String leagueId) {
    final index = leagues.indexWhere(
      (l) => l.id == leagueId && l.userId == userId,
    );
    return index == -1 ? null : index;
  }

  /// Mirrors the start date guard (S132): only a PLANNED league may change its date. The owner check is
  /// dropped here, as in the service (RLS decides for admins).
  @override
  Future<Result<League>> updateStartDate(
    String leagueId,
    DateTime startDate,
  ) async {
    recorder.record('updateStartDate', [leagueId, startDate]);
    final gate = updateStartDateGate;
    if (gate != null) await gate.future;
    if (updateStartDateError != null) return Err(updateStartDateError!);
    final index = leagues.indexWhere((l) => l.id == leagueId);
    if (index == -1) return const Err(NotFound());
    final league = leagues[index];
    if (league.status != LeagueStatus.planned) {
      return const Err(
        Conflict(ConflictKind.leagueStateForbidsStartDateChange),
      );
    }
    leagues[index] = league.copyWith(startDate: startDate);
    return Ok(leagues[index]);
  }
}
