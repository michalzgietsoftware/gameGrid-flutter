import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/invitation_acceptance.dart';
import '../../models/invitation_answer.dart';
import '../../models/my_league_invitation.dart';
import '../error_mapper.dart';
import '../invitation_accept_service.dart';
import '../supabase_provider.dart';

/// [InvitationAcceptService] on top of the S59 RPC `accept_league_invitation` (`rpc()`) and the S142 RPCs
/// `my_league_invitations` and `respond_league_invitation`.
///
/// The RPCs return their refusals as `{error: key}` values, not exceptions (so the attempt is never
/// rolled back); [invitationConflictFor] maps the key, and `not_found` is NotFound. With no user the
/// methods return Unauthenticated without a request. The token is passed in the RPC body only.
class SupabaseInvitationAcceptService implements InvitationAcceptService {
  SupabaseInvitationAcceptService({
    required this.provider,
    required this.currentUserId,
  });

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function() currentUserId;

  static const String _acceptRpc = 'accept_league_invitation';
  static const String _myRpc = 'my_league_invitations';
  static const String _respondRpc = 'respond_league_invitation';

  @override
  Future<Result<InvitationAcceptance>> accept(String token) async {
    if (currentUserId() == null) return const Err(Unauthenticated());
    // An empty link cannot name an invitation: refused here, the database is not asked.
    if (token.isEmpty) {
      return const Err(Conflict(ConflictKind.invitationInvalid));
    }
    try {
      final data = await provider.client.rpc(
        _acceptRpc,
        params: {'p_token': token},
      );
      final json = data as Map<String, dynamic>;
      final key = json['error'] as String?;
      if (key != null) {
        final kind = invitationConflictFor(key);
        if (kind == null) {
          return Err(
            provider.report(Unknown(FormatException('accept result: $key'))),
          );
        }
        return Err(Conflict(kind));
      }
      return Ok(InvitationAcceptance.fromJson(json));
    } catch (e, st) {
      return Err(provider.report(mapInvitationRpcError(e, st)));
    }
  }

  @override
  Future<Result<List<MyLeagueInvitation>>> myInvitations() async {
    if (currentUserId() == null) return const Err(Unauthenticated());
    try {
      final data = await provider.client.rpc(_myRpc);
      final rows = (data as List).cast<Map<String, dynamic>>();
      return Ok(rows.map(MyLeagueInvitation.fromJson).toList(growable: false));
    } catch (e, st) {
      return Err(provider.report(mapInvitationRpcError(e, st)));
    }
  }

  @override
  Future<Result<InvitationAnswer>> respond(
    String invitationId, {
    required bool accept,
  }) async {
    if (currentUserId() == null) return const Err(Unauthenticated());
    try {
      final data = await provider.client.rpc(
        _respondRpc,
        params: {'p_invitation_id': invitationId, 'p_accept': accept},
      );
      final json = data as Map<String, dynamic>;
      final key = json['error'] as String?;
      if (key != null) {
        if (key == 'not_found') return const Err(NotFound());
        final kind = invitationConflictFor(key);
        if (kind == null) {
          return Err(
            provider.report(Unknown(FormatException('respond result: $key'))),
          );
        }
        return Err(Conflict(kind));
      }
      return Ok(InvitationAnswer.fromJson(json));
    } catch (e, st) {
      return Err(provider.report(mapInvitationRpcError(e, st)));
    }
  }
}
