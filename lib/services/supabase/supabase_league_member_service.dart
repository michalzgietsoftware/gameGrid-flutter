import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/league_member.dart';
import '../error_mapper.dart';
import '../league_member_service.dart';
import '../supabase_provider.dart';

/// [LeagueMemberService] on top of the S122 RPCs (`rpc()`). League_members has no write policy or grant
/// (S56, S122), so every change goes through a security definer function that checks the caller.
///
/// The caller id comes from [currentUserId]; with no user every method returns Unauthenticated without a
/// request. Refusals come back as errors and map through `mapLeagueMemberRpcError` (42501 Forbidden, the
/// named messages to their kinds). A malformed id (22P02) is NotFound. The client is read on every call.
class SupabaseLeagueMemberService implements LeagueMemberService {
  SupabaseLeagueMemberService({
    required this.provider,
    required this.currentUserId,
  });

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function() currentUserId;

  static const String _listRpc = 'list_league_members';
  static const String _addRpc = 'add_league_member_by_email';
  static const String _changeRoleRpc = 'change_league_member_role';
  static const String _removeRpc = 'remove_league_member';
  static const String _leaveRpc = 'leave_league';

  /// Postgres `invalid_text_representation`: the id is not a uuid. Such an id cannot name a row, so
  /// id-based methods report it as NotFound (S21), like an unknown id.
  static const String _invalidUuid = '22P02';

  @override
  Future<Result<List<LeagueMember>>> list(String leagueId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final data = await provider.client.rpc(
        _listRpc,
        params: {'p_league_id': leagueId},
      );
      final rows = (data as List).cast<Map<String, dynamic>>();
      return Ok(rows.map(LeagueMember.fromJson).toList());
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapLeagueMemberRpcError(e, st)));
    }
  }

  @override
  Future<Result<void>> addByEmail(
    String leagueId,
    String email,
    LeagueRole role,
  ) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final data = await provider.client.rpc(
        _addRpc,
        params: {
          'p_league_id': leagueId,
          'p_email': email,
          'p_role': role.toJson(),
        },
      );
      // The RPC returns one row (result, user_id). Probe outcomes are results, not errors, so that the
      // attempt is counted by the rate limit (S122 Backtrack).
      final rows = (data as List).cast<Map<String, dynamic>>();
      final result = rows.isEmpty ? null : rows.first['result'];
      switch (result) {
        case 'added':
          return const Ok<void>(null);
        case 'user_not_found':
          return const Err(Conflict(ConflictKind.userNotFound));
        case 'already_member':
          return const Err(Conflict(ConflictKind.alreadyMember));
        default:
          return Err(
            provider.report(Unknown(FormatException('add result: $result'))),
          );
      }
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapLeagueMemberRpcError(e, st)));
    }
  }

  @override
  Future<Result<void>> changeRole(
    String leagueId,
    String userId,
    LeagueRole role,
  ) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      await provider.client.rpc(
        _changeRoleRpc,
        params: {
          'p_league_id': leagueId,
          'p_user_id': userId,
          'p_role': role.toJson(),
        },
      );
      return const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapLeagueMemberRpcError(e, st)));
    }
  }

  @override
  Future<Result<void>> remove(String leagueId, String userId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      await provider.client.rpc(
        _removeRpc,
        params: {'p_league_id': leagueId, 'p_user_id': userId},
      );
      return const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapLeagueMemberRpcError(e, st)));
    }
  }

  @override
  Future<Result<void>> leave(String leagueId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      await provider.client.rpc(_leaveRpc, params: {'p_league_id': leagueId});
      return const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapLeagueMemberRpcError(e, st)));
    }
  }
}

bool _isMalformedId(Object e) =>
    e is PostgrestException &&
    e.code == SupabaseLeagueMemberService._invalidUuid;
