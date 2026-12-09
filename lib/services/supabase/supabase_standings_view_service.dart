import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../error_mapper.dart';
import '../standings_view_service.dart';
import '../supabase_provider.dart';

/// [StandingsViewService] on top of PostgREST (`from('league_standings')`).
///
/// The view runs with the caller's RLS (`security_invoker`), so a league the caller may not read
/// returns no rows. A malformed league id (22P02) is NotFound, like the other services (S21).
class SupabaseStandingsViewService implements StandingsViewService {
  SupabaseStandingsViewService({required this.provider});

  final SupabaseProvider provider;

  static const String _view = 'league_standings';

  /// Columns of the view; must match the fields [_rowFromJson] reads.
  static const String _columns =
      'league_id,team_id,matches_played,wins,losses,points,sets_won,sets_lost';

  /// Postgres `invalid_text_representation`: the id is not a uuid.
  static const String _invalidUuid = '22P02';

  @override
  Future<Result<List<StandingsViewRow>>> listByLeague(String leagueId) async {
    try {
      final rows = await provider.client
          .from(_view)
          .select(_columns)
          .eq('league_id', leagueId);
      return Ok(rows.map(_rowFromJson).toList());
    } catch (e, st) {
      if (_isMalformedId(e)) return const Err(NotFound());
      return Err(provider.report(mapError(e, st)));
    }
  }
}

/// Maps one view row. Numeric columns may be null (sums over a team without matches), so every
/// count is read as `num?` and defaults to 0.
StandingsViewRow _rowFromJson(Map<String, dynamic> json) => StandingsViewRow(
  leagueId: json['league_id'] as String,
  teamId: json['team_id'] as String,
  matchesPlayed: _count(json['matches_played']),
  wins: _count(json['wins']),
  losses: _count(json['losses']),
  points: _count(json['points']),
  setsWon: _count(json['sets_won']),
  setsLost: _count(json['sets_lost']),
);

int _count(Object? value) => (value as num?)?.toInt() ?? 0;

bool _isMalformedId(Object e) =>
    e is PostgrestException &&
    e.code == SupabaseStandingsViewService._invalidUuid;
