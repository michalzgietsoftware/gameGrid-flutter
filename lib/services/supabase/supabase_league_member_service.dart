import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/league_member.dart';
import '../error_mapper.dart';
import '../league_member_service.dart';
import '../supabase_provider.dart';

/// [LeagueMemberService] on top of PostgREST (`from('league_members')`).
///
/// The caller id comes from [currentUserId]; with no user every method returns Unauthenticated without
/// a query. Every write is scoped by league id and user id. A write the database refuses (no grant,
/// 42501, or an RLS rejection) maps to Forbidden through `mapError`; a write that touches no row is
/// NotFound. The client is read on every call.
class SupabaseLeagueMemberService implements LeagueMemberService {
  SupabaseLeagueMemberService({
    required this.provider,
    required this.currentUserId,
  });

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function() currentUserId;

  static const String _table = 'league_members';

  /// Postgres `invalid_text_representation`: the id is not a uuid. Such an id cannot name a row, so
  /// id-based methods report it as NotFound (S21), like an unknown id.
  static const String _invalidUuid = '22P02';

  @override
  Future<Result<List<LeagueMember>>> list(String leagueId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final rows = await provider.client
          .from(_table)
          .select('user_id,role')
          .eq('league_id', leagueId)
          .order('created_at', ascending: true);
      return Ok(rows.map(LeagueMember.fromJson).toList());
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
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
      final rows = await provider.client
          .from(_table)
          .update({'role': role.toJson()})
          .eq('league_id', leagueId)
          .eq('user_id', userId)
          .select('user_id');
      return rows.isEmpty ? const Err(NotFound()) : const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> remove(String leagueId, String userId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final rows = await provider.client
          .from(_table)
          .delete()
          .eq('league_id', leagueId)
          .eq('user_id', userId)
          .select('user_id');
      return rows.isEmpty ? const Err(NotFound()) : const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> leave(String leagueId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final rows = await provider.client
          .from(_table)
          .delete()
          .eq('league_id', leagueId)
          .eq('user_id', me)
          .select('user_id');
      return rows.isEmpty ? const Err(NotFound()) : const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }
}

bool _isMalformedId(Object e) =>
    e is PostgrestException &&
    e.code == SupabaseLeagueMemberService._invalidUuid;
