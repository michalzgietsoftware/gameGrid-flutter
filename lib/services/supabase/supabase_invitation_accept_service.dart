import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/invitation_acceptance.dart';
import '../error_mapper.dart';
import '../invitation_accept_service.dart';
import '../supabase_provider.dart';

/// [InvitationAcceptService] on top of the S59 RPC `accept_league_invitation` (`rpc()`).
///
/// The RPC returns its refusals as `{error: key}` values, not exceptions (so the attempt is never
/// rolled back); [invitationConflictFor] maps the key. With no user the method returns
/// Unauthenticated without a request. The token is passed in the RPC body only.
class SupabaseInvitationAcceptService implements InvitationAcceptService {
  SupabaseInvitationAcceptService({
    required this.provider,
    required this.currentUserId,
  });

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function() currentUserId;

  static const String _acceptRpc = 'accept_league_invitation';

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
}
