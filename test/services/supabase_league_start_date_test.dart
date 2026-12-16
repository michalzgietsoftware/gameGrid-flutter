import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/services/league_service.dart';
import 'package:game_grid/services/supabase/supabase_league_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// updateStartDate (S132) against the loopback stub server: PATCH of start_date by id, the instant
/// sent in UTC like create, the guard's 42501 `league_start_date_locked` mapped to a Conflict, and
/// other 42501 errors left as Forbidden.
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

  test('PATCHes start_date by id and returns the updated league', () async {
    server.reply = StubReply(200, _leagueRow());

    final result = await service.updateStartDate(
      'league-1',
      DateTime.utc(2027, 5, 10, 16),
    );

    final request = server.single();
    expect(request.method, 'PATCH');
    expect(request.path, '/rest/v1/leagues');
    expect(request.query['id'], 'eq.league-1');
    expect(request.body, {'start_date': '2027-05-10T16:00:00.000Z'});
    expect(request.accept, contains('application/vnd.pgrst.object+json'));
    expect((result as Ok<League>).value.id, 'league-1');
  });

  test(
    'the guard error (42501 league_start_date_locked) is a Conflict',
    () async {
      server.reply = const StubReply(403, {
        'code': '42501',
        'message': 'league_start_date_locked',
        'details': null,
        'hint': null,
      });

      expect(
        _errorOf(
          await service.updateStartDate('league-1', DateTime.utc(2027, 5, 1)),
        ),
        isA<Conflict>().having(
          (e) => e.kind,
          'kind',
          ConflictKind.leagueStateForbidsStartDateChange,
        ),
      );
    },
  );

  test('other 42501 errors (RLS) stay Forbidden', () async {
    server.reply = const StubReply(403, {
      'code': '42501',
      'message': 'new row violates row-level security policy',
      'details': null,
      'hint': null,
    });

    expect(
      _errorOf(
        await service.updateStartDate('league-1', DateTime.utc(2027, 5, 1)),
      ),
      isA<Forbidden>(),
    );
  });

  test('no row (PGRST116) is NotFound', () async {
    server.reply = const StubReply(406, {
      'code': 'PGRST116',
      'message': 'JSON object requested, multiple (or no) rows returned',
      'details': 'The result contains 0 rows',
      'hint': null,
    });

    expect(
      _errorOf(
        await service.updateStartDate('other-1', DateTime.utc(2027, 5, 1)),
      ),
      isA<NotFound>(),
    );
  });

  test('no user -> Unauthenticated without a request', () async {
    service = SupabaseLeagueService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => null,
    );

    expect(
      _errorOf(
        await service.updateStartDate('league-1', DateTime.utc(2027, 5, 1)),
      ),
      isA<Unauthenticated>(),
    );
    expect(server.requests, isEmpty);
  });
}

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};

Map<String, dynamic> _leagueRow() => {
  'id': 'league-1',
  'user_id': 'owner-1',
  'name': 'Monday Cup',
  'season_name': '2026/27',
  'status': 'PLANNED',
  'start_date': '2027-05-10T16:00:00+00:00',
  'finished_at': null,
  'archived_at': null,
  'is_public': false,
  'created_at': '2026-12-06T10:00:00+00:00',
  'updated_at': '2026-12-06T10:00:00+00:00',
  'version': 1,
};
