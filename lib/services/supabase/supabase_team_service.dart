import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/team.dart';
import '../error_mapper.dart';
import '../supabase_provider.dart';
import '../team_service.dart';

/// [TeamService] on top of PostgREST (`from('teams')`).
///
/// Writes are scoped by team id only; RLS limits them to the league owner (`teams_insert`,
/// `teams_update`, see `20260101000200_rls.sql`). The client is read on every call. Pre-checks use
/// `limit(1)` lists, not `maybeSingle`: postgrest-dart 2.9 re-wraps a maybeSingle error body as a
/// status-coded exception, so a malformed id (22P02) would arrive as code 400 and not be NotFound.
class SupabaseTeamService implements TeamService {
  SupabaseTeamService({required this.provider});

  final SupabaseProvider provider;

  static const String _table = 'teams';

  /// Prefix of an anonymised team name (S25, legacy DLG-DELETE-TEAM).
  static const String deletedPrefix = '[Deleted Team] ';

  /// Postgres `invalid_text_representation`: the id is not a uuid. Such an id cannot name a row, so
  /// id-based methods report it as NotFound (S21), like an unknown id.
  static const String _invalidUuid = '22P02';

  @override
  Future<Result<List<Team>>> list(String leagueId) async {
    try {
      final rows = await provider.client
          .from(_table)
          .select()
          .eq('league_id', leagueId)
          .order('name', ascending: true);
      return Ok(rows.map(Team.fromJson).toList());
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(mapError(e, st));
    }
  }

  @override
  Future<Result<Team>> add(
    String leagueId, {
    required String name,
    String? logoUrl,
  }) async {
    try {
      final duplicates = await provider.client
          .from(_table)
          .select('id')
          .eq('league_id', leagueId)
          .eq('name', name)
          .limit(1);
      if (duplicates.isNotEmpty) {
        return const Err(Conflict(ConflictKind.duplicateTeamName));
      }
      final row = await provider.client
          .from(_table)
          .insert({'league_id': leagueId, 'name': name, 'logo_url': logoUrl})
          .select()
          .single();
      return Ok(Team.fromJson(row));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(mapError(e, st));
    }
  }

  @override
  Future<Result<Team>> update(
    String teamId, {
    String? name,
    String? logoUrl,
    bool clearLogo = false,
  }) async {
    if (name == null && logoUrl == null && !clearLogo) {
      return const Err(Validation({}, null));
    }
    try {
      if (name != null) {
        // The league is needed for the duplicate check; the team itself is excluded from it.
        final current = await provider.client
            .from(_table)
            .select('league_id')
            .eq('id', teamId)
            .limit(1);
        if (current.isEmpty) return const Err(NotFound());
        final duplicates = await provider.client
            .from(_table)
            .select('id')
            .eq('league_id', current.first['league_id'] as String)
            .eq('name', name)
            .neq('id', teamId)
            .limit(1);
        if (duplicates.isNotEmpty) {
          return const Err(Conflict(ConflictKind.duplicateTeamName));
        }
      }
      final values = <String, Object?>{
        'name': ?name,
        if (clearLogo) 'logo_url': null else 'logo_url': ?logoUrl,
      };
      // single() answers PGRST116 when RLS hides the row or it is missing; mapError turns it into NotFound.
      final row = await provider.client
          .from(_table)
          .update(values)
          .eq('id', teamId)
          .select()
          .single();
      return Ok(Team.fromJson(row));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(mapError(e, st));
    }
  }

  @override
  Future<Result<void>> anonymizeDelete(Team team) async {
    try {
      final rows = await provider.client
          .from(_table)
          .update({'name': '$deletedPrefix${team.name}', 'logo_url': null})
          .eq('id', team.id)
          .select('id');
      return rows.isEmpty ? const Err(NotFound()) : const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(mapError(e, st));
    }
  }
}

bool _isMalformedId(Object e) =>
    e is PostgrestException && e.code == SupabaseTeamService._invalidUuid;
