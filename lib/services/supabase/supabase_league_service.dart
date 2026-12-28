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
      'id,name,season_name,created_at,status,start_date,is_public,version';

  static const String _membershipTable = 'league_members';

  /// Status change RPC (S24); the owner or an admin only (42501 otherwise, mapped to Forbidden).
  static const String _transitionRpc = 'transition_league_status_safe';

  /// Inner join to the caller's membership row (embedded resource, S58). Only the user id is selected:
  /// the list projection has no role field.
  static const String _membershipEmbed = 'league_members!inner(user_id)';

  /// Inner join to the caller's membership row with its role (S133): `getMine` sets `League.myRole`.
  static const String _membershipRoleEmbed =
      'league_members!inner(user_id,role)';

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

  /// One league the caller is a member of, in any role (S133). The inner join on the caller's
  /// membership row keeps only leagues with that row, and the embedded row sets `myRole`. A league
  /// the caller does not belong to (or an unknown id) is NotFound.
  @override
  Future<Result<League>> getMine(String leagueId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // single() answers PGRST116 when no row matches; mapError turns that into NotFound.
      final row = await provider.client
          .from(_table)
          .select('*,$_membershipRoleEmbed')
          .eq('id', leagueId)
          .eq('$_membershipTable.user_id', me)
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
      return Err(provider.report(mapAccountRoleInsertError(e, st)));
    }
  }

  @override
  Future<Result<void>> archive(String leagueId, int expectedVersion) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // The state is re-read here: the UI rule is not enough (S23). PLANNED leagues are deleted, not archived.
      final status = await _ownedStatus(leagueId, me);
      if (status is Err<LeagueStatus>) return Err(status.error);
      if ((status as Ok<LeagueStatus>).value == LeagueStatus.planned) {
        return const Err(Conflict(ConflictKind.leagueStateForbidsArchive));
      }
      // Compare-and-set (S24): the version and status filters sit in the same statement as the write,
      // so a concurrent change cannot slip through. Zero rows means the row is gone, changed or refused.
      final rows = await provider.client
          .from(_table)
          .update({'archived_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', leagueId)
          .eq('user_id', me)
          .eq('version', expectedVersion)
          .neq('status', LeagueStatus.planned.value)
          .select('id');
      if (rows.isNotEmpty) return const Ok<void>(null);
      return await _explainZeroRows(leagueId, me, expectedVersion);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<int>> transitionStatus(
    String leagueId,
    int expectedVersion,
    LeagueStatus to,
  ) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // p_finished_at is left to the function default (now()). See the Backtrack of S24 for FINISHED.
      final data = await provider.client.rpc(
        _transitionRpc,
        params: {
          'p_league_id': leagueId,
          'p_expected_version': expectedVersion,
          'p_new_status': to.toJson(),
        },
      );
      return _mapTransition(data);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  /// Tells apart the causes of a compare-and-set that wrote nothing (S24). The row is read by id and
  /// owner: no row is NotFound (gone or not the caller's); a different version is versionMismatch; the
  /// same version means the status refused the archive.
  Future<Result<void>> _explainZeroRows(
    String leagueId,
    String me,
    int expectedVersion,
  ) async {
    final rows = await provider.client
        .from(_table)
        .select('version')
        .eq('id', leagueId)
        .eq('user_id', me);
    if (rows.isEmpty) return const Err(NotFound());
    final current = rows.first['version'] as int;
    if (current != expectedVersion) {
      return const Err(Conflict(ConflictKind.versionMismatch));
    }
    return const Err(Conflict(ConflictKind.leagueStateForbidsArchive));
  }

  /// Maps the one-row result of `transition_league_status_safe` (success, new_version, error_message).
  /// The messages are the function's own texts; a missing or unknown one is Unknown (logged, not shown).
  static Result<int> _mapTransition(Object? data) {
    if (data is! List || data.length != 1 || data.single is! Map) {
      throw FormatException(
        'Unexpected transition_league_status_safe result',
        data,
      );
    }
    final row = data.single as Map<String, dynamic>;
    if (row['success'] == true) return Ok(row['new_version'] as int);
    final message = row['error_message'] as String? ?? '';
    if (message.startsWith('Version mismatch')) {
      return const Err(Conflict(ConflictKind.versionMismatch));
    }
    if (message.contains('already in target status') ||
        message.startsWith('Invalid status transition')) {
      return const Err(Conflict(ConflictKind.invalidStatusTransition));
    }
    if (message == 'League not found') return const Err(NotFound());
    return Err(Unknown(message));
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
      // No owner filter (S133): leagues_update lets an admin change visibility too, and RLS hides the
      // row from anyone else. No row (PGRST116) is mapped to NotFound.
      final row = await provider.client
          .from(_table)
          .update({'is_public': isPublic})
          .eq('id', leagueId)
          .select()
          .single();
      return Ok(League.fromJson(row));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  /// Owner and admin (S132). The row is not filtered by owner: `leagues_update` lets an admin change it
  /// too, and RLS hides the row from anyone else (NotFound). The guard refuses a league that is no longer
  /// PLANNED with 42501 and the message `league_start_date_locked`, mapped to a Conflict before the
  /// generic 42501 mapping (Forbidden).
  @override
  Future<Result<League>> updateStartDate(
    String leagueId,
    DateTime startDate,
  ) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final row = await provider.client
          .from(_table)
          .update({'start_date': startDate.toUtc().toIso8601String()})
          .eq('id', leagueId)
          .select()
          .single();
      return Ok(League.fromJson(row));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      if (_isStartDateLocked(e)) {
        return const Err(
          Conflict(ConflictKind.leagueStateForbidsStartDateChange),
        );
      }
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

/// The start date guard (S132): SQLSTATE 42501 with the message `league_start_date_locked`.
bool _isStartDateLocked(Object e) =>
    e is PostgrestException &&
    e.code == '42501' &&
    e.message == 'league_start_date_locked';
