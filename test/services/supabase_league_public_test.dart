import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/services/league_service.dart';
import 'package:game_grid/services/supabase/supabase_league_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// getPublic (S45) against the loopback stub server: no user filter, explicit is_public, and every
/// miss (private, unknown, malformed id) is NotFound.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late LeagueService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    // No current user: a visitor reads public leagues too.
    service = SupabaseLeagueService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => null,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  test('selects the league by id with is_public and no user filter', () async {
    server.reply = StubReply(200, _leagueRow(isPublic: true));

    final result = await service.getPublic('league-1');

    final request = server.single();
    expect(request.method, 'GET');
    expect(request.path, '/rest/v1/leagues');
    expect(request.query['select'], '*');
    expect(request.query['id'], 'eq.league-1');
    expect(request.query['is_public'], 'eq.true');
    expect(request.query.containsKey('user_id'), isFalse);
    expect(request.accept, contains('application/vnd.pgrst.object+json'));
    expect((result as Ok<League>).value.id, 'league-1');
  });

  test('a public league is returned to a signed-out visitor', () async {
    server.reply = StubReply(200, _leagueRow(isPublic: true));

    final result = await service.getPublic('league-1');

    expect(result, isA<Ok<League>>());
    expect((result as Ok<League>).value.isPublic, isTrue);
  });

  test('no row (private or unknown league, PGRST116) is NotFound', () async {
    server.reply = const StubReply(406, _pgrstNoRows);

    expect(_errorOf(await service.getPublic('private-1')), isA<NotFound>());
  });

  test('malformed uuid (22P02) is NotFound, not Unknown', () async {
    server.reply = const StubReply(400, _pgrstBadUuid);

    expect(_errorOf(await service.getPublic('abc')), isA<NotFound>());
  });

  test('a row that is not public (explicit check) is NotFound', () async {
    server.reply = StubReply(200, _leagueRow(isPublic: false));

    expect(_errorOf(await service.getPublic('league-1')), isA<NotFound>());
  });

  test('other PostgREST errors are mapped, not swallowed', () async {
    server.reply = const StubReply(500, {
      'code': 'XX000',
      'message': 'boom',
      'details': null,
      'hint': null,
    });

    expect(_errorOf(await service.getPublic('league-1')), isA<Unknown>());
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
  'status': 'STARTED',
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
