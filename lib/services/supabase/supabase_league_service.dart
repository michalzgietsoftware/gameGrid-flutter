import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/league.dart';
import '../../models/league_summary.dart';
import '../error_mapper.dart';
import '../league_service.dart';
import '../supabase_provider.dart';

/// [LeagueService] on top of PostgREST (`from('leagues')`).
///
/// The owner id comes from [currentUserId]; with no user every method returns Unauthenticated without
/// a query. The client is read on every call, so building the service does not touch `Supabase.instance`.
class SupabaseLeagueService implements LeagueService {
  SupabaseLeagueService({required this.provider, required this.currentUserId});

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function() currentUserId;

  static const String _table = 'leagues';

  /// Postgres `invalid_text_representation`: the id is not a uuid. Such an id cannot name a league,
  /// so id-based methods report it as NotFound (S21), like an unknown id.
  static const String _invalidUuid = '22P02';

  /// Columns of the list projection; must match the fields of [LeagueSummary.fromJson].
  static const String _summaryColumns =
      'id,name,season_name,created_at,status,start_date,is_public';

  static const String _membershipTable = 'league_members';

  /// Inner join to the caller's membership row (embedded resource, S58). Only the user id is selected:
  /// the list projection has no role field.
  static const String _membershipEmbed = 'league_members!inner(user_id)';

  @override
  Future<Result<GroupedLeagues>> listMine() async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // Leagues the caller is a member of in any role (S58): the inner join keeps only leagues with a
      // membership row of the caller, and the filter applies to that embedded row.
      final rows = await provider.client
          .from(_table)
          .select('$_summaryColumns,$_membershipEmbed')
          .eq('$_membershipTable.user_id', me)
          .filter('archived_at', 'is', null)
          .order('created_at', ascending: false);
      final leagues = rows.map(LeagueSummary.fromJson);
      return Ok(GroupedLeagues.fromList(leagues));
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<League>> getMine(String leagueId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // single() answers PGRST116 when no row matches; mapError turns that into NotFound.
      final row = await provider.client
          .from(_table)
          .select()
          .eq('id', leagueId)
          .eq('user_id', me)
          .single();
      return Ok(League.fromJson(row));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<League>> getPublic(String leagueId) async {
    try {
      // No user filter: anonymous visitors read public leagues through RLS. The explicit is_public
      // filter keeps the rule even if the policy were wider.
      final row = await provider.client
          .from(_table)
          .select()
          .eq('id', leagueId)
          .eq('is_public', true)
          .single();
      final league = League.fromJson(row);
      if (!league.isPublic) return const Err(NotFound());
      return Ok(league);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<League>> create(CreateLeagueInput input) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // created_by and updated_by are also set by the audit trigger for authenticated callers (see
      // S18 Backtrack); they are sent anyway so the row is complete without relying on the trigger.
      final row = await provider.client
          .from(_table)
          .insert({
            'name': input.name,
            'season_name': input.seasonName,
            'start_date': input.startDate.toUtc().toIso8601String(),
            'is_public': input.isPublic,
            'user_id': me,
            'created_by': me,
            'updated_by': me,
          })
          .select()
          .single();
      return Ok(League.fromJson(row));
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> archive(String leagueId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // The state is re-read here: the UI rule is not enough (S23). PLANNED leagues are deleted, not archived.
      final status = await _ownedStatus(leagueId, me);
      if (status is Err<LeagueStatus>) return Err(status.error);
      if ((status as Ok<LeagueStatus>).value == LeagueStatus.planned) {
        return const Err(Conflict(ConflictKind.leagueStateForbidsArchive));
      }
      // The status filter repeats the check in the same statement, so a concurrent change cannot slip through.
      final rows = await provider.client
          .from(_table)
          .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', leagueId)
          .eq('user_id', me)
          .neq('status', LeagueStatus.planned.value)
          .select('id');
      return rows.isEmpty ? const Err(NotFound()) : const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> delete(String leagueId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // The state is re-read before the delete (S23): only PLANNED leagues may be deleted.
      final status = await _ownedStatus(leagueId, me);
      if (status is Err<LeagueStatus>) return Err(status.error);
      if ((status as Ok<LeagueStatus>).value != LeagueStatus.planned) {
        return const Err(Conflict(ConflictKind.leagueStateForbidsDelete));
      }
      final rows = await provider.client
          .from(_table)
          .delete()
          .eq('id', leagueId)
          .eq('user_id', me)
          .eq('status', LeagueStatus.planned.value)
          .select('id');
      return rows.isEmpty ? const Err(NotFound()) : const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<League>> setPublic(String leagueId, bool isPublic) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // The explicit owner filter plus RLS (leagues_update). No row (PGRST116) is mapped to NotFound.
      final row = await provider.client
          .from(_table)
          .update({'is_public': isPublic})
          .eq('id', leagueId)
          .eq('user_id', me)
          .select()
          .single();
      return Ok(League.fromJson(row));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  /// The status of a league owned by [me]; zero rows (missing or not owned) is NotFound. Throws
  /// like the other calls, so the caller's catch maps malformed ids and PostgREST errors.
  Future<Result<LeagueStatus>> _ownedStatus(String leagueId, String me) async {
    final rows = await provider.client
        .from(_table)
        .select('status')
        .eq('id', leagueId)
        .eq('user_id', me);
    if (rows.isEmpty) return const Err(NotFound());
    return Ok(LeagueStatus.fromJson(rows.first['status'] as String));
  }
}

bool _isMalformedId(Object e) =>
    e is PostgrestException && e.code == SupabaseLeagueService._invalidUuid;
