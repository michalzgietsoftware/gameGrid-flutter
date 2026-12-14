import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/services/league_member_service.dart';
import 'package:game_grid/services/supabase/supabase_league_member_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// SupabaseLeagueMemberService (S58) on the loopback stub: the real PostgREST client, so the tests
/// assert the actual request (method, path, query, body) and the mapped result.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  String? currentUser = 'user-1';
  late LeagueMemberService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    currentUser = 'user-1';
    service = SupabaseLeagueMemberService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => currentUser,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('list', () {
    test(
      'selects user and role of the league, oldest membership first',
      () async {
        server.reply = const StubReply(200, []);

        await service.list('league-1');

        final request = server.single();
        expect(request.method, 'GET');
        expect(request.path, '/rest/v1/league_members');
        expect(request.query['select'], 'user_id,role');
        expect(request.query['league_id'], 'eq.league-1');
        expect(request.query['order'], 'created_at.asc.nullslast');
      },
    );

    test('maps the rows to LeagueMember with no email', () async {
      server.reply = StubReply(200, [
        {'user_id': 'user-1', 'role': 'owner'},
        {'user_id': 'user-2', 'role': 'viewer'},
      ]);

      final members =
          (await service.list('league-1') as Ok<List<LeagueMember>>).value;

      expect(members, [
        const LeagueMember(userId: 'user-1', role: LeagueRole.owner),
        const LeagueMember(userId: 'user-2', role: LeagueRole.viewer),
      ]);
      expect(members.every((m) => m.email == null), isTrue);
    });

    test('an unknown role in a row is Unknown, not a fallback', () async {
      server.reply = StubReply(200, [
        {'user_id': 'user-1', 'role': 'referee'},
      ]);

      final error = _errorOf(await service.list('league-1'));

      expect(error, isA<Unknown>());
      expect((error as Unknown).cause, isA<FormatException>());
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(_errorOf(await service.list('league-1')), isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });

    test('malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.list('abc')), isA<NotFound>());
    });

    test('RLS rejection is Forbidden', () async {
      server.reply = const StubReply(403, _pgrst42501);

      expect(_errorOf(await service.list('league-1')), isA<Forbidden>());
    });

    test('offline is Network', () async {
      final offlineClient = SupabaseClient('http://127.0.0.1:1', 'anon-key');
      addTearDown(offlineClient.dispose);
      final offline = SupabaseLeagueMemberService(
        provider: SupabaseProvider(client: offlineClient),
        currentUserId: () => 'user-1',
      );

      expect(_errorOf(await offline.list('league-1')), isA<Network>());
    });
  });

  group('changeRole', () {
    test(
      'PATCHes the role by league and user and asks for the row back',
      () async {
        server.reply = StubReply(200, [
          {'user_id': 'user-2'},
        ]);

        final result = await service.changeRole(
          'league-1',
          'user-2',
          LeagueRole.admin,
        );

        final request = server.single();
        expect(request.method, 'PATCH');
        expect(request.path, '/rest/v1/league_members');
        expect(request.query['league_id'], 'eq.league-1');
        expect(request.query['user_id'], 'eq.user-2');
        expect(request.query['select'], 'user_id');
        expect(request.body, {'role': 'admin'});
        expect(result, isA<Ok<void>>());
      },
    );

    test('no row touched is NotFound', () async {
      server.reply = const StubReply(200, []);

      expect(
        _errorOf(
          await service.changeRole('league-1', 'nobody', LeagueRole.viewer),
        ),
        isA<NotFound>(),
      );
    });

    test('a refused write (no grant or RLS, 42501) is Forbidden', () async {
      // Clients have no write grant on league_members yet (S56 Backtrack): the database refuses.
      server.reply = const StubReply(403, _pgrst42501);

      expect(
        _errorOf(
          await service.changeRole('league-1', 'user-2', LeagueRole.admin),
        ),
        isA<Forbidden>(),
      );
    });

    test('malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(
        _errorOf(await service.changeRole('abc', 'user-2', LeagueRole.admin)),
        isA<NotFound>(),
      );
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(
        _errorOf(
          await service.changeRole('league-1', 'user-2', LeagueRole.admin),
        ),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('remove', () {
    test('DELETEs by league and user, never by the caller id', () async {
      server.reply = StubReply(200, [
        {'user_id': 'user-2'},
      ]);

      final result = await service.remove('league-1', 'user-2');

      final request = server.single();
      expect(request.method, 'DELETE');
      expect(request.path, '/rest/v1/league_members');
      expect(request.query['league_id'], 'eq.league-1');
      expect(request.query['user_id'], 'eq.user-2');
      expect(result, isA<Ok<void>>());
    });

    test('no row touched is NotFound', () async {
      server.reply = const StubReply(200, []);

      expect(
        _errorOf(await service.remove('league-1', 'nobody')),
        isA<NotFound>(),
      );
    });

    test('a refused delete (42501) is Forbidden', () async {
      server.reply = const StubReply(403, _pgrst42501);

      expect(
        _errorOf(await service.remove('league-1', 'user-2')),
        isA<Forbidden>(),
      );
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.remove('league-1', 'user-2')),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('leave', () {
    test('DELETEs the caller own membership of the league', () async {
      server.reply = StubReply(200, [
        {'user_id': 'user-1'},
      ]);

      final result = await service.leave('league-1');

      final request = server.single();
      expect(request.method, 'DELETE');
      expect(request.path, '/rest/v1/league_members');
      expect(request.query['league_id'], 'eq.league-1');
      expect(request.query['user_id'], 'eq.user-1');
      expect(result, isA<Ok<void>>());
    });

    test('not a member (no row touched) is NotFound', () async {
      server.reply = const StubReply(200, []);

      expect(_errorOf(await service.leave('league-9')), isA<NotFound>());
    });

    test('a refused delete (42501) is Forbidden', () async {
      server.reply = const StubReply(403, _pgrst42501);

      expect(_errorOf(await service.leave('league-1')), isA<Forbidden>());
    });

    test('malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.leave('abc')), isA<NotFound>());
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(_errorOf(await service.leave('league-1')), isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });
  });
}

const Map<String, dynamic> _pgrstBadUuid = {
  'code': '22P02',
  'message': 'invalid input syntax for type uuid: "abc"',
  'details': null,
  'hint': null,
};

const Map<String, dynamic> _pgrst42501 = {
  'code': '42501',
  'message': 'permission denied for table league_members',
  'details': null,
  'hint': null,
};

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
