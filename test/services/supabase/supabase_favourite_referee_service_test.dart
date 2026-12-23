import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/referee_candidate.dart';
import 'package:game_grid/services/favourite_referee_service.dart';
import 'package:game_grid/services/supabase/supabase_favourite_referee_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/stub_http_server.dart';

/// SupabaseFavouriteRefereeService (S105) on the loopback stub: the real PostgREST client, so the tests
/// assert the actual RPC and table requests (path, query, body) and the mapped results.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  String? currentUser = 'user-owner';
  late FavouriteRefereeService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    currentUser = 'user-owner';
    service = SupabaseFavouriteRefereeService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => currentUser,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('search', () {
    test('calls search_referees with the league and the query', () async {
      server.reply = const StubReply(200, []);

      await service.search('league-1', query: 'Kow');

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/search_referees');
      expect(request.body, {'p_league_id': 'league-1', 'p_query': 'Kow'});
    });

    test('an empty query is sent as an empty string', () async {
      server.reply = const StubReply(200, []);

      await service.search('league-1');

      expect(server.single().body, {'p_league_id': 'league-1', 'p_query': ''});
    });

    test('maps the rows to candidates with the favourite flag', () async {
      server.reply = StubReply(200, [
        {
          'user_id': 'ref-1',
          'display_name': 'Anna Nowak',
          'avatar_url': 'https://cdn.example/anna.png',
          'is_favourite': true,
        },
        {
          'user_id': 'ref-2',
          'display_name': null,
          'avatar_url': null,
          'is_favourite': false,
        },
      ]);

      final result = await service.search('league-1', query: 'Ann');

      expect((result as Ok<List<RefereeCandidate>>).value, [
        const RefereeCandidate(
          userId: 'ref-1',
          displayName: 'Anna Nowak',
          avatarUrl: 'https://cdn.example/anna.png',
          isFavourite: true,
        ),
        const RefereeCandidate(userId: 'ref-2'),
      ]);
    });

    test('an empty answer is an empty list', () async {
      server.reply = const StubReply(200, []);

      final result = await service.search('league-1');

      expect((result as Ok<List<RefereeCandidate>>).value, isEmpty);
    });

    test('a malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, {
        'code': '22P02',
        'message': 'invalid input syntax for type uuid: "abc"',
        'details': null,
        'hint': null,
      });

      expect(_errorOf(await service.search('abc')), isA<NotFound>());
    });

    test('a caller who is not owner or admin is Forbidden', () async {
      server.reply = const StubReply(403, {
        'code': '42501',
        'message': 'not_league_admin',
        'details': null,
        'hint': null,
      });

      expect(_errorOf(await service.search('league-1')), isA<Forbidden>());
    });

    test('no session is Unauthenticated with no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.search('league-1')),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });

    test('a network failure is Network', () async {
      final offline = SupabaseClient('http://127.0.0.1:1', 'anon-key');
      addTearDown(offline.dispose);
      final offlineService = SupabaseFavouriteRefereeService(
        provider: SupabaseProvider(client: offline),
        currentUserId: () => 'user-owner',
      );

      expect(_errorOf(await offlineService.search('league-1')), isA<Network>());
    });
  });

  group('add', () {
    test('inserts the row with the caller as added_by', () async {
      server.reply = const StubReply(201, []);

      final result = await service.add('league-1', 'ref-1');

      expect(result, isA<Ok<void>>());
      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/league_favourite_referees');
      expect(request.body, {
        'league_id': 'league-1',
        'referee_user_id': 'ref-1',
        'added_by': 'user-owner',
      });
    });

    test('a favourite that is there already (23505) is success', () async {
      server.reply = const StubReply(409, {
        'code': '23505',
        'message': 'duplicate key value violates unique constraint "league_favourite_referees_pkey"',
        'details': null,
        'hint': null,
      });

      expect(await service.add('league-1', 'ref-1'), isA<Ok<void>>());
    });

    test('a user without the referee role is a business conflict', () async {
      server.reply = const StubReply(400, {
        'code': 'P0001',
        'message': 'not_a_referee',
        'details': null,
        'hint': null,
      });

      expect(_errorOf(await service.add('league-1', 'ref-1')), isA<Conflict>());
    });

    test('a viewer is Forbidden', () async {
      server.reply = const StubReply(403, {
        'code': '42501',
        'message': 'new row violates row-level security policy',
        'details': null,
        'hint': null,
      });

      expect(
        _errorOf(await service.add('league-1', 'ref-1')),
        isA<Forbidden>(),
      );
    });

    test('no session is Unauthenticated with no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.add('league-1', 'ref-1')),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('remove', () {
    test('deletes the row of the league and the referee', () async {
      server.reply = const StubReply(204, []);

      final result = await service.remove('league-1', 'ref-1');

      expect(result, isA<Ok<void>>());
      final request = server.single();
      expect(request.method, 'DELETE');
      expect(request.path, '/rest/v1/league_favourite_referees');
      expect(request.query['league_id'], 'eq.league-1');
      expect(request.query['referee_user_id'], 'eq.ref-1');
    });

    test('a malformed id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, {
        'code': '22P02',
        'message': 'invalid input syntax for type uuid: "abc"',
        'details': null,
        'hint': null,
      });

      expect(_errorOf(await service.remove('abc', 'ref-1')), isA<NotFound>());
    });

    test('no session is Unauthenticated with no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.remove('league-1', 'ref-1')),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });
}

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
