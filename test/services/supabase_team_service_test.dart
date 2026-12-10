import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/services/supabase/supabase_team_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:game_grid/services/team_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// The real PostgREST client runs against a loopback stub server ([StubHttpServer]), so the tests
/// assert the actual requests: method, path, query string, Prefer header and JSON body.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late TeamService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseTeamService(provider: SupabaseProvider(client: client));
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('list', () {
    test('selects the league teams ordered by name', () async {
      server.reply = const StubReply(200, []);

      await service.list('league-1');

      final request = server.single();
      expect(request.method, 'GET');
      expect(request.path, '/rest/v1/teams');
      expect(request.query['select'], '*');
      expect(request.query['league_id'], 'eq.league-1');
      expect(request.query['order'], 'name.asc.nullslast');
    });

    test('maps the rows to teams', () async {
      server.reply = StubReply(200, [_teamRow(id: 'a', name: 'Aces')]);

      final result = await service.list('league-1');

      expect((result as Ok<List<Team>>).value.single.id, 'a');
    });

    test('malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.list('abc')), isA<NotFound>());
    });
  });

  group('add', () {
    test('checks the exact name in the league, then inserts', () async {
      server.queue.addAll([
        const StubReply(200, []),
        StubReply(201, _teamRow(id: 'team-9', name: 'Blue Foxes')),
      ]);

      final result = await service.add(
        'league-1',
        name: 'Blue Foxes',
        logoUrl: 'https://cdn.example/a.png',
      );

      expect(server.requests, hasLength(2));
      final check = server.requests.first;
      expect(check.method, 'GET');
      expect(check.query['select'], 'id');
      expect(check.query['league_id'], 'eq.league-1');
      expect(check.query['name'], 'eq.Blue Foxes');
      final insert = server.requests.last;
      expect(insert.method, 'POST');
      expect(insert.path, '/rest/v1/teams');
      expect(insert.prefer, contains('return=representation'));
      expect(insert.body, {
        'league_id': 'league-1',
        'name': 'Blue Foxes',
        'logo_url': 'https://cdn.example/a.png',
      });
      expect((result as Ok<Team>).value.id, 'team-9');
    });

    test('a null logo is sent as null', () async {
      server.queue.addAll([
        const StubReply(200, []),
        StubReply(201, _teamRow(id: 'team-9', name: 'Aces')),
      ]);

      await service.add('league-1', name: 'Aces');

      expect(server.requests.last.body, {
        'league_id': 'league-1',
        'name': 'Aces',
        'logo_url': null,
      });
    });

    test(
      'an existing name is Conflict(duplicateTeamName) and no insert is sent',
      () async {
        server.reply = StubReply(200, [
          {'id': 'team-1'},
        ]);

        final error = _errorOf(await service.add('league-1', name: 'Aces'));

        expect(error, isA<Conflict>());
        expect((error as Conflict).kind, ConflictKind.duplicateTeamName);
        expect(server.requests.map((r) => r.method), ['GET']);
      },
    );

    test('a unique violation from the database is also Conflict(duplicateTeamName)', () async {
      server.queue.addAll([
        const StubReply(200, []),
        const StubReply(409, _pgrst23505),
      ]);

      final error = _errorOf(await service.add('league-1', name: 'Aces'));

      expect((error as Conflict).kind, ConflictKind.duplicateTeamName);
    });

    test('malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.add('abc', name: 'Aces')), isA<NotFound>());
    });
  });

  group('update', () {
    test('no field is Validation and no request is sent', () async {
      final error = _errorOf(await service.update('team-1'));

      expect(error, isA<Validation>());
      expect(server.requests, isEmpty);
    });

    test('a name re-reads the league, excludes the team from the duplicate check, then patches by id', () async {
      server.queue.addAll([
        const StubReply(200, [
          {'league_id': 'league-1'},
        ]),
        const StubReply(200, []),
        StubReply(200, _teamRow(id: 'team-1', name: 'Red Hawks')),
      ]);

      final result = await service.update('team-1', name: 'Red Hawks');

      expect(server.requests, hasLength(3));
      final current = server.requests[0];
      expect(current.method, 'GET');
      expect(current.query['select'], 'league_id');
      expect(current.query['id'], 'eq.team-1');
      final check = server.requests[1];
      expect(check.method, 'GET');
      expect(check.query['league_id'], 'eq.league-1');
      expect(check.query['name'], 'eq.Red Hawks');
      expect(check.query['id'], 'neq.team-1');
      final patch = server.requests[2];
      expect(patch.method, 'PATCH');
      expect(patch.path, '/rest/v1/teams');
      expect(patch.query['id'], 'eq.team-1');
      expect(patch.body, {'name': 'Red Hawks'});
      expect((result as Ok<Team>).value.name, 'Red Hawks');
    });

    test('the same name as another team of the league is Conflict(duplicateTeamName)', () async {
      server.queue.addAll([
        const StubReply(200, [
          {'league_id': 'league-1'},
        ]),
        const StubReply(200, [
          {'id': 'team-2'},
        ]),
      ]);

      final error = _errorOf(await service.update('team-1', name: 'Aces'));

      expect((error as Conflict).kind, ConflictKind.duplicateTeamName);
      expect(server.requests.map((r) => r.method), ['GET', 'GET']);
    });

    test('an unknown team id is NotFound before any check', () async {
      server.reply = const StubReply(200, []);

      expect(
        _errorOf(await service.update('missing', name: 'Aces')),
        isA<NotFound>(),
      );
      expect(server.requests, hasLength(1));
    });

    test(
      'logo only skips the duplicate check and patches the logo_url',
      () async {
        server.reply = StubReply(200, _teamRow(id: 'team-1', name: 'Aces'));

        await service.update('team-1', logoUrl: 'https://cdn.example/b.png');

        final request = server.single();
        expect(request.method, 'PATCH');
        expect(request.query['id'], 'eq.team-1');
        expect(request.body, {'logo_url': 'https://cdn.example/b.png'});
      },
    );

    test('clearLogo sends logo_url null', () async {
      server.reply = StubReply(200, _teamRow(id: 'team-1', name: 'Aces'));

      await service.update('team-1', clearLogo: true);

      expect(server.single().body, {'logo_url': null});
    });

    test('clearLogo wins over logoUrl', () async {
      server.reply = StubReply(200, _teamRow(id: 'team-1', name: 'Aces'));

      await service.update(
        'team-1',
        logoUrl: 'https://cdn.example/b.png',
        clearLogo: true,
      );

      expect(server.single().body, {'logo_url': null});
    });

    test('name and logo are patched together', () async {
      server.queue.addAll([
        const StubReply(200, [
          {'league_id': 'league-1'},
        ]),
        const StubReply(200, []),
        StubReply(200, _teamRow(id: 'team-1', name: 'Red Hawks')),
      ]);

      await service.update(
        'team-1',
        name: 'Red Hawks',
        logoUrl: 'https://cdn.example/c.png',
      );

      expect(server.requests.last.body, {
        'name': 'Red Hawks',
        'logo_url': 'https://cdn.example/c.png',
      });
    });

    test('RLS hiding the row (no row back) is NotFound', () async {
      server.reply = const StubReply(406, _pgrstNoRows);

      expect(
        _errorOf(await service.update('team-1', clearLogo: true)),
        isA<NotFound>(),
      );
    });

    test('malformed team id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(
        _errorOf(await service.update('abc', clearLogo: true)),
        isA<NotFound>(),
      );
    });
  });

  group('delete', () {
    test('sends a DELETE by id (never a PATCH) and returns Ok', () async {
      server.reply = const StubReply(200, [
        {'id': 'team-1'},
      ]);
      final team = Team.fromJson(_teamRow(id: 'team-1', name: 'Blue Foxes'));

      final result = await service.delete(team);

      final request = server.single();
      expect(request.method, 'DELETE');
      expect(request.path, '/rest/v1/teams');
      expect(request.query['id'], 'eq.team-1');
      expect(request.query['select'], 'id');
      expect(server.requests.any((r) => r.method == 'PATCH'), isFalse);
      expect(result, isA<Ok<void>>());
    });

    test('zero rows deleted is NotFound', () async {
      server.reply = const StubReply(200, []);
      final team = Team.fromJson(_teamRow(id: 'team-1', name: 'Blue Foxes'));

      expect(_errorOf(await service.delete(team)), isA<NotFound>());
    });

    test('RLS rejection is Forbidden', () async {
      server.reply = const StubReply(403, _pgrst42501);
      final team = Team.fromJson(_teamRow(id: 'team-1', name: 'Blue Foxes'));

      expect(_errorOf(await service.delete(team)), isA<Forbidden>());
    });

    test('malformed team id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);
      final team = Team.fromJson(_teamRow(id: 'abc', name: 'Blue Foxes'));

      expect(_errorOf(await service.delete(team)), isA<NotFound>());
    });

    test('team with matches (FK 23503, no ON DELETE action) maps to Unknown, not Conflict', () async {
      // error_mapper has no case for 23503 and is left as it is (S28 decision): the
      // violation surfaces as Unknown carrying the PostgrestException.
      server.reply = const StubReply(409, {
        'code': '23503',
        'message':
            'update or delete on table "teams" violates foreign key constraint',
        'details':
            'Key (id)=(team-1) is still referenced from table "matches".',
        'hint': null,
      });
      final team = Team.fromJson(_teamRow(id: 'team-1', name: 'Blue Foxes'));

      final error = _errorOf(await service.delete(team));

      expect(error, isA<Unknown>());
      expect(error, isNot(isA<Conflict>()));
    });
  });

  test('a network failure is Network', () async {
    final offline = SupabaseClient('http://127.0.0.1:1', 'anon-key');
    addTearDown(offline.dispose);
    final offlineService = SupabaseTeamService(
      provider: SupabaseProvider(client: offline),
    );

    expect(_errorOf(await offlineService.list('league-1')), isA<Network>());
  });
}

Map<String, dynamic> _teamRow({required String id, required String name}) => {
  'id': id,
  'league_id': 'league-1',
  'name': name,
  'logo_url': null,
  'created_at': '2026-12-06T10:00:00+00:00',
  'updated_at': '2026-12-06T10:00:00+00:00',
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

const Map<String, dynamic> _pgrst23505 = {
  'code': '23505',
  'message': 'duplicate key value violates unique constraint',
  'details': null,
  'hint': null,
};

const Map<String, dynamic> _pgrst42501 = {
  'code': '42501',
  'message': 'new row violates row-level security policy',
  'details': null,
  'hint': null,
};

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
