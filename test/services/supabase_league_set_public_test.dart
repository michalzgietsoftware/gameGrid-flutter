import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/services/league_service.dart';
import 'package:game_grid/services/supabase/supabase_league_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// setPublic (S87) against the loopback stub server: PATCH of is_public scoped by id and the owner,
/// the updated row returned, and a miss (not owned, unknown, malformed id) is NotFound.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late LeagueService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseLeagueService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => 'owner-1',
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  test(
    'PATCHes is_public by id and owner and returns the updated league',
    () async {
      server.reply = StubReply(200, _leagueRow(isPublic: true));

      final result = await service.setPublic('league-1', true);

      final request = server.single();
      expect(request.method, 'PATCH');
      expect(request.path, '/rest/v1/leagues');
      expect(request.query['id'], 'eq.league-1');
      // No owner filter (S133): an admin may change visibility, RLS decides.
      expect(request.query.containsKey('user_id'), isFalse);
      expect(request.body, {'is_public': true});
      expect(request.accept, contains('application/vnd.pgrst.object+json'));
      expect((result as Ok<League>).value.isPublic, isTrue);
    },
  );

  test('sends false when the league goes private', () async {
    server.reply = StubReply(200, _leagueRow(isPublic: false));

    final result = await service.setPublic('league-1', false);

    expect(server.single().body, {'is_public': false});
    expect((result as Ok<League>).value.isPublic, isFalse);
  });

  test('no row (not owned or unknown, PGRST116) is NotFound', () async {
    server.reply = const StubReply(406, _pgrstNoRows);

    expect(_errorOf(await service.setPublic('other-1', true)), isA<NotFound>());
  });

  test('malformed uuid (22P02) is NotFound, not Unknown', () async {
    server.reply = const StubReply(400, _pgrstBadUuid);

    expect(_errorOf(await service.setPublic('abc', true)), isA<NotFound>());
  });

  test('RLS denial (42501) is mapped to Forbidden', () async {
    server.reply = const StubReply(403, {
      'code': '42501',
      'message': 'new row violates row-level security policy',
      'details': null,
      'hint': null,
    });

    expect(
      _errorOf(await service.setPublic('league-1', true)),
      isA<Forbidden>(),
    );
  });

  test('no user -> Unauthenticated without a request', () async {
    service = SupabaseLeagueService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => null,
    );

    expect(
      _errorOf(await service.setPublic('league-1', true)),
      isA<Unauthenticated>(),
    );
    expect(server.requests, isEmpty);
  });
}

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};

Map<String, dynamic> _leagueRow({required bool isPublic}) => {
  'id': 'league-1',
  'user_id': 'owner-1',
  'name': 'Monday Cup',
  'season_name': '2026/27',
  'status': 'PLANNED',
  'start_date': '2027-01-10T18:00:00+00:00',
  'finished_at': null,
  'archived_at': null,
  'is_public': isPublic,
  'created_at': '2026-12-06T10:00:00+00:00',
  'updated_at': '2026-12-06T10:00:00+00:00',
  'version': 1,
};

const Map<String, dynamic> _pgrstNoRows = {
  'code': 'PGRST116',
  'message': 'JSON object requested, multiple (or no) rows returned',
  'details': 'The result contains 0 rows',
  'hint': null,
};

const Map<String, dynamic> _pgrstBadUuid = {
  'code': '22P02',
  'message': 'invalid input syntax for type uuid: "abc"',
  'details': null,
  'hint': null,
};
