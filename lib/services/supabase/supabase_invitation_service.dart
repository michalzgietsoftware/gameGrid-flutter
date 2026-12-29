import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/league_invitation.dart';
import '../../models/league_member.dart';
import '../error_mapper.dart';
import '../invitation_service.dart';
import '../supabase_provider.dart';

/// [InvitationService] (S61): [invite] calls the Edge Function `invite-member` (S60) through
/// `functions.invoke`, which sends the apikey and the user's JWT; [listPending] and [revoke] use the
/// `league_invitations` table under RLS (S59: clients read every column but `token_hash`, and may only
/// set `revoked_at`). Pending means not accepted, not revoked and not declined (S142).
///
/// With no user every method returns Unauthenticated without a request. The client is read on every call.
class SupabaseInvitationService implements InvitationService {
  SupabaseInvitationService({
    required this.provider,
    required this.currentUserId,
  });

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function() currentUserId;

  static const String _inviteFunction = 'invite-member';
  static const String _table = 'league_invitations';

  /// The columns a client may read (no `token_hash`, S59; `declined_at` since S142).
  static const String _columns =
      'id, league_id, email, role, created_at, expires_at, accepted_at, revoked_at, declined_at';

  @override
  Future<Result<void>> invite(
    String leagueId,
    String email,
    LeagueRole role,
  ) async {
    if (currentUserId() == null) return const Err(Unauthenticated());
    try {
      final response = await provider.client.functions.invoke(
        _inviteFunction,
        body: {
          'league_id': leagueId,
          'email': email.trim(),
          'role': role.toJson(),
        },
      );
      if (response.status >= 200 && response.status < 300) {
        return const Ok<void>(null);
      }
      return Err(
        provider.report(
          Unknown(FormatException('invite-member status ${response.status}')),
        ),
      );
    } on FunctionException catch (e, st) {
      return Err(provider.report(mapInviteFunctionError(e, st)));
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<List<LeagueInvitation>>> listPending(String leagueId) async {
    if (currentUserId() == null) return const Err(Unauthenticated());
    try {
      final rows = await provider.client
          .from(_table)
          .select(_columns)
          .eq('league_id', leagueId)
          .filter('accepted_at', 'is', null)
          .filter('revoked_at', 'is', null)
          .filter('declined_at', 'is', null)
          .order('created_at', ascending: false);
      final list = (rows as List).cast<Map<String, dynamic>>();
      return Ok(list.map(LeagueInvitation.fromJson).toList());
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> revoke(String invitationId) async {
    if (currentUserId() == null) return const Err(Unauthenticated());
    try {
      final rows = await provider.client
          .from(_table)
          .update({'revoked_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', invitationId)
          .filter('accepted_at', 'is', null)
          .filter('revoked_at', 'is', null)
          .filter('declined_at', 'is', null)
          .select('id');
      // RLS and the pending filter both leave no row here: nothing to revoke for this caller.
      if ((rows as List).isEmpty) return const Err(NotFound());
      return const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }
}

/// Maps a failed `invite-member` call (S60 status codes) to an [AppError]. The body carries the stable
/// `error` key (for example `already_member`, `duplicate_pending`, `rate_limited`); the key decides the
/// 409 and 400 cases, the status decides the rest. Nothing from the body is shown to the user.
AppError mapInviteFunctionError(FunctionException e, StackTrace st) {
  final key = _errorKey(e.details);
  switch (e.status) {
    case 400:
      return key == 'invalid_email'
          ? const Validation({'email': 'invalid'}, null)
          : Unknown(e);
    case 401:
      return const Unauthenticated();
    case 403:
      return const Forbidden();
    case 409:
      return switch (key) {
        'already_member' => const Conflict(ConflictKind.alreadyMember),
        'duplicate_pending' => const Conflict(
          ConflictKind.invitationDuplicatePending,
        ),
        _ => Unknown(e),
      };
    case 429:
      return const Conflict(ConflictKind.rateLimited);
  }
  return Unknown(e);
}

String? _errorKey(Object? details) {
  if (details is Map && details['error'] is String) {
    return details['error'] as String;
  }
  return null;
}

bool _isMalformedId(Object e) => e is PostgrestException && e.code == '22P02';
