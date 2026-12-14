import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/services/league_member_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [LeagueMemberService]. The memberships are kept per league; a method on a membership
/// that does not exist is NotFound, and every method without a [userId] is Unauthenticated (leave and
/// the other calls need the signed-in user, as in the Supabase service). Like the Supabase service it
/// applies no role rules: RLS and `LeagueRules` own those.
///
/// Set [listError] and the other `*Error` fields to make a method fail with that [AppError].
/// Every call is recorded in [recorder].
class FakeLeagueMemberService implements LeagueMemberService {
  FakeLeagueMemberService({
    this.userId = 'user-1',
    Map<String, List<LeagueMember>>? membersByLeague,
  }) : membersByLeague = membersByLeague ?? <String, List<LeagueMember>>{};

  final CallRecorder recorder = CallRecorder();

  /// The signed-in user. Null means no session.
  String? userId;

  /// Members of each league, keyed by league id, oldest membership first.
  final Map<String, List<LeagueMember>> membersByLeague;

  AppError? listError;
  AppError? changeRoleError;
  AppError? removeError;
  AppError? leaveError;

  @override
  Future<Result<List<LeagueMember>>> list(String leagueId) async {
    recorder.record('list', [leagueId]);
    if (userId == null) return const Err(Unauthenticated());
    if (listError != null) return Err(listError!);
    return Ok(List.of(membersByLeague[leagueId] ?? const <LeagueMember>[]));
  }

  @override
  Future<Result<void>> changeRole(
    String leagueId,
    String userId,
    LeagueRole role,
  ) async {
    recorder.record('changeRole', [leagueId, userId, role]);
    if (this.userId == null) return const Err(Unauthenticated());
    if (changeRoleError != null) return Err(changeRoleError!);
    final index = _indexOf(leagueId, userId);
    if (index == -1) return const Err(NotFound());
    final current = membersByLeague[leagueId]![index];
    membersByLeague[leagueId]![index] = LeagueMember(
      userId: current.userId,
      email: current.email,
      role: role,
    );
    return const Ok<void>(null);
  }

  @override
  Future<Result<void>> remove(String leagueId, String userId) async {
    recorder.record('remove', [leagueId, userId]);
    if (this.userId == null) return const Err(Unauthenticated());
    if (removeError != null) return Err(removeError!);
    return _delete(leagueId, userId);
  }

  @override
  Future<Result<void>> leave(String leagueId) async {
    recorder.record('leave', [leagueId]);
    final me = userId;
    if (me == null) return const Err(Unauthenticated());
    if (leaveError != null) return Err(leaveError!);
    return _delete(leagueId, me);
  }

  Result<void> _delete(String leagueId, String userId) {
    final index = _indexOf(leagueId, userId);
    if (index == -1) return const Err(NotFound());
    membersByLeague[leagueId]!.removeAt(index);
    return const Ok<void>(null);
  }

  int _indexOf(String leagueId, String userId) =>
      (membersByLeague[leagueId] ?? const <LeagueMember>[]).indexWhere(
        (m) => m.userId == userId,
      );
}
