import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/services/match_service.dart';
import 'package:game_grid/services/supabase/supabase_match_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// The real PostgREST client runs against a loopback stub server ([StubHttpServer]), so the tests
/// assert the actual request: path, select with the embedded teams, filters, order and errors.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late MatchService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseMatchService(provider: SupabaseProvider(client: client));
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('listByLeague request', () {
    test('selects the matches of the league with both teams embedded, ordered by time', () async {
      server.reply = const StubReply(200, []);

      await service.listByLeague('league-1');

      final request = server.single();
      expect(request.method, 'GET');
      expect(request.path, '/rest/v1/matches');
      expect(request.query['league_id'], 'eq.league-1');
      expect(request.query['order'], 'scheduled_at.asc.nullslast');
      expect(request.query.containsKey('status'), isFalse);
      final select = request.query['select']!;
      expect(
        select,
        'id,scheduled_at,status,home_score,away_score,set_scores,'
        'started_at,stats_status,walkover,stage_id,'
        'home_team:home_team_id(id,name,logo_url),'
        'away_team:away_team_id(id,name,logo_url)',
      );
    });

    test('a status filter adds an eq on status', () async {
      server.reply = const StubReply(200, []);

      await service.listByLeague('league-1', status: MatchStatus.finished);

      final request = server.single();
      expect(request.query['status'], 'eq.FINISHED');
      expect(request.query['league_id'], 'eq.league-1');
      expect(request.query['order'], 'scheduled_at.asc.nullslast');
    });

    test('a scheduled filter is eq.SCHEDULED', () async {
      server.reply = const StubReply(200, []);

      await service.listByLeague('league-1', status: MatchStatus.scheduled);

      expect(server.single().query['status'], 'eq.SCHEDULED');
    });
  });

  group('listByLeague result', () {
    test('maps the rows to matches, with and without a result', () async {
      server.reply = StubReply(200, [
        _matchRow(
          id: 'm-1',
          status: 'FINISHED',
          homeScore: 2,
          awayScore: 0,
          setScores: {
            'sets': [
              {'home': 25, 'away': 20},
              {'home': 25, 'away': 18},
            ],
          },
        ),
        _matchRow(id: 'm-2', status: 'SCHEDULED'),
      ]);

      final result = await service.listByLeague('league-1');

      final matches = (result as Ok<List<Match>>).value;
      expect(matches.map((m) => m.id), ['m-1', 'm-2']);
      expect(matches.first.homeScore, 2);
      expect(matches.first.setScores!.sets, hasLength(2));
      expect(matches.first.homeTeam.name, 'Red Hawks');
      expect(matches.first.awayTeam.logoUrl, 'https://cdn.example/fox.png');
      expect(matches.last.homeScore, isNull);
      expect(matches.last.setScores, isNull);
      expect(matches.last.status, MatchStatus.scheduled);
    });

    test('an empty league is an empty list', () async {
      server.reply = const StubReply(200, []);

      final result = await service.listByLeague('league-1');

      expect((result as Ok<List<Match>>).value, isEmpty);
    });
  });

  group('listByLeague errors', () {
    test('a malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.listByLeague('abc')), isA<NotFound>());
    });

    test('an unreachable server is Network', () async {
      final offline = SupabaseClient('http://127.0.0.1:1', 'anon-key');
      addTearDown(offline.dispose);
      final offlineService = SupabaseMatchService(
        provider: SupabaseProvider(client: offline),
      );

      expect(
        _errorOf(await offlineService.listByLeague('league-1')),
        isA<Network>(),
      );
    });

    test('any other PostgREST failure is mapped, not thrown', () async {
      server.reply = const StubReply(500, _pgrstOther);

      final error = _errorOf(await service.listByLeague('league-1'));

      expect(error, isNot(isA<NotFound>()));
    });
  });
}

Map<String, dynamic> _matchRow({
  required String id,
  required String status,
  int? homeScore,
  int? awayScore,
  Map<String, dynamic>? setScores,
}) => {
  'id': id,
  'scheduled_at': '2026-12-07T10:30:00+00:00',
  'status': status,
  'home_score': homeScore,
  'away_score': awayScore,
  'set_scores': setScores,
  'started_at': null,
  'stats_status': 'none',
  'home_team': {'id': 't-1', 'name': 'Red Hawks', 'logo_url': null},
  'away_team': {
    'id': 't-2',
    'name': 'Blue Foxes',
    'logo_url': 'https://cdn.example/fox.png',
  },
};

const Map<String, dynamic> _pgrstBadUuid = {
  'code': '22P02',
  'message': 'invalid input syntax for type uuid: "abc"',
  'details': null,
  'hint': null,
};

const Map<String, dynamic> _pgrstOther = {
  'code': 'XX000',
  'message': 'internal error',
  'details': null,
  'hint': null,
};

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
