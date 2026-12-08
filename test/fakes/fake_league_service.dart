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
  AppError? deleteError;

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
          ),
        ),
      ),
    );
  }

  @override
  Future<Result<League>> getMine(String leagueId) async {
    recorder.record('getMine', [leagueId]);
    if (getMineError != null) return Err(getMineError!);
    final league = _ownedById(leagueId);
    return league == null ? const Err(NotFound()) : Ok(league);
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

  @override
  Future<Result<void>> archive(String leagueId) async {
    recorder.record('archive', [leagueId]);
    if (archiveError != null) return Err(archiveError!);
    final index = _indexOwned(leagueId);
    if (index == null) return const Err(NotFound());
    if (leagues[index].status == LeagueStatus.planned) {
      return const Err(Conflict(ConflictKind.leagueStateForbidsArchive));
    }
    leagues[index] = leagues[index].copyWith(archivedAt: _now());
    return const Ok<void>(null);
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

  League? _ownedById(String leagueId) {
    final index = _indexOwned(leagueId);
    return index == null ? null : leagues[index];
  }

  int? _indexOwned(String leagueId) {
    final index = leagues.indexWhere(
      (l) => l.id == leagueId && l.userId == userId,
    );
    return index == -1 ? null : index;
  }
}
