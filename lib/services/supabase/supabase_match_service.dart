import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/match_visibility.dart';
import '../../domain/result.dart';
import '../../domain/result_policy.dart';
import '../../domain/scoring/match_points.dart';
import '../../domain/scoring/match_validation.dart';
import '../../domain/scoring/set_draft.dart';
import '../../models/match.dart';
import '../../models/match_detail.dart';
import '../../models/result_input.dart';
import '../../models/result_proposal.dart';
import '../error_mapper.dart';
import '../match_service.dart';
import '../supabase_provider.dart';

/// [MatchService] on top of PostgREST (`from('matches')`).
///
/// The teams are embedded through the two foreign keys, so one request returns the whole list. RLS
/// limits the rows to the leagues the caller may read (`matches_select`). A malformed league id
/// (22P02) is NotFound, like an unknown id (S21).
///
/// [getDetail] adds the league (embedded through `league_id`) and checks [canView] in Dart as a second
/// layer. The viewer id comes from [currentUserId]; null (or no function) is a signed-out visitor.
class SupabaseMatchService implements MatchService {
  SupabaseMatchService({required this.provider, this.currentUserId});

  final SupabaseProvider provider;

  /// The signed-in user's id, or null when there is no session (typically `AuthService.currentUser`).
  final String? Function()? currentUserId;

  static const String _table = 'matches';

  /// The owner-only correction RPC (S69, migration 20261214150000).
  static const String _correctRpc = 'correct_match_result';

  /// The walkover RPC (S160, migration 20261231100400).
  static const String _walkoverRpc = 'record_walkover';
  static const String _clearWalkoverRpc = 'clear_walkover';

  /// The effective match rules of one match (S158), read for the walkover score text (S160).
  static const String _rulesRpc = 'get_match_rules';

  /// The result approval RPCs (S107, S65) and the badge read.
  static const String _getProposalRpc = 'get_result_proposal';
  static const String _approveRpc = 'approve_match_result';
  static const String _rejectRpc = 'reject_match_result';
  static const String _pendingIdsRpc = 'pending_result_proposal_match_ids';

  /// Columns of the list projection; must match the fields [Match.fromJson] reads.
  static const String _columns =
      'id,scheduled_at,status,home_score,away_score,set_scores,'
      'started_at,stats_status,walkover,stage_id,'
      'home_team:home_team_id(id,name,logo_url),'
      'away_team:away_team_id(id,name,logo_url)';

  /// Columns of the detail projection (S42): the list columns plus the league.
  static const String _detailColumns =
      '$_columns,league:league_id(id,name,season_name,user_id,is_public,archived_at)';

  /// Postgres `invalid_text_representation`: the id is not a uuid.
  static const String _invalidUuid = '22P02';

  @override
  Future<Result<List<Match>>> listByLeague(
    String leagueId, {
    MatchStatus? status,
  }) async {
    try {
      final byLeague = provider.client
          .from(_table)
          .select(_columns)
          .eq('league_id', leagueId);
      final filtered = status == null
          ? byLeague
          : byLeague.eq('status', status.value);
      final rows = await filtered.order('scheduled_at', ascending: true);
      return Ok(rows.map(Match.fromJson).toList());
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<MatchDetail>> getDetail(String matchId) async {
    try {
      final rows = await provider.client
          .from(_table)
          .select(_detailColumns)
          .eq('id', matchId)
          .limit(1);
      if (rows.isEmpty) return const Err(NotFound());
      final row = rows.first;
      // The league embed is null when RLS hides the league: the same answer as an unknown id.
      if (row['league'] == null) return const Err(NotFound());
      final detail = MatchDetail.fromJson(row);
      if (!canView(detail.league, currentUserId?.call())) {
        return const Err(NotFound());
      }
      return Ok(detail);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<Match>> submitResult(
    String leagueId,
    String matchId,
    ResultInput input, {
    bool allowOverwrite = kAllowResultOverwrite,
  }) async {
    final invalid = _validateResult(input);
    if (invalid != null) return Err(invalid);
    try {
      // Scoped by league too: a match of another league matches no row and is NotFound. RLS also
      // limits the update to the owner or admin; a row it hides is NotFound as well. S69: a second
      // entry of a FINISHED match is refused by the database (guard_finished_result), in the same
      // statement, so there is no client pre-read and `allowOverwrite` no longer changes the outcome.
      // The audit trigger (S70) records changes; the client writes no log row.
      final rows = await provider.client
          .from(_table)
          .update(_resultPayload(input))
          .eq('id', matchId)
          .eq('league_id', leagueId)
          .select(_columns);
      if (rows.isEmpty) return const Err(NotFound());
      return Ok(Match.fromJson(rows.first));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      if (_isAlreadySubmitted(e)) {
        return const Err(Conflict(ConflictKind.resultAlreadySubmitted));
      }
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<Match>> correctResult(
    String leagueId,
    String matchId,
    ResultInput input, {
    required String reason,
  }) async {
    final trimmed = reason.trim();
    if (trimmed.isEmpty) {
      return const Err(Validation({'reason': 'required'}, null));
    }
    if (trimmed.length > maxCorrectionReasonLength) {
      return const Err(Validation({'reason': 'tooLong'}, null));
    }
    final invalid = _validateResult(input);
    if (invalid != null) return Err(invalid);
    final sets = input.setScores;
    if (sets == null) {
      return const Err(Validation({'setScores': 'required'}, null));
    }
    try {
      // The match must belong to the league first (a match of another league is NotFound, even for
      // its owner). The RPC then checks the owner role itself (not_league_owner, 42501).
      final scoped = await provider.client
          .from(_table)
          .select('id')
          .eq('id', matchId)
          .eq('league_id', leagueId)
          .limit(1);
      if (scoped.isEmpty) return const Err(NotFound());

      await provider.client.rpc(
        _correctRpc,
        params: {
          'p_match_id': matchId,
          'p_home': input.homeScore,
          'p_away': input.awayScore,
          'p_set_scores': sets.toJson(),
          'p_reason': trimmed,
        },
      );
      final rows = await provider.client
          .from(_table)
          .select(_columns)
          .eq('id', matchId)
          .eq('league_id', leagueId)
          .limit(1);
      if (rows.isEmpty) return const Err(NotFound());
      return Ok(Match.fromJson(rows.first));
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  @override
  Future<Result<Match>> recordWalkover(
    String matchId,
    String winnerTeamId,
  ) async {
    try {
      await provider.client.rpc(
        _walkoverRpc,
        params: {'p_match_id': matchId, 'p_winner_team_id': winnerTeamId},
      );
      final rows = await provider.client
          .from(_table)
          .select(_columns)
          .eq('id', matchId)
          .limit(1);
      if (rows.isEmpty) return const Err(NotFound());
      return Ok(Match.fromJson(rows.first));
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapWalkoverRpcError(e, st)));
    }
  }

  @override
  Future<Result<Match>> clearWalkover(
    String matchId, {
    required String reason,
  }) async {
    final trimmed = reason.trim();
    if (trimmed.isEmpty) {
      return const Err(Validation({'reason': 'required'}, null));
    }
    if (trimmed.length > maxCorrectionReasonLength) {
      return const Err(Validation({'reason': 'tooLong'}, null));
    }
    try {
      await provider.client.rpc(
        _clearWalkoverRpc,
        params: {'p_match_id': matchId, 'p_reason': trimmed},
      );
      final rows = await provider.client
          .from(_table)
          .select(_columns)
          .eq('id', matchId)
          .limit(1);
      if (rows.isEmpty) return const Err(NotFound());
      return Ok(Match.fromJson(rows.first));
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapWalkoverRpcError(e, st)));
    }
  }

  @override
  Future<Result<int>> setsToWin(String matchId) async {
    try {
      final rules = await provider.client.rpc(
        _rulesRpc,
        params: {'p_match_id': matchId},
      );
      final value = rules is Map<String, dynamic> ? rules['sets_to_win'] : null;
      if (value is int && value > 0) return Ok(value);
      return Err(Unknown(StateError('get_match_rules: no sets_to_win')));
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapRefereeRpcError(e, st)));
    }
  }

  @override
  Future<Result<ResultProposal?>> proposalFor(String matchId) async {
    try {
      final data = await provider.client.rpc(
        _getProposalRpc,
        params: {'p_match_id': matchId},
      );
      final rows = data as List? ?? const [];
      if (rows.isEmpty) return const Ok<ResultProposal?>(null);
      return Ok(
        ResultProposal.fromJson(Map<String, dynamic>.from(rows.first as Map)),
      );
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapResultProposalRpcError(e, st)));
    }
  }

  @override
  Future<Result<void>> approveProposal(String matchId) async {
    try {
      await provider.client.rpc(_approveRpc, params: {'p_match_id': matchId});
      return const Ok<void>(null);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapResultProposalRpcError(e, st)));
    }
  }

  @override
  Future<Result<void>> rejectProposal(String matchId, {String? reason}) async {
    try {
      await provider.client.rpc(
        _rejectRpc,
        params: {'p_match_id': matchId, 'p_reason': reason},
      );
      return const Ok<void>(null);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapResultProposalRpcError(e, st)));
    }
  }

  @override
  Future<Result<Set<String>>> pendingProposalMatchIds(String leagueId) async {
    try {
      final data = await provider.client.rpc(
        _pendingIdsRpc,
        params: {'p_league_id': leagueId},
      );
      final ids = (data as List? ?? const <dynamic>[])
          .map((id) => id as String)
          .toSet();
      return Ok(ids);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }
}

/// The S34 checks, in order: the final score, then (when sets are given) the set rules and the
/// tally against the final score. Returns null when the input may be sent.
Validation? _validateResult(ResultInput input) {
  if (!isValidFinalScore(input.homeScore, input.awayScore)) {
    return const Validation({
      'homeScore': 'invalidFinalScore',
      'awayScore': 'invalidFinalScore',
    }, null);
  }
  final sets = input.setScores;
  if (sets == null) return null;

  final check = validateMatch([
    for (final set in sets.sets) SetDraft(home: set.home, away: set.away),
  ]);
  if (!check.isValid) {
    // Field keys: 'set1'..'set5' for a set error, 'setScores' for a form error. The values are
    // machine codes (SetErrorCode / MatchFormError names), never shown to users.
    return Validation({
      for (final entry in check.setErrors.entries)
        'set${entry.key + 1}': entry.value.name,
      if (check.formError != null) 'setScores': check.formError!.name,
    }, null);
  }
  if (check.homeWins != input.homeScore || check.awayWins != input.awayScore) {
    return const Validation({
      'homeScore': 'setsMismatch',
      'awayScore': 'setsMismatch',
    }, null);
  }
  return null;
}

/// The update body: the two scores and the status always, `set_scores` only when it is given, so
/// omitting it keeps the stored value.
Map<String, dynamic> _resultPayload(ResultInput input) => {
  'home_score': input.homeScore,
  'away_score': input.awayScore,
  'status': MatchStatus.finished.value,
  if (input.setScores != null) 'set_scores': input.setScores!.toJson(),
};

bool _isMalformedId(Object e) =>
    e is PostgrestException && e.code == SupabaseMatchService._invalidUuid;

/// The database refused a second entry (raise exception 'result_already_submitted', P0001). Matched by
/// the message because the generic P0001 mapping drops it.
bool _isAlreadySubmitted(Object e) =>
    e is PostgrestException && e.message == 'result_already_submitted';

/// Longest correction reason accepted (the database checks the same limit).
const int maxCorrectionReasonLength = 500;
