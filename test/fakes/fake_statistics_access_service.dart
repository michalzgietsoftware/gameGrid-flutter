import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/statistics_grant.dart';
import 'package:game_grid/services/statistics_access_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [StatisticsAccessService]. [registered] maps an e-mail to the display name of a registered
/// user (an address not in it is `Conflict(statsUserNotFound)`). [implicitReaders] are the managers and
/// statisticians, who answer `Conflict(statsAlreadyHasAccess)` to a grant when their user id is in
/// [registered] as well. Every call is recorded; set the `*Error` fields to fail a method.
class FakeStatisticsAccessService implements StatisticsAccessService {
  FakeStatisticsAccessService({
    List<StatisticsGrant>? grants,
    List<ImplicitStatisticsReader>? implicitReaders,
    List<StatisticsMatch>? matches,
    List<MyStatisticsGrant>? myGrants,
    Map<String, ({String userId, String? name})>? registered,
  }) : grants = grants ?? <StatisticsGrant>[],
       implicitReaders = implicitReaders ?? <ImplicitStatisticsReader>[],
       matches = matches ?? <StatisticsMatch>[],
       myGrantRows = myGrants ?? <MyStatisticsGrant>[],
       registered = registered ?? {};

  final CallRecorder recorder = CallRecorder();

  final List<StatisticsGrant> grants;
  final List<ImplicitStatisticsReader> implicitReaders;
  final List<StatisticsMatch> matches;
  final List<MyStatisticsGrant> myGrantRows;

  /// Lower-case e-mail to the registered user it belongs to.
  final Map<String, ({String userId, String? name})> registered;

  AppError? listError;
  AppError? implicitError;
  AppError? grantError;
  AppError? revokeError;
  AppError? myGrantsError;
  AppError? matchesError;

  int _nextId = 1;

  @override
  Future<Result<List<StatisticsGrant>>> list(String teamProfileId) async {
    recorder.record('list', [teamProfileId]);
    if (listError != null) return Err(listError!);
    return Ok(List.of(grants));
  }

  @override
  Future<Result<List<ImplicitStatisticsReader>>> listImplicit(
    String teamProfileId,
  ) async {
    recorder.record('listImplicit', [teamProfileId]);
    if (implicitError != null) return Err(implicitError!);
    return Ok(List.of(implicitReaders));
  }

  @override
  Future<Result<StatisticsGrant>> grant(
    String teamProfileId, {
    required String email,
    String? matchId,
  }) async {
    recorder.record('grant', [teamProfileId, email, matchId]);
    if (grantError != null) return Err(grantError!);
    final user = registered[email.trim().toLowerCase()];
    if (user == null) {
      return const Err(Conflict(ConflictKind.statsUserNotFound));
    }
    final isImplicit = implicitReaders.any((r) => r.userId == user.userId);
    final isGranted = grants.any(
      (g) => g.userDisplayName == user.name && g.matchId == matchId,
    );
    if (isImplicit || isGranted) {
      return const Err(Conflict(ConflictKind.statsAlreadyHasAccess));
    }
    final grant = StatisticsGrant(
      id: 'grant-${_nextId++}',
      userDisplayName: user.name,
      matchId: matchId,
      grantedAt: DateTime.utc(2027, 1, 2, 10),
    );
    grants.add(grant);
    return Ok(grant);
  }

  @override
  Future<Result<void>> revoke(String grantId) async {
    recorder.record('revoke', [grantId]);
    if (revokeError != null) return Err(revokeError!);
    grants.removeWhere((g) => g.id == grantId);
    myGrantRows.removeWhere((g) => g.id == grantId);
    return okVoid();
  }

  @override
  Future<Result<List<MyStatisticsGrant>>> myGrants() async {
    recorder.record('myGrants');
    if (myGrantsError != null) return Err(myGrantsError!);
    return Ok(List.of(myGrantRows));
  }

  @override
  Future<Result<List<StatisticsMatch>>> listMatches(
    String teamProfileId,
  ) async {
    recorder.record('listMatches', [teamProfileId]);
    if (matchesError != null) return Err(matchesError!);
    return Ok(List.of(matches));
  }
}
