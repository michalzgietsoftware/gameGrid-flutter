import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/match_live.dart';
import '../../models/referee_invite.dart';
import '../error_mapper.dart';
import '../match_live_service.dart';
import '../supabase_provider.dart';

/// [MatchLiveService] on top of PostgREST (`from('match_live')`) and the referee RPCs (S86).
///
/// The live row is read with `limit(1)` and an emptiness check, not `maybeSingle`: postgrest-dart
/// would hide the malformed-id code (22P02), as in `supabase_team_service.dart`. A malformed id is
/// `NotFound`, like the other match services. RPC failures go through [mapRefereeRpcError], which reads
/// the raised message first.
class SupabaseMatchLiveService implements MatchLiveService {
  SupabaseMatchLiveService({required this.provider});

  final SupabaseProvider provider;

  static const String _table = 'match_live';
  static const String _createInviteRpc = 'create_referee_invite';
  static const String _abortRpc = 'abort_live_match';
  static const String _awaitingRpc = 'has_pending_result_proposal';

  /// Columns of the live projection; must match the fields [MatchLive.fromJson] reads.
  static const String _columns =
      'match_id,rev,home_is_team_a,current_set,home_points,away_points,'
      'home_sets,away_sets,completed_sets,serving,updated_at';

  /// Postgres `invalid_text_representation`: the id is not a uuid.
  static const String _invalidUuid = '22P02';

  @override
  Future<Result<MatchLive?>> getLive(String matchId) async {
    try {
      final rows = await provider.client
          .from(_table)
          .select(_columns)
          .eq('match_id', matchId)
          .limit(1);
      if (rows.isEmpty) return const Ok<MatchLive?>(null);
      return Ok<MatchLive?>(MatchLive.fromJson(rows.first));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<bool>> isAwaitingConfirmation(String matchId) async {
    try {
      final data = await provider.client.rpc(
        _awaitingRpc,
        params: {'p_match_id': matchId},
      );
      return Ok(data == true);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<RefereeInvite>> createRefereeInvite(String matchId) async {
    try {
      final data = await provider.client.rpc(
        _createInviteRpc,
        params: {'p_match_id': matchId},
      );
      return Ok(RefereeInvite.fromJson(data as Map<String, dynamic>));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapRefereeRpcError(e, st)));
    }
  }

  @override
  Future<Result<void>> abortLiveMatch(String matchId) async {
    try {
      await provider.client.rpc(_abortRpc, params: {'p_match_id': matchId});
      return const Ok<void>(null);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapRefereeRpcError(e, st)));
    }
  }
}

bool _isMalformedId(Object e) =>
    e is PostgrestException && e.code == SupabaseMatchLiveService._invalidUuid;
