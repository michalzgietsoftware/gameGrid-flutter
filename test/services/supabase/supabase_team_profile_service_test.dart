import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team_profile.dart';
import 'package:game_grid/services/supabase/supabase_team_profile_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:game_grid/services/team_profile_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/stub_http_server.dart';

/// The real PostgREST client runs against a loopback stub server, so the tests assert the requests:
/// method, path, query (select, filters, embeds), Prefer header and JSON body.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late TeamProfileService service;

  const me = 'user-me';

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseTeamProfileService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => me,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('myTeams', () {
    test(
      'filters on the caller through the managers embed, ordered by name',
      () async {
        server.reply = const StubReply(200, []);

        await service.myTeams();

        final request = server.single();
        expect(request.method, 'GET');
        expect(request.path, '/rest/v1/team_profiles');
        expect(
          request.query['select'],
          contains('team_managers!inner(user_id,role)'),
        );
        expect(request.query['team_managers.user_id'], 'eq.$me');
        expect(request.query['order'], 'name.asc.nullslast');
      },
    );

    test('maps the rows with the caller role from the embed', () async {
      server.reply = StubReply(200, [
        _profileRow(id: 'p1', name: 'Blue Foxes', role: 'manager'),
      ]);

      final result = await service.myTeams();

      final team = (result as Ok<List<TeamProfile>>).value.single;
      expect(team.id, 'p1');
      expect(team.myRole, TeamManagerRole.manager);
    });

    test('no session is Unauthenticated with no request', () async {
      final signedOut = SupabaseTeamProfileService(
        provider: SupabaseProvider(client: client),
        currentUserId: () => null,
      );

      final error = _errorOf(await signedOut.myTeams());

      expect(error, isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });
  });

  group('create', () {
    test('inserts the name, city, description and declaration version, not created_by', () async {
      server.reply = StubReply(
        201,
        _profileRow(id: 'p9', name: 'Aces', role: 'owner'),
      );

      final result = await service.create(
        name: 'Aces',
        city: 'Kraków',
        description: null,
        declarationVersion: 'team-declaration-2027-01',
      );

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/team_profiles');
      expect(request.prefer, contains('return=representation'));
      expect(request.body, {
        'name': 'Aces',
        'city': 'Kraków',
        'description': null,
        'declaration_version': 'team-declaration-2027-01',
      });
      final team = (result as Ok<TeamProfile>).value;
      expect(team.myRole, TeamManagerRole.owner);
    });

    test('the team limit is Conflict(teamLimitReached)', () async {
      server.reply = const StubReply(400, {
        'code': 'P0001',
        'message': 'team_limit_reached',
        'details': null,
        'hint': null,
      });

      final error = _errorOf(
        await service.create(name: 'Aces', declarationVersion: 'v1'),
      );

      expect((error as Conflict).kind, ConflictKind.teamLimitReached);
    });

    test('no session is Unauthenticated with no request', () async {
      final signedOut = SupabaseTeamProfileService(
        provider: SupabaseProvider(client: client),
        currentUserId: () => null,
      );

      final error = _errorOf(
        await signedOut.create(name: 'Aces', declarationVersion: 'v1'),
      );

      expect(error, isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });
  });

  group('update', () {
    test('no field is Validation and no request is sent', () async {
      final error = _errorOf(await service.update('p1'));

      expect(error, isA<Validation>());
      expect(server.requests, isEmpty);
    });

    test('patches only the given fields, by id', () async {
      server.reply = StubReply(
        200,
        _profileRow(id: 'p1', name: 'Red Hawks', role: 'owner'),
      );

      final result = await service.update(
        'p1',
        name: 'Red Hawks',
        isPublic: true,
      );

      final request = server.single();
      expect(request.method, 'PATCH');
      expect(request.path, '/rest/v1/team_profiles');
      expect(request.query['id'], 'eq.p1');
      expect(request.body, {'name': 'Red Hawks', 'is_public': true});
      expect((result as Ok<TeamProfile>).value.name, 'Red Hawks');
    });

    test(
      'clearCity and clearDescription send null and win over the values',
      () async {
        server.reply = StubReply(
          200,
          _profileRow(id: 'p1', name: 'Aces', role: 'manager'),
        );

        await service.update(
          'p1',
          city: 'Gdańsk',
          clearCity: true,
          clearDescription: true,
        );

        expect(server.single().body, {'city': null, 'description': null});
      },
    );

    test('zero rows (RLS hides the row) is NotFound', () async {
      server.reply = const StubReply(406, {
        'code': 'PGRST116',
        'message': 'JSON object requested, multiple (or no) rows returned',
        'details': 'The result contains 0 rows',
        'hint': null,
      });

      expect(
        _errorOf(await service.update('p1', isPublic: false)),
        isA<NotFound>(),
      );
    });

    test('malformed id (22P02 uuid) is NotFound', () async {
      server.reply = const StubReply(400, {
        'code': '22P02',
        'message': 'invalid input syntax for type uuid: "abc"',
        'details': null,
        'hint': null,
      });

      expect(
        _errorOf(await service.update('abc', isPublic: true)),
        isA<NotFound>(),
      );
    });
  });

  group('delete', () {
    test('sends a DELETE by id and returns Ok', () async {
      server.reply = const StubReply(200, [
        {'id': 'p1'},
      ]);

      final result = await service.delete('p1');

      final request = server.single();
      expect(request.method, 'DELETE');
      expect(request.path, '/rest/v1/team_profiles');
      expect(request.query['id'], 'eq.p1');
      expect(result, isA<Ok<void>>());
    });

    test('zero rows deleted (not owner, or missing) is NotFound', () async {
      server.reply = const StubReply(200, []);

      expect(_errorOf(await service.delete('p1')), isA<NotFound>());
    });

    test('a malformed id is NotFound', () async {
      server.reply = const StubReply(400, {
        'code': '22P02',
        'message': 'invalid input syntax for type uuid: "abc"',
        'details': null,
        'hint': null,
      });

      expect(_errorOf(await service.delete('abc')), isA<NotFound>());
    });
  });

  group('leave', () {
    test('deletes only the caller row of the team', () async {
      server.reply = const StubReply(200, [
        {'team_profile_id': 'p1'},
      ]);

      final result = await service.leave('p1');

      final request = server.single();
      expect(request.method, 'DELETE');
      expect(request.path, '/rest/v1/team_managers');
      expect(request.query['team_profile_id'], 'eq.p1');
      expect(request.query['user_id'], 'eq.$me');
      expect(result, isA<Ok<void>>());
    });

    test('the last owner is Conflict(lastTeamOwner)', () async {
      server.reply = const StubReply(403, {
        'code': '42501',
        'message': 'last_team_owner',
        'details': null,
        'hint': null,
      });

      final error = _errorOf(await service.leave('p1'));

      expect((error as Conflict).kind, ConflictKind.lastTeamOwner);
    });

    test('no row of the caller is NotFound', () async {
      server.reply = const StubReply(200, []);

      expect(_errorOf(await service.leave('p1')), isA<NotFound>());
    });
  });

  test('a network failure is Network', () async {
    final offline = SupabaseClient('http://127.0.0.1:1', 'anon-key');
    addTearDown(offline.dispose);
    final offlineService = SupabaseTeamProfileService(
      provider: SupabaseProvider(client: offline),
      currentUserId: () => me,
    );

    expect(_errorOf(await offlineService.myTeams()), isA<Network>());
  });
}

Map<String, dynamic> _profileRow({
  required String id,
  required String name,
  required String role,
}) => {
  'id': id,
  'name': name,
  'city': null,
  'description': null,
  'logo_url': null,
  'is_public': false,
  'team_managers': [
    {'user_id': 'user-me', 'role': role},
  ],
};

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
