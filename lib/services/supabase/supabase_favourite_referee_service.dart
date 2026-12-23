import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/referee_candidate.dart';
import '../error_mapper.dart';
import '../favourite_referee_service.dart';
import '../supabase_provider.dart';

/// [FavouriteRefereeService] on top of `search_referees` (RPC) and `league_favourite_referees` (PostgREST, S105).
///
/// The caller id comes from [currentUserId] and is sent as `added_by` (the RLS insert check requires it);
/// with no user every method returns Unauthenticated without a request. A malformed league or user id
/// (22P02) is NotFound. A duplicate add (23505) is success, because the favourite is there already.
class SupabaseFavouriteRefereeService implements FavouriteRefereeService {
  SupabaseFavouriteRefereeService({
    required this.provider,
    required this.currentUserId,
  });

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function() currentUserId;

  static const String _table = 'league_favourite_referees';
  static const String _searchRpc = 'search_referees';

  /// Postgres `unique_violation`: the favourite row exists already.
  static const String _uniqueViolation = '23505';

  @override
  Future<Result<List<RefereeCandidate>>> search(
    String leagueId, {
    String query = '',
  }) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final data = await provider.client.rpc(
        _searchRpc,
        params: {'p_league_id': leagueId, 'p_query': query},
      );
      final rows = (data as List? ?? const [])
          .map((row) => Map<String, dynamic>.from(row as Map))
          .map(RefereeCandidate.fromJson)
          .toList();
      return Ok(rows);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> add(String leagueId, String refereeUserId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      await provider.client.from(_table).insert({
        'league_id': leagueId,
        'referee_user_id': refereeUserId,
        'added_by': me,
      });
      return const Ok<void>(null);
    } catch (e, st) {
      if (e is PostgrestException && e.code == _uniqueViolation) {
        return const Ok<void>(null);
      }
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> remove(String leagueId, String refereeUserId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      await provider.client
          .from(_table)
          .delete()
          .eq('league_id', leagueId)
          .eq('referee_user_id', refereeUserId);
      return const Ok<void>(null);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }
}
