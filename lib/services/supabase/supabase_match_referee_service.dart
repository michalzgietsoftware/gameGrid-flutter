import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/match_referee.dart';
import '../../models/my_referee_assignment.dart';
import '../error_mapper.dart';
import '../match_referee_service.dart';
import '../supabase_provider.dart';

/// [MatchRefereeService] on the S63 RPCs and `list_league_match_referees` (S64). Every RPC failure goes
/// through [mapMatchRefereeRpcError], which reads the raised message first.
///
/// [currentUserId] is the signed-in user; with no user [hasRefereeCapability] returns Unauthenticated
/// without a request. A malformed id (22P02) is NotFound, as in the other match services.
class SupabaseMatchRefereeService implements MatchRefereeService {
  SupabaseMatchRefereeService({
    required this.provider,
    required this.currentUserId,
  });

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session.
  final String? Function() currentUserId;

  static const String _listRpc = 'list_league_match_referees';
  static const String _assignRpc = 'assign_match_referee';
  static const String _unassignRpc = 'unassign_match_referee';
  static const String _hasCapabilityRpc = 'has_capability';
  static const String _setCapabilityRpc = 'set_referee_capability';
  static const String _myAssignmentsRpc = 'my_referee_assignments';
  static const String _respondRpc = 'respond_match_referee';

  @override
  Future<Result<List<MatchReferee>>> listForLeague(String leagueId) async {
    try {
      final data = await provider.client.rpc(
        _listRpc,
        params: {'p_league_id': leagueId},
      );
      final rows = (data as List? ?? const [])
          .map(
            (row) =>
                MatchReferee.fromJson(Map<String, dynamic>.from(row as Map)),
          )
          .toList();
      return Ok(rows);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapMatchRefereeRpcError(e, st)));
    }
  }

  @override
  Future<Result<MatchReferee>> assign(
    String matchId,
    String refereeUserId,
  ) async {
    try {
      final data = await provider.client.rpc(
        _assignRpc,
        params: {'p_match_id': matchId, 'p_referee_user_id': refereeUserId},
      );
      return Ok(MatchReferee.fromJson(Map<String, dynamic>.from(data as Map)));
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapMatchRefereeRpcError(e, st)));
    }
  }

  @override
  Future<Result<void>> unassign(String matchId) async {
    try {
      await provider.client.rpc(_unassignRpc, params: {'p_match_id': matchId});
      return const Ok<void>(null);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapMatchRefereeRpcError(e, st)));
    }
  }

  @override
  Future<Result<bool>> hasRefereeCapability() async {
    final me = currentUserId();
    if (me == null) return const Err(Unauthenticated());
    try {
      final data = await provider.client.rpc(
        _hasCapabilityRpc,
        params: {'p_user': me, 'p_cap': 'referee'},
      );
      return Ok(data == true);
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> setRefereeCapability(bool on) async {
    try {
      await provider.client.rpc(_setCapabilityRpc, params: {'p_on': on});
      return const Ok<void>(null);
    } catch (e, st) {
      return Err(provider.report(mapMatchRefereeRpcError(e, st)));
    }
  }

  @override
  Future<Result<List<MyRefereeAssignment>>> myAssignments() async {
    try {
      final data = await provider.client.rpc(_myAssignmentsRpc);
      final rows = (data as List? ?? const [])
          .map(
            (row) => MyRefereeAssignment.fromJson(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList();
      return Ok(rows);
    } catch (e, st) {
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<void>> respond(String matchId, {required bool accept}) async {
    try {
      await provider.client.rpc(
        _respondRpc,
        params: {'p_match_id': matchId, 'p_accept': accept},
      );
      return const Ok<void>(null);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapMatchRefereeRpcError(e, st)));
    }
  }
}
