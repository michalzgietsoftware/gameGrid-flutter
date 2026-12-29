import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../domain/schedule/match_pair.dart';
import '../../domain/schedule/round_robin.dart';
import '../../domain/schedule/schedule_options_window.dart';
import '../../domain/schedule/schedule_window.dart';
import '../../models/schedule_options.dart';
import '../../models/team.dart';
import '../error_mapper.dart';
import '../schedule_service.dart';
import '../supabase_provider.dart';

/// [ScheduleService] on top of PostgREST (preconditions) and the RPC `generate_league_schedule`.
/// Declined invitation entries (S140) are not counted as teams.
///
/// Preconditions are read with `limit(1)` lists, not `maybeSingle` (see `supabase_team_service.dart`
/// for why). Only when they pass, the pairings and dates are built in Dart and one RPC call replaces
/// the SCHEDULED matches. The RPC is SECURITY INVOKER: RLS lets only the league owner write, and the
/// league read below already answers NotFound for anyone else. The dates come from the owner's
/// [ScheduleOptions] (S84, window in S83); the league start date is not used.
class SupabaseScheduleService implements ScheduleService {
  SupabaseScheduleService({required this.provider});

  final SupabaseProvider provider;

  /// Fewest teams for a schedule (legacy NotEnoughTeamsError).
  static const int minTeams = 4;

  /// Most teams for a schedule (legacy TooManyTeamsError).
  static const int maxTeams = 30;

  static const String _leagues = 'leagues';
  static const String _teams = 'teams';
  static const String _matches = 'matches';
  static const String _rpc = 'generate_league_schedule';

  /// Postgres `invalid_text_representation`: the league id is not a uuid, so it names no league.
  static const String _invalidUuid = '22P02';

  /// Text the database puts in `error_message` when RLS rejects a write inside the RPC.
  static const String _rlsMessage = 'row-level security';

  @override
  Future<Result<int>> generate(
    String leagueId, {
    required ScheduleOptions options,
  }) async {
    try {
      if (!await _leagueExists(leagueId)) return const Err(NotFound());

      final teamIds = await _teamIds(leagueId);
      if (teamIds.length < minTeams) {
        return const Err(Conflict(ConflictKind.notEnoughTeams));
      }
      if (teamIds.length > maxTeams) {
        return const Err(Conflict(ConflictKind.tooManyTeams));
      }
      if (await _hasFinishedMatch(leagueId)) {
        return const Err(Conflict(ConflictKind.scheduleAlreadyStarted));
      }

      final window = scheduleWindowOf(options);
      final pairs = generateDoubleRoundRobin(teamIds);
      if (validateScheduleWindow(pairs.length, window) != null) {
        return const Err(Conflict(ConflictKind.scheduleWindowInvalid));
      }
      final dates = assignMatchDates(pairs.length, window);
      final rows = [
        for (var i = 0; i < pairs.length; i++)
          _payloadRow(leagueId, pairs[i], dates[i]),
      ];
      final data = await provider.client.rpc(
        _rpc,
        params: {'p_league_id': leagueId, 'p_matches': rows},
      );
      return _mapResult(data);
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }

  /// False when the league is missing or not visible to the caller (RLS).
  Future<bool> _leagueExists(String leagueId) async {
    final rows = await provider.client
        .from(_leagues)
        .select('id')
        .eq('id', leagueId)
        .limit(1);
    return rows.isNotEmpty;
  }

  /// Team ids of the league, ordered by id (legacy: pairing order is the id order). Declined invitations
  /// (S140) are not teams and are left out, as the SQL rule `team_is_declined` does.
  Future<List<String>> _teamIds(String leagueId) async {
    final rows = await provider.client
        .from(_teams)
        .select('id,added_for_link,link_declined_at')
        .eq('league_id', leagueId)
        .order('id', ascending: true);
    return [
      for (final row in rows)
        if (!Team.isDeclinedJson(
          row['added_for_link'] as bool? ?? false,
          row['link_declined_at'] == null
              ? null
              : DateTime.parse(row['link_declined_at'] as String),
        ))
          row['id'] as String,
    ];
  }

  Future<bool> _hasFinishedMatch(String leagueId) async {
    final rows = await provider.client
        .from(_matches)
        .select('id')
        .eq('league_id', leagueId)
        .eq('status', 'FINISHED')
        .limit(1);
    return rows.isNotEmpty;
  }

  /// One element of `p_matches`. The SQL function reads home, away and the time; `league_id` is
  /// included for the payload contract but the function inserts into `p_league_id`.
  static Map<String, dynamic> _payloadRow(
    String leagueId,
    MatchPair pair,
    DateTime scheduledAt,
  ) => {
    'league_id': leagueId,
    'home_team_id': pair.homeTeamId,
    'away_team_id': pair.awayTeamId,
    'scheduled_at': scheduledAt.toUtc().toIso8601String(),
  };

  /// The RPC returns one row `(success, matches_created, error_message)` as a list. A failure inside
  /// the function is reported as `success = false`, not as an exception.
  static Result<int> _mapResult(Object? data) {
    if (data is! List || data.length != 1 || data.single is! Map) {
      throw FormatException('Unexpected generate_league_schedule result', data);
    }
    final row = data.single as Map<String, dynamic>;
    if (row['success'] != true) {
      final message = row['error_message'] as String? ?? '';
      // The function swallows the RLS error of a non-owner write, so the text is the only signal.
      if (message.contains(_rlsMessage)) return const Err(Forbidden());
      return Err(Unknown(message));
    }
    return Ok(row['matches_created'] as int);
  }
}

bool _isMalformedId(Object e) =>
    e is PostgrestException && e.code == SupabaseScheduleService._invalidUuid;
