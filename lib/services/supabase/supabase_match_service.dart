import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/match.dart';
import '../error_mapper.dart';
import '../match_service.dart';
import '../supabase_provider.dart';

/// [MatchService] on top of PostgREST (`from('matches')`).
///
/// The teams are embedded through the two foreign keys, so one request returns the whole list. RLS
/// limits the rows to the leagues the caller may read (`matches_select`). A malformed league id
/// (22P02) is NotFound, like an unknown id (S21).
class SupabaseMatchService implements MatchService {
  SupabaseMatchService({required this.provider});

  final SupabaseProvider provider;

  static const String _table = 'matches';

  /// Columns of the list projection; must match the fields [Match.fromJson] reads.
  static const String _columns =
      'id,scheduled_at,status,home_score,away_score,set_scores,'
      'home_team:home_team_id(id,name,logo_url),'
      'away_team:away_team_id(id,name,logo_url)';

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
      return Err(mapError(e, st));
    }
  }
}

bool _isMalformedId(Object e) =>
    e is PostgrestException && e.code == SupabaseMatchService._invalidUuid;
