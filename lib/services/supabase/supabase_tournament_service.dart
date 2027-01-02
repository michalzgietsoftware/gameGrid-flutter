import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../error_mapper.dart';
import '../supabase_provider.dart';
import '../tournament_service.dart';

/// [TournamentService] on top of the S157 RPC `generate_playoff_bracket`.
///
/// The RPC checks owner or admin, the state of the league and the blocking ties; this class only sends the call and
/// maps the answer and the refusals ([mapTournamentRpcError]).
class SupabaseTournamentService implements TournamentService {
  SupabaseTournamentService({required this.provider});

  final SupabaseProvider provider;

  static const String _generatePlayoffRpc = 'generate_playoff_bracket';

  @override
  Future<Result<int>> generatePlayoffBracket(String leagueId) async {
    try {
      final data = await provider.client.rpc(
        _generatePlayoffRpc,
        params: {'p_league_id': leagueId},
      );
      if (data is! Map || data['matches'] is! int) {
        throw FormatException(
          'Unexpected generate_playoff_bracket result',
          data,
        );
      }
      return Ok(data['matches'] as int);
    } catch (e, st) {
      if (isInvalidUuid(e)) return const Err(NotFound());
      return Err(provider.report(mapTournamentRpcError(e, st)));
    }
  }
}
