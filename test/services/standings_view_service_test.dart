import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/services/standings_view_service.dart';
import 'package:game_grid/services/supabase/supabase_standings_view_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// The real PostgREST client runs against a loopback stub server ([StubHttpServer]), so the tests
/// assert the request (view name, columns, filter) and the mapping of the rows.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late StandingsViewService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseStandingsViewService(
      provider: SupabaseProvider(client: client),
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('listByLeague', () {
    test('reads the view filtered by league with the view columns', () async {
      server.reply = const StubReply(200, []);

      await service.listByLeague('league-1');

      final request = server.single();
      expect(request.method, 'GET');
      expect(request.path, '/rest/v1/league_standings');
      expect(request.query['league_id'], 'eq.league-1');
      expect(
        request.query['select'],
        'league_id,team_id,matches_played,wins,losses,points,sets_won,sets_lost',
      );
    });

    test('maps every view column to the row fields', () async {
      server.reply = StubReply(200, [
        _row(
          teamId: 'team-1',
          matchesPlayed: 3,
          wins: 2,
          losses: 1,
          points: 7,
          setsWon: 7,
          setsLost: 4,
        ),
      ]);

      final row = _rowsOf(await service.listByLeague('league-1')).single;

      expect(row.leagueId, 'league-1');
      expect(row.teamId, 'team-1');
      expect(row.matchesPlayed, 3);
      expect(row.wins, 2);
      expect(row.losses, 1);
      expect(row.points, 7);
      expect(row.setsWon, 7);
      expect(row.setsLost, 4);
    });

    test('null numeric columns (team without matches) map to 0', () async {
      server.reply = StubReply(200, [
        _row(
          teamId: 'team-2',
          matchesPlayed: 0,
          wins: null,
          losses: null,
          points: null,
          setsWon: null,
          setsLost: null,
        ),
      ]);

      final row = _rowsOf(await service.listByLeague('league-1')).single;

      expect(row.matchesPlayed, 0);
      expect(row.wins, 0);
      expect(row.losses, 0);
      expect(row.points, 0);
      expect(row.setsWon, 0);
      expect(row.setsLost, 0);
    });

    test('one row per team is returned in the server order', () async {
      server.reply = StubReply(200, [
        _row(teamId: 'team-1', matchesPlayed: 1, points: 3),
        _row(teamId: 'team-2', matchesPlayed: 0),
      ]);

      final rows = _rowsOf(await service.listByLeague('league-1'));

      expect([for (final r in rows) r.teamId], ['team-1', 'team-2']);
    });

    test('malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      final result = await service.listByLeague('abc');

      expect((result as Err<List<StandingsViewRow>>).error, isA<NotFound>());
    });
  });
}

Map<String, dynamic> _row({
  String leagueId = 'league-1',
  required String teamId,
  int? matchesPlayed,
  int? wins,
  int? losses,
  int? points,
  int? setsWon,
  int? setsLost,
}) => {
  'league_id': leagueId,
  'team_id': teamId,
  'matches_played': matchesPlayed,
  'wins': wins,
  'losses': losses,
  'points': points,
  'sets_won': setsWon,
  'sets_lost': setsLost,
};

List<StandingsViewRow> _rowsOf(Result<List<StandingsViewRow>> result) =>
    switch (result) {
      Ok<List<StandingsViewRow>>(:final value) => value,
      Err<List<StandingsViewRow>>(:final error) => fail(
        'expected Ok, got $error',
      ),
    };

const Map<String, dynamic> _pgrstBadUuid = {
  'code': '22P02',
  'message': 'invalid input syntax for type uuid: "abc"',
  'details': null,
  'hint': null,
};
