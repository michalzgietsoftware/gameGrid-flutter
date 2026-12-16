import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/models/league_summary.dart';
import 'package:game_grid/services/league_service.dart';
import 'package:game_grid/services/supabase/supabase_league_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// The real PostgREST client runs against a loopback stub server ([StubHttpServer]), so the tests
/// assert the actual request: method, path, query string, Prefer header and JSON body.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  String? currentUser = 'user-1';
  late LeagueService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    currentUser = 'user-1';
    service = SupabaseLeagueService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => currentUser,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('listMine', () {
    test('selects the summary columns for every league the user is a member of, non-archived, newest first', () async {
      server.reply = const StubReply(200, []);

      await service.listMine();

      final request = server.single();
      expect(request.method, 'GET');
      expect(request.path, '/rest/v1/leagues');
      expect(
        request.query['select'],
        'id,name,season_name,created_at,status,start_date,is_public,version,league_members!inner(user_id)',
      );
      // Membership (S58), not ownership: the filter applies to the embedded membership row.
      expect(request.query['league_members.user_id'], 'eq.user-1');
      expect(request.query.containsKey('user_id'), isFalse);
      expect(request.query['archived_at'], 'is.null');
      expect(request.query['archived_at'], 'is.null');
      // postgrest-dart adds the default nullsLast modifier to every order.
      expect(request.query['order'], 'created_at.desc.nullslast');
    });

    test('groups the rows by status', () async {
      server.reply = StubReply(200, [
        _summaryRow(id: 'a', status: 'PLANNED'),
        _summaryRow(id: 'b', status: 'FINISHED'),
        _summaryRow(id: 'c', status: 'PLANNED'),
      ]);

      final result = await service.listMine();

      final grouped = (result as Ok<GroupedLeagues>).value;
      expect(grouped.planned.map((l) => l.id), ['a', 'c']);
      expect(grouped.started, isEmpty);
      expect(grouped.finished.map((l) => l.id), ['b']);
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;
      server.reply = const StubReply(200, []);

      final result = await service.listMine();

      expect(_errorOf(result), isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });

    test('an unknown status in a row is Unknown, not a fallback', () async {
      server.reply = StubReply(200, [_summaryRow(id: 'a', status: 'ARCHIVED')]);

      final error = _errorOf(await service.listMine());

      expect(error, isA<Unknown>());
      expect((error as Unknown).cause, isA<FormatException>());
    });
  });

  group('getMine', () {
    test('selects every column and the caller membership role by id, single row, no owner filter', () async {
      server.reply = StubReply(200, _leagueRow(id: 'league-1', role: 'owner'));

      final result = await service.getMine('league-1');

      final request = server.single();
      expect(request.path, '/rest/v1/leagues');
      expect(request.query['select'], '*,league_members!inner(user_id,role)');
      expect(request.query['id'], 'eq.league-1');
      // Membership in any role (S133): the filter applies to the embedded membership row.
      expect(request.query['league_members.user_id'], 'eq.user-1');
      expect(request.query.containsKey('user_id'), isFalse);
      expect(request.accept, contains('application/vnd.pgrst.object+json'));
      expect((result as Ok<League>).value.id, 'league-1');
    });

    for (final role in ['owner', 'admin', 'viewer']) {
      test('a $role membership sets myRole to $role', () async {
        server.reply = StubReply(200, _leagueRow(id: 'league-1', role: role));

        final league = (await service.getMine('league-1') as Ok<League>).value;

        expect(league.myRole, LeagueRole.fromJson(role));
      });
    }

    test('no row (PGRST116, not a member or unknown) is NotFound', () async {
      server.reply = StubReply(406, _pgrstNoRows);

      expect(_errorOf(await service.getMine('other')), isA<NotFound>());
    });

    test('malformed uuid (22P02) is NotFound, not Unknown', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.getMine('abc')), isA<NotFound>());
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.getMine('league-1')),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('create', () {
    test(
      'inserts every column with the current user in all three owner fields',
      () async {
        server.reply = StubReply(201, _leagueRow(id: 'league-9'));

        final result = await service.create(
          CreateLeagueInput(
            name: 'Monday Cup',
            seasonName: '2026/27',
            startDate: DateTime.utc(2027, 1, 10, 18),
            isPublic: true,
          ),
        );

        final request = server.single();
        expect(request.method, 'POST');
        expect(request.path, '/rest/v1/leagues');
        expect(request.prefer, contains('return=representation'));
        expect(request.body, {
          'name': 'Monday Cup',
          'season_name': '2026/27',
          'start_date': '2027-01-10T18:00:00.000Z',
          'is_public': true,
          'user_id': 'user-1',
          'created_by': 'user-1',
          'updated_by': 'user-1',
        });
        expect((result as Ok<League>).value.id, 'league-9');
      },
    );

    test('a local start date is sent as the same instant in UTC', () async {
      server.reply = StubReply(201, _leagueRow(id: 'league-9'));

      await service.create(
        CreateLeagueInput(
          name: 'Cup',
          seasonName: '2026/27',
          startDate: DateTime(2027, 1, 10, 18),
        ),
      );

      final body = server.single().body as Map<String, dynamic>;
      expect(
        body['start_date'],
        DateTime(2027, 1, 10, 18).toUtc().toIso8601String(),
      );
      expect(body['is_public'], isFalse);
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      final result = await service.create(
        CreateLeagueInput(
          name: 'Cup',
          seasonName: '2026/27',
          startDate: DateTime.utc(2027),
        ),
      );

      expect(_errorOf(result), isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });
  });

  group('archive', () {
    test(
      're-reads the status, then patches archived_at for the id and owner',
      () async {
        server.queue.addAll([
          const StubReply(200, [
            {'status': 'STARTED'},
          ]),
          const StubReply(200, [
            {'id': 'league-1'},
          ]),
        ]);

        final result = await service.archive('league-1', 1);

        expect(server.requests, hasLength(2));
        final read = server.requests.first;
        expect(read.method, 'GET');
        expect(read.query['select'], 'status');
        expect(read.query['id'], 'eq.league-1');
        expect(read.query['user_id'], 'eq.user-1');
        final request = server.requests.last;
        expect(request.method, 'PATCH');
        expect(request.path, '/rest/v1/leagues');
        expect(request.query['id'], 'eq.league-1');
        expect(request.query['user_id'], 'eq.user-1');
        expect(request.query['status'], 'neq.PLANNED');
        expect(request.query['select'], 'id');
        final archivedAt =
            (request.body as Map<String, dynamic>)['archived_at'] as String;
        expect(DateTime.parse(archivedAt).isUtc, isTrue);
        expect(result, isA<Ok<void>>());
      },
    );

    test('FINISHED league is archived too', () async {
      server.queue.addAll([
        const StubReply(200, [
          {'status': 'FINISHED'},
        ]),
        const StubReply(200, [
          {'id': 'league-1'},
        ]),
      ]);

      expect(await service.archive('league-1', 1), isA<Ok<void>>());
      expect(server.requests.last.method, 'PATCH');
    });

    test('PLANNED league is Conflict and no update is sent', () async {
      server.reply = const StubReply(200, [
        {'status': 'PLANNED'},
      ]);

      final error = _errorOf(await service.archive('league-1', 1));

      expect(error, isA<Conflict>());
      expect((error as Conflict).kind, ConflictKind.leagueStateForbidsArchive);
      expect(server.requests.map((r) => r.method), ['GET']);
    });

    test(
      'zero rows on the re-read (not owned or missing) is NotFound',
      () async {
        server.reply = const StubReply(200, []);

        expect(_errorOf(await service.archive('league-1', 1)), isA<NotFound>());
        expect(server.requests.map((r) => r.method), ['GET']);
      },
    );

    test('malformed uuid (22P02) is NotFound, not Unknown', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.archive('abc', 1)), isA<NotFound>());
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.archive('league-1', 1)),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('delete', () {
    test(
      're-reads the status, then deletes by id and owner while PLANNED',
      () async {
        server.queue.addAll([
          const StubReply(200, [
            {'status': 'PLANNED'},
          ]),
          const StubReply(200, [
            {'id': 'league-1'},
          ]),
        ]);

        final result = await service.delete('league-1');

        expect(server.requests, hasLength(2));
        expect(server.requests.first.method, 'GET');
        expect(server.requests.first.query['select'], 'status');
        final request = server.requests.last;
        expect(request.method, 'DELETE');
        expect(request.path, '/rest/v1/leagues');
        expect(request.query['id'], 'eq.league-1');
        expect(request.query['user_id'], 'eq.user-1');
        expect(request.query['status'], 'eq.PLANNED');
        expect(result, isA<Ok<void>>());
      },
    );

    for (final status in ['STARTED', 'FINISHED']) {
      test('$status league is Conflict and no delete is sent', () async {
        server.reply = StubReply(200, [
          {'status': status},
        ]);

        final error = _errorOf(await service.delete('league-1'));

        expect(error, isA<Conflict>());
        expect((error as Conflict).kind, ConflictKind.leagueStateForbidsDelete);
        expect(server.requests.map((r) => r.method), ['GET']);
      });
    }

    test(
      'zero rows on the re-read (not owned or missing) is NotFound',
      () async {
        server.reply = const StubReply(200, []);

        expect(_errorOf(await service.delete('league-1')), isA<NotFound>());
        expect(server.requests.map((r) => r.method), ['GET']);
      },
    );

    test('malformed uuid (22P02) is NotFound, not Unknown', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.delete('abc')), isA<NotFound>());
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.delete('league-1')),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('PostgREST errors are mapped', () {
    final cases = <(String, int, Map<String, dynamic>, Matcher)>[
      (
        'RLS rejection (42501)',
        403,
        {
          'code': '42501',
          'message': 'new row violates row-level security policy',
          'details': null,
          'hint': null,
        },
        isA<Forbidden>(),
      ),
      (
        'unique violation (23505)',
        409,
        {
          'code': '23505',
          'message': 'duplicate key',
          'details': null,
          'hint': null,
        },
        isA<Conflict>(),
      ),
      (
        'trigger exception (P0001)',
        400,
        {
          'code': 'P0001',
          'message': 'League is STARTED',
          'details': null,
          'hint': null,
        },
        isA<Conflict>(),
      ),
      (
        'unrecognised code',
        500,
        {'code': 'XX000', 'message': 'boom', 'details': null, 'hint': null},
        isA<Unknown>(),
      ),
    ];

    for (final (name, status, body, matcher) in cases) {
      test(name, () async {
        server.reply = StubReply(status, body);

        expect(_errorOf(await service.archive('league-1', 1)), matcher);
      });
    }
  });
}

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};

const Map<String, dynamic> _pgrstBadUuid = {
  'code': '22P02',
  'message': 'invalid input syntax for type uuid: "abc"',
  'details': null,
  'hint': null,
};

const Map<String, dynamic> _pgrstNoRows = {
  'code': 'PGRST116',
  'message': 'JSON object requested, multiple (or no) rows returned',
  'details': 'The result contains 0 rows',
  'hint': null,
};

Map<String, dynamic> _summaryRow({
  required String id,
  required String status,
}) => {
  'id': id,
  'name': 'Cup $id',
  'season_name': '2026/27',
  'created_at': '2026-12-06T10:00:00+00:00',
  'status': status,
  'start_date': '2027-01-10T18:00:00+00:00',
  'is_public': false,
  'version': 1,
};

/// A league row as `getMine` returns it: the embedded membership row of the caller carries [role].
Map<String, dynamic> _leagueRow({required String id, String? role}) => {
  'id': id,
  'user_id': 'user-1',
  if (role != null)
    'league_members': [
      {'role': role},
    ],
  'name': 'Monday Cup',
  'season_name': '2026/27',
  'status': 'PLANNED',
  'start_date': '2027-01-10T18:00:00+00:00',
  'finished_at': null,
  'archived_at': null,
  'is_public': true,
  'created_at': '2026-12-06T10:00:00+00:00',
  'updated_at': '2026-12-06T10:00:00+00:00',
  'version': 1,
};
