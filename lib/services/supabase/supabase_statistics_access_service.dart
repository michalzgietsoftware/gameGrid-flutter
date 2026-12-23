import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/statistics_grant.dart';
import '../error_mapper.dart';
import '../statistics_access_service.dart';
import '../supabase_provider.dart';

/// [StatisticsAccessService] on top of the S110 and S112 RPCs (match statistics access, S110 grants).
///
/// The grant answers `user_not_found` and `already_has_access` are returned values (not exceptions), so
/// the grant call reads the `error` key first (`statsGrantConflictFor`).
class SupabaseStatisticsAccessService implements StatisticsAccessService {
  SupabaseStatisticsAccessService({required this.provider});

  final SupabaseProvider provider;

  @override
  Future<Result<List<StatisticsGrant>>> list(String teamProfileId) async {
    final rows = await _listRows(teamProfileId);
    if (rows is Err<List<Map<String, dynamic>>>) return Err(rows.error);
    return Ok([
      for (final row in (rows as Ok<List<Map<String, dynamic>>>).value)
        if (row['via_role'] == null) _grantFromRow(row),
    ]);
  }

  @override
  Future<Result<List<ImplicitStatisticsReader>>> listImplicit(
    String teamProfileId,
  ) async {
    final rows = await _listRows(teamProfileId);
    if (rows is Err<List<Map<String, dynamic>>>) return Err(rows.error);
    return Ok([
      for (final row in (rows as Ok<List<Map<String, dynamic>>>).value)
        if (row['via_role'] != null)
          ImplicitStatisticsReader(
            userId: row['user_id'] as String,
            userDisplayName: row['display_name'] as String?,
            viaRole: row['via_role'] as String,
          ),
    ]);
  }

  @override
  Future<Result<StatisticsGrant>> grant(
    String teamProfileId, {
    required String email,
    String? matchId,
  }) async {
    try {
      final data = await provider.client.rpc(
        'grant_statistics_access',
        params: {
          'p_team_profile_id': teamProfileId,
          'p_email': email,
          'p_match_id': matchId,
        },
      );
      final row = Map<String, dynamic>.from(data as Map);
      final refusal = row['error'];
      if (refusal is String) {
        final kind = statsGrantConflictFor(refusal);
        if (kind != null) return Err(provider.report(Conflict(kind)));
        return Err(provider.report(Unknown(refusal)));
      }
      return Ok(_grantFromRow(row));
    } catch (e, st) {
      return Err(provider.report(mapStatsAccessRpcError(e, st)));
    }
  }

  @override
  Future<Result<void>> revoke(String grantId) async {
    try {
      await provider.client.rpc(
        'revoke_statistics_access',
        params: {'p_grant_id': grantId},
      );
      return const Ok(null);
    } catch (e, st) {
      return Err(provider.report(mapStatsAccessRpcError(e, st)));
    }
  }

  @override
  Future<Result<List<MyStatisticsGrant>>> myGrants() async {
    try {
      final rows =
          await provider.client.rpc('my_statistics_grants') as List<dynamic>;
      return Ok([
        for (final raw in rows)
          _myGrantFromRow(Map<String, dynamic>.from(raw as Map)),
      ]);
    } catch (e, st) {
      return Err(provider.report(mapStatsAccessRpcError(e, st)));
    }
  }

  @override
  Future<Result<List<StatisticsMatch>>> listMatches(
    String teamProfileId,
  ) async {
    try {
      final rows = await provider.client.rpc(
        'list_team_statistics_matches',
        params: {'p_team_profile_id': teamProfileId},
      ) as List<dynamic>;
      return Ok([
        for (final raw in rows)
          _matchFromRow(Map<String, dynamic>.from(raw as Map)),
      ]);
    } catch (e, st) {
      return Err(provider.report(mapStatsAccessRpcError(e, st)));
    }
  }

  /// The rows of `list_statistics_access`: grants (`via_role` null) and implicit readers.
  Future<Result<List<Map<String, dynamic>>>> _listRows(
    String teamProfileId,
  ) async {
    try {
      final rows = await provider.client.rpc(
        'list_statistics_access',
        params: {'p_team_profile_id': teamProfileId},
      ) as List<dynamic>;
      return Ok([
        for (final raw in rows) Map<String, dynamic>.from(raw as Map),
      ]);
    } catch (e, st) {
      return Err(provider.report(mapStatsAccessRpcError(e, st)));
    }
  }

  static StatisticsGrant _grantFromRow(Map<String, dynamic> row) =>
      StatisticsGrant(
        id: row['grant_id'] as String? ?? row['id'] as String,
        userDisplayName: row['display_name'] as String?,
        matchId: row['match_id'] as String?,
        grantedAt: DateTime.parse(row['granted_at'] as String).toUtc(),
      );

  static MyStatisticsGrant _myGrantFromRow(Map<String, dynamic> row) =>
      MyStatisticsGrant(
        id: row['grant_id'] as String,
        teamProfileId: row['team_profile_id'] as String,
        teamName: row['team_name'] as String,
        matchId: row['match_id'] as String?,
        matchLabel: row['match_label'] as String?,
        grantedAt: DateTime.parse(row['granted_at'] as String).toUtc(),
      );

  static StatisticsMatch _matchFromRow(Map<String, dynamic> row) =>
      StatisticsMatch(
        id: row['match_id'] as String,
        leagueName: row['league_name'] as String,
        label: row['match_label'] as String,
        scheduledAt: row['scheduled_at'] == null
            ? null
            : DateTime.parse(row['scheduled_at'] as String).toUtc(),
        status: row['status'] as String,
      );
}
