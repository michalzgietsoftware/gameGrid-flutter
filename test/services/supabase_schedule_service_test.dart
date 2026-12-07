import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/schedule/round_robin.dart';
import 'package:game_grid/services/schedule_service.dart';
import 'package:game_grid/services/supabase/supabase_schedule_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// The real PostgREST client runs against a loopback stub server ([StubHttpServer]). A generate call
/// makes up to four requests in this order: league (start date), teams, finished matches, RPC.
/// The clock is fixed, so the dates are known: the league starts on 2027-03-06 (a future date).
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late ScheduleService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseScheduleService(
      provider: SupabaseProvider(client: client),
      now: () => DateTime.utc(2026, 12, 7, 12),
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  /// Replies for the four requests of a generate call, in order.
  List<StubReply> replies({
    List<Object> league = const [_leagueRow],
    List<String> teamIds = const ['team-a', 'team-b', 'team-c', 'team-d'],
    bool hasFinished = false,
    StubReply? rpc,
  }) => [
    StubReply(200, league),
    StubReply(200, [
      for (final id in teamIds) {'id': id},
    ]),
    StubReply(
      200,
      hasFinished
          ? [
              {'id': 'match-1'},
            ]
          : [],
    ),
    rpc ?? _rpcOk(teamIds.length * (teamIds.length - 1)),
  ];

  List<String> paths() => [for (final r in server.requests) r.path];

  group('preconditions', () {
    test('no league row is NotFound and nothing else is requested', () async {
      server.queue.addAll(replies(league: []));

      final error = _errorOf(await service.generate('league-1'));

      expect(error, isA<NotFound>());
      expect(server.requests, hasLength(1));
      expect(server.requests.single.path, '/rest/v1/leagues');
      expect(server.requests.single.query['select'], 'start_date');
      expect(server.requests.single.query['id'], 'eq.league-1');
    });

    test('malformed league id (22P02) is NotFound, not Unknown', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.generate('abc')), isA<NotFound>());
      expect(server.requests, hasLength(1));
    });

    test('three teams is Conflict(notEnoughTeams) and no RPC call', () async {
      server.queue.addAll(replies(teamIds: ['a', 'b', 'c']));

      final error = _errorOf(await service.generate('league-1'));

      expect((error as Conflict).kind, ConflictKind.notEnoughTeams);
      expect(paths(), isNot(contains('/rest/v1/rpc/generate_league_schedule')));
    });

    test('no teams is Conflict(notEnoughTeams)', () async {
      server.queue.addAll(replies(teamIds: []));

      final error = _errorOf(await service.generate('league-1'));

      expect((error as Conflict).kind, ConflictKind.notEnoughTeams);
    });

    test('31 teams is Conflict(tooManyTeams) and no RPC call', () async {
      server.queue.addAll(replies(teamIds: _ids(31)));

      final error = _errorOf(await service.generate('league-1'));

      expect((error as Conflict).kind, ConflictKind.tooManyTeams);
      expect(paths(), isNot(contains('/rest/v1/rpc/generate_league_schedule')));
    });

    test(
      'a FINISHED match is Conflict(scheduleAlreadyStarted) and no RPC call',
      () async {
        server.queue.addAll(replies(hasFinished: true));

        final error = _errorOf(await service.generate('league-1'));

        expect((error as Conflict).kind, ConflictKind.scheduleAlreadyStarted);
        expect(
          paths(),
          isNot(contains('/rest/v1/rpc/generate_league_schedule')),
        );
      },
    );

    test(
      'teams are read ordered by id, finished matches are filtered by status',
      () async {
        server.queue.addAll(replies());

        await service.generate('league-1');

        final teams = server.requests[1];
        expect(teams.path, '/rest/v1/teams');
        expect(teams.query['league_id'], 'eq.league-1');
        expect(teams.query['order'], 'id.asc.nullslast');
        final finished = server.requests[2];
        expect(finished.path, '/rest/v1/matches');
        expect(finished.query['league_id'], 'eq.league-1');
        expect(finished.query['status'], 'eq.FINISHED');
      },
    );
  });

  group('RPC payload', () {
    test('one rpc call with the league id and the rows', () async {
      server.queue.addAll(replies());

      await service.generate('league-1');

      final rpc = server.requests.last;
      expect(rpc.method, 'POST');
      expect(rpc.path, '/rest/v1/rpc/generate_league_schedule');
      final body = rpc.body as Map<String, dynamic>;
      expect(body.keys, unorderedEquals(['p_league_id', 'p_matches']));
      expect(body['p_league_id'], 'league-1');
      expect(body['p_matches'], hasLength(12));
    });

    test('each row has league, home, away and an ISO UTC time', () async {
      server.queue.addAll(replies());

      await service.generate('league-1');

      final rows = _rows(server);
      expect(
        rows.first.keys,
        unorderedEquals([
          'league_id',
          'home_team_id',
          'away_team_id',
          'scheduled_at',
        ]),
      );
      expect(rows.first['league_id'], 'league-1');
      expect(rows.first['scheduled_at'], '2027-03-06T18:00:00.000Z');
      // One match per week: the second row is seven days later, at the same UTC hour.
      expect(rows[1]['scheduled_at'], '2027-03-13T18:00:00.000Z');
      for (final row in rows) {
        expect(row['scheduled_at'], endsWith('Z'));
      }
    });

    test(
      'pairs are the double round robin of the team ids, in the order read',
      () async {
        server.queue.addAll(replies());

        await service.generate('league-1');

        final rows = _rows(server);
        final expected = generateDoubleRoundRobin([
          'team-a',
          'team-b',
          'team-c',
          'team-d',
        ]);
        expect(rows, hasLength(expected.length));
        for (var i = 0; i < expected.length; i++) {
          expect(rows[i]['home_team_id'], expected[i].homeTeamId);
          expect(rows[i]['away_team_id'], expected[i].awayTeamId);
        }
      },
    );
  });

  group('match count', () {
    test('four teams create 12 matches', () async {
      server.queue.addAll(replies(rpc: _rpcOk(12)));

      final result = await service.generate('league-1');

      expect((result as Ok<int>).value, 12);
    });

    test('six teams create 30 matches', () async {
      server.queue.addAll(replies(teamIds: _ids(6), rpc: _rpcOk(30)));

      final result = await service.generate('league-1');

      expect((result as Ok<int>).value, 30);
      expect(_rows(server), hasLength(30));
    });

    test('thirty teams (the maximum) are accepted', () async {
      server.queue.addAll(replies(teamIds: _ids(30), rpc: _rpcOk(870)));

      final result = await service.generate('league-1');

      expect((result as Ok<int>).value, 870);
    });
  });

  group('RPC result', () {
    test('success=false with a server message is Unknown(message)', () async {
      server.queue.addAll(
        replies(
          rpc: StubReply(200, [
            {
              'success': false,
              'matches_created': 0,
              'error_message': 'invalid input syntax',
            },
          ]),
        ),
      );

      final error = _errorOf(await service.generate('league-1'));

      expect(error, isA<Unknown>());
      expect((error as Unknown).cause, 'invalid input syntax');
    });

    test(
      'success=false with the RLS message (non-owner write) is Forbidden',
      () async {
        server.queue.addAll(
          replies(
            rpc: StubReply(200, [
              {
                'success': false,
                'matches_created': 0,
                'error_message': 'new row violates row-level security policy for table "matches"',
              },
            ]),
          ),
        );

        expect(_errorOf(await service.generate('league-1')), isA<Forbidden>());
      },
    );

    test('an RPC rejected with 42501 is Forbidden', () async {
      server.queue.addAll(replies(rpc: const StubReply(403, _pgrst42501)));

      expect(_errorOf(await service.generate('league-1')), isA<Forbidden>());
    });

    test('an RPC answer that is not one row is Unknown', () async {
      server.queue.addAll(replies(rpc: const StubReply(200, [])));

      expect(_errorOf(await service.generate('league-1')), isA<Unknown>());
    });

    test('no connection is Network', () async {
      final offline = SupabaseScheduleService(
        provider: SupabaseProvider(
          client: SupabaseClient('http://127.0.0.1:1', 'anon-key'),
        ),
      );

      expect(_errorOf(await offline.generate('league-1')), isA<Network>());
    });
  });
}

/// The rows sent in the RPC body (`p_matches`).
List<Map<String, dynamic>> _rows(StubHttpServer server) {
  final body = server.requests.last.body as Map<String, dynamic>;
  return [
    for (final row in body['p_matches'] as List) row as Map<String, dynamic>,
  ];
}

List<String> _ids(int count) => [
  for (var i = 1; i <= count; i++) 'team-${i.toString().padLeft(2, '0')}',
];

const Map<String, dynamic> _leagueRow = {
  'start_date': '2027-03-06T10:00:00+00:00',
};

StubReply _rpcOk(int matchesCreated) => StubReply(200, [
  {'success': true, 'matches_created': matchesCreated, 'error_message': null},
]);

const Map<String, dynamic> _pgrstBadUuid = {
  'code': '22P02',
  'message': 'invalid input syntax for type uuid: "abc"',
  'details': null,
  'hint': null,
};

const Map<String, dynamic> _pgrst42501 = {
  'code': '42501',
  'message': 'permission denied for function generate_league_schedule',
  'details': null,
  'hint': null,
};

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
