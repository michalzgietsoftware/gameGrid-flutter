import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/team_link_request.dart';
import '../../models/team_profile_suggestion.dart';
import '../error_mapper.dart';
import '../supabase_provider.dart';
import '../team_link_service.dart';

/// [TeamLinkService] on top of the S94 RPCs (`rpc()`) and the `team_link_requests` read (RLS, S94).
///
/// The caller id comes from [currentUserId]; with no user every method returns Unauthenticated without a
/// request. The RPCs return `table (request_id, status)` as a list of one row, or void; both shapes are
/// read defensively. A malformed id (22P02) is NotFound. Refusals come back as errors and map through
/// `mapError` (the named link messages to their ConflictKind, 42501 to Forbidden).
class SupabaseTeamLinkService implements TeamLinkService {
  SupabaseTeamLinkService({
    required this.provider,
    required this.currentUserId,
  });

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function() currentUserId;

  static const String _table = 'team_link_requests';
  static const String _managers = 'team_managers';
  static const String _searchRpc = 'search_team_profiles';
  static const String _requestRpc = 'request_team_link';
  static const String _respondRpc = 'respond_team_link';
  static const String _revokeRpc = 'revoke_team_link_request';
  static const String _unlinkRpc = 'unlink_team';
  static const String _addWithRequestRpc = 'add_team_with_link_request';

  /// The manager inbox: the league side is embedded through the entry, the profile name through the
  /// profile. The `team_managers` embed is filtered on the caller, so only the teams the caller manages
  /// are listed (RLS also lists the league admins' rows, which this inbox does not show).
  static const String _inboxColumns =
      'id,team_id,team_profile_id,status,created_at,'
      'teams(name,leagues(name,season_name,is_public)),'
      'team_profiles!inner(name,team_managers!inner(user_id))';

  /// The league side: the entry (for the league filter and its name) and the profile name.
  static const String _leagueColumns =
      'id,team_id,team_profile_id,status,created_at,'
      'teams!inner(name,league_id),team_profiles(name)';

  /// Postgres `invalid_text_representation`: the id is not a uuid, so it names no row: NotFound.
  static const String _invalidUuid = '22P02';

  @override
  Future<Result<List<TeamProfileSuggestion>>> search(
    String query, {
    int limit = 10,
  }) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final data = await provider.client.rpc(
        _searchRpc,
        params: {'p_query': query, 'p_limit': limit},
      );
      return Ok(_rows(data).map(TeamProfileSuggestion.fromJson).toList());
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<TeamLinkResult>> requestLink({
    required String teamId,
    required String teamProfileId,
  }) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final data = await provider.client.rpc(
        _requestRpc,
        params: {'p_team_id': teamId, 'p_team_profile_id': teamProfileId},
      );
      return Ok(_firstResult(data));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<bool>> managesTeam(String teamProfileId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      // RLS (team_managers_select) shows the rows of the profiles the caller manages, so a row for the
      // caller's own id exists exactly when he manages the profile.
      final rows = await provider.client
          .from(_managers)
          .select('user_id')
          .eq('team_profile_id', teamProfileId)
          .eq('user_id', me)
          .limit(1);
      return Ok(rows.isNotEmpty);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<TeamLinkResult>> addTeamWithLinkRequest({
    required String leagueId,
    required String name,
    required String teamProfileId,
  }) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final data = await provider.client.rpc(
        _addWithRequestRpc,
        params: {
          'p_league_id': leagueId,
          'p_name': name,
          'p_team_profile_id': teamProfileId,
        },
      );
      return Ok(_firstResult(data));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<List<TeamLinkRequest>>> declinedForLeague(
    String leagueId,
  ) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final rows = await provider.client
          .from(_table)
          .select(_leagueColumns)
          .eq('status', 'declined')
          .eq('teams.league_id', leagueId)
          .order('decided_at', ascending: false);
      return Ok(rows.map(TeamLinkRequest.fromJson).toList());
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<List<TeamLinkRequest>>> incomingRequests() async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final rows = await provider.client
          .from(_table)
          .select(_inboxColumns)
          .eq('status', 'pending')
          .eq('team_profiles.team_managers.user_id', me)
          .order('created_at', ascending: false);
      return Ok(rows.map(TeamLinkRequest.fromJson).toList());
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<List<TeamLinkRequest>>> pendingForLeague(
    String leagueId,
  ) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final rows = await provider.client
          .from(_table)
          .select(_leagueColumns)
          .eq('status', 'pending')
          .eq('teams.league_id', leagueId)
          .order('created_at', ascending: false);
      return Ok(rows.map(TeamLinkRequest.fromJson).toList());
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> respond(String requestId, {required bool accept}) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      await provider.client.rpc(
        _respondRpc,
        params: {'p_request_id': requestId, 'p_accept': accept},
      );
      return const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> revoke(String requestId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      await provider.client.rpc(
        _revokeRpc,
        params: {'p_request_id': requestId},
      );
      return const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> unlink(String teamId) async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      await provider.client.rpc(_unlinkRpc, params: {'p_team_id': teamId});
      return const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }
}

/// The rows of an RPC answer: a list for a `returns table` or `setof` function, one object when the
/// client unwraps a single row, and nothing for a void function or an unexpected value.
List<Map<String, dynamic>> _rows(Object? data) => switch (data) {
  List() =>
    data.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList(),
  Map() => [Map<String, dynamic>.from(data)],
  _ => const [],
};

/// The `(request_id, status)` row of `request_team_link`. A missing row is reported as Unknown: the
/// server always returns one row for a successful request, so an empty answer is a contract break.
TeamLinkResult _firstResult(Object? data) {
  final rows = _rows(data);
  if (rows.isEmpty) {
    throw const FormatException('request_team_link returned no row');
  }
  final row = rows.first;
  return TeamLinkResult(
    requestId: row['request_id'] as String,
    status: TeamLinkStatus.fromWire(row['status'] as String),
  );
}

bool _isMalformedId(Object e) =>
    e is PostgrestException && e.code == SupabaseTeamLinkService._invalidUuid;
