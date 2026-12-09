/// Standings parity (S49): `computeStandings` (Dart, S38) must equal the rows of the SQL view
/// `league_standings` for a seeded league with finished matches. Runs against the local stack only
/// (tag `integration`, scripts/run_db_tests.sh).
///
/// The view is read through the real service (SupabaseStandingsViewService) and the matches through the
/// real SupabaseMatchService, so the test covers the same mapping the app uses.
@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/standings/compute_standings.dart';
import 'package:game_grid/domain/standings/standing_row.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/services/standings_view_service.dart';
import 'package:game_grid/services/supabase/supabase_match_service.dart';
import 'package:game_grid/services/supabase/supabase_standings_view_service.dart';
import 'package:game_grid/services/supabase_provider.dart';

import 'db_test_support.dart';

void main() {
  late DbTestEnv env;
  var setUpDone = false; // set last in setUpAll; tearDownAll skips cleanup when setUpAll failed
  late DbTestUser owner;
  late String leagueId;

  setUpAll(() async {
    env = DbTestEnv.load();
    owner = await createUser(env, 'standings');
    leagueId = await insertLeague(
      owner,
      name: 'S49 standings $runTag',
      isPublic: false,
    );

    // Five teams: t5 has no finished match (a zero row in both implementations).
    final t = await insertTeams(owner, leagueId, [
      'T1',
      'T2',
      'T3',
      'T4',
      'T5',
    ]);
    // Finished matches as (home, away, set pattern); H = home takes the set, A = away takes it.
    // Points: t1 7, t2 3, t3 5, t4 3 (a tie), t5 0 with no finished match.
    final results = <(String, String, String)>[
      (t[0], t[1], 'HHH'), // t1 3:0 t2
      (t[2], t[3], 'HHAAH'), // t3 3:2 t4
      (t[0], t[2], 'AHAHA'), // t1 2:3 t3
      (t[3], t[1], 'HHAAH'), // t4 3:2 t2
      (t[3], t[0], 'AAA'), // t4 0:3 t1
      (t[1], t[2], 'AHHHA'), // t2 3:2 t3
    ];
    for (final (home, away, pattern) in results) {
      final matchId = await insertMatch(owner, leagueId, home, away);
      await finishMatch(owner, matchId, pattern);
    }
    // One SCHEDULED match: must be ignored by both implementations.
    await insertMatch(owner, leagueId, t[4], t[0]);
    setUpDone = true;
  });

  tearDownAll(() async {
    if (setUpDone) {
      await removeLeagues(owner, [leagueId]);
      await deleteProfile(owner);
    }
  });

  test(
    'computeStandings equals the league_standings view for the seeded league',
    () async {
      final provider = SupabaseProvider(client: owner.client);
      final teams = await _loadTeams(owner, leagueId);
      final matches = _unwrap(
        await SupabaseMatchService(provider: provider).listByLeague(leagueId),
      );
      final viewRows = _unwrap(
        await SupabaseStandingsViewService(provider: provider)
            .listByLeague(leagueId),
      );

      final dart = computeStandings(teams, matches);

      expect(dart, hasLength(teams.length));
      expect(viewRows, hasLength(teams.length));

      final viewByTeam = {for (final row in viewRows) row.teamId: row};
      for (final row in dart) {
        final view = viewByTeam[row.teamId];
        expect(view, isNotNull, reason: 'view has no row for ${row.teamName}');
        _expectSameStanding(row, view!);
      }
    },
  );

  test(
    'the seeded data exercises points ties and a team without finished matches',
    () async {
      final provider = SupabaseProvider(client: owner.client);
      final teams = await _loadTeams(owner, leagueId);
      final matches = _unwrap(
        await SupabaseMatchService(provider: provider).listByLeague(leagueId),
      );
      final rows = computeStandings(teams, matches);

      final points = rows.map((r) => r.points).toList();
      expect(
        points.toSet().length,
        lessThan(points.length),
        reason: 'at least one points tie',
      );
      final idle = rows.singleWhere((r) => r.teamName == 'T5');
      expect(idle.played, 0);
      expect(
        matches.where((m) => m.status == MatchStatus.finished),
        hasLength(6),
      );
    },
  );
}

/// The teams of [owner]'s league as the app model reads them.
Future<List<Team>> _loadTeams(DbTestUser owner, String leagueId) async {
  final rows = await owner.client
      .from('teams')
      .select()
      .eq('league_id', leagueId);
  return [for (final row in rows) Team.fromJson(row)];
}

T _unwrap<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Err<T>(:final error) => throw StateError('service returned $error'),
};

void _expectSameStanding(StandingRow dart, StandingsViewRow view) {
  expect(
    (
      dart.played,
      dart.wins,
      dart.losses,
      dart.points,
      dart.setsWon,
      dart.setsLost,
    ),
    (
      view.matchesPlayed,
      view.wins,
      view.losses,
      view.points,
      view.setsWon,
      view.setsLost,
    ),
    reason: 'standings of ${dart.teamName} differ (Dart vs view)',
  );
}
