import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league_invitation.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/services/invitation_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [InvitationService] (S61). [invite] adds a pending invitation unless the address is already
/// pending for the league (`Conflict(invitationDuplicatePending)`) or is in [membersEmails] (`Conflict(
/// alreadyMember)`). [revoke] removes a pending invitation; an unknown id is NotFound.
///
/// Set [inviteError], [listError] or [revokeError] to make that method fail with the given [AppError].
/// Every call is recorded in [recorder].
class FakeInvitationService implements InvitationService {
  FakeInvitationService({
    List<LeagueInvitation>? invitations,
    Set<String>? membersEmails,
    this.now,
  }) : invitations = invitations ?? <LeagueInvitation>[],
       membersEmails = membersEmails ?? <String>{};

  final CallRecorder recorder = CallRecorder();

  /// Pending invitations of every league, as the table would list them.
  final List<LeagueInvitation> invitations;

  /// Lower-case addresses of current members, for the already-member refusal.
  final Set<String> membersEmails;

  /// The instant used for the invitations created here (null uses the real clock).
  final DateTime? now;

  AppError? inviteError;
  AppError? listError;
  AppError? revokeError;

  int _seq = 0;

  @override
  Future<Result<void>> invite(
    String leagueId,
    String email,
    LeagueRole role,
  ) async {
    recorder.record('invite', [leagueId, email, role]);
    if (inviteError != null) return Err(inviteError!);
    final address = email.trim().toLowerCase();
    if (membersEmails.contains(address)) {
      return const Err(Conflict(ConflictKind.alreadyMember));
    }
    final duplicate = invitations.any(
      (i) => i.email == address && !i.isExpired(_clock()),
    );
    if (duplicate) {
      return const Err(Conflict(ConflictKind.invitationDuplicatePending));
    }
    _seq += 1;
    final created = _clock();
    invitations.add(
      LeagueInvitation(
        id: 'inv-$_seq',
        email: address,
        role: role,
        createdAt: created,
        expiresAt: created.add(const Duration(days: 7)),
      ),
    );
    return const Ok<void>(null);
  }

  @override
  Future<Result<List<LeagueInvitation>>> listPending(String leagueId) async {
    recorder.record('listPending', [leagueId]);
    if (listError != null) return Err(listError!);
    return Ok(List.of(invitations.reversed));
  }

  @override
  Future<Result<void>> revoke(String invitationId) async {
    recorder.record('revoke', [invitationId]);
    if (revokeError != null) return Err(revokeError!);
    final index = invitations.indexWhere((i) => i.id == invitationId);
    if (index < 0) return const Err(NotFound());
    invitations.removeAt(index);
    return const Ok<void>(null);
  }

  DateTime _clock() => now ?? DateTime.now();
}
