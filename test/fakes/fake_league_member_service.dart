import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/services/league_member_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [LeagueMemberService]. The memberships are kept per league; a method on a membership
/// that does not exist is NotFound, and every method without a [userId] is Unauthenticated. Like the
/// Supabase service it applies no role rules: the database and `LeagueRules` own those.
///
/// [userIdsByEmail] stands for the confirmed accounts (keys are lower-case, trimmed addresses):
/// [addByEmail] with an address not in it is `Conflict(userNotFound)`, with a current member
/// `Conflict(alreadyMember)`. The owner row is refused by [changeRole] and [remove] like the RPCs do.
///
/// Set [listError] and the other `*Error` fields to make a method fail with that [AppError].
/// Every call is recorded in [recorder].
class FakeLeagueMemberService implements LeagueMemberService {
  FakeLeagueMemberService({
    this.userId = 'user-1',
    Map<String, List<LeagueMember>>? membersByLeague,
    Map<String, String>? userIdsByEmail,
  }) : membersByLeague = membersByLeague ?? <String, List<LeagueMember>>{},
       userIdsByEmail = userIdsByEmail ?? <String, String>{};

  final CallRecorder recorder = CallRecorder();

  /// The signed-in user. Null means no session.
  String? userId;

  /// Members of each league, keyed by league id, oldest membership first.
  final Map<String, List<LeagueMember>> membersByLeague;

  /// Confirmed accounts: lower-case, trimmed e-mail address to user id.
  final Map<String, String> userIdsByEmail;

  AppError? listError;
  AppError? addError;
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
  Future<Result<void>> addByEmail(
    String leagueId,
    String email,
    LeagueRole role,
  ) async {
    recorder.record('addByEmail', [leagueId, email, role]);
    if (userId == null) return const Err(Unauthenticated());
    if (addError != null) return Err(addError!);
    final id = userIdsByEmail[email.trim().toLowerCase()];
    if (id == null) return const Err(Conflict(ConflictKind.userNotFound));
    if (_indexOf(leagueId, id) != -1) {
      return const Err(Conflict(ConflictKind.alreadyMember));
    }
    membersByLeague
        .putIfAbsent(leagueId, () => <LeagueMember>[])
        .add(LeagueMember(userId: id, role: role));
    return const Ok<void>(null);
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
    if (current.role == LeagueRole.owner) {
      return const Err(Conflict(ConflictKind.ownerRowLocked));
    }
    membersByLeague[leagueId]![index] = LeagueMember(
      userId: current.userId,
      email: current.email,
      fullName: current.fullName,
      joinedAt: current.joinedAt,
      role: role,
    );
    return const Ok<void>(null);
  }

  @override
  Future<Result<void>> remove(String leagueId, String userId) async {
    recorder.record('remove', [leagueId, userId]);
    if (this.userId == null) return const Err(Unauthenticated());
    if (removeError != null) return Err(removeError!);
    if (_isOwner(leagueId, userId)) {
      return const Err(Conflict(ConflictKind.ownerRowLocked));
    }
    return _delete(leagueId, userId);
  }

  @override
  Future<Result<void>> leave(String leagueId) async {
    recorder.record('leave', [leagueId]);
    final me = userId;
    if (me == null) return const Err(Unauthenticated());
    if (leaveError != null) return Err(leaveError!);
    if (_isOwner(leagueId, me)) return const Err(Forbidden());
    return _delete(leagueId, me);
  }

  Result<void> _delete(String leagueId, String userId) {
    final index = _indexOf(leagueId, userId);
    if (index == -1) return const Err(NotFound());
    membersByLeague[leagueId]!.removeAt(index);
    return const Ok<void>(null);
  }

  bool _isOwner(String leagueId, String userId) {
    final index = _indexOf(leagueId, userId);
    return index != -1 &&
        membersByLeague[leagueId]![index].role == LeagueRole.owner;
  }

  int _indexOf(String leagueId, String userId) =>
      (membersByLeague[leagueId] ?? const <LeagueMember>[]).indexWhere(
        (m) => m.userId == userId,
      );
}
