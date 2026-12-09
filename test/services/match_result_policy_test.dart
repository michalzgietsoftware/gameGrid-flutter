import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/result_policy.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/result_input.dart';
import 'package:game_grid/services/match_service.dart';
import 'package:game_grid/services/supabase/supabase_match_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// The overwrite policy of [MatchService.submitResult] (decision 0002): `allowOverwrite` defaults to
/// [kAllowResultOverwrite]. With overwrite refused, the current status is read first; a FINISHED
/// match is a Conflict and no update is sent.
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

  const input = ResultInput(homeScore: 3, awayScore: 1);

  test('the flag is true: the legacy overwrite behaviour', () {
    expect(kAllowResultOverwrite, isTrue);
  });

  test('default allowOverwrite equals kAllowResultOverwrite: a FINISHED match is updated with one PATCH', () async {
    server.reply = StubReply(200, [_matchRow()]);

    final result = await service.submitResult('league-1', 'm-1', input);

    expect(result, isA<Ok<Match>>());
    expect(server.requests, hasLength(1));
    expect(server.requests.single.method, 'PATCH');
  });

  test(
    'allowOverwrite true: a FINISHED match is updated, no status read',
    () async {
      server.reply = StubReply(200, [_matchRow()]);

      final result = await service.submitResult(
        'league-1',
        'm-1',
        input,
        allowOverwrite: true,
      );

      expect(result, isA<Ok<Match>>());
      expect(server.requests.map((r) => r.method), ['PATCH']);
    },
  );

  test('allowOverwrite false: a FINISHED match is Conflict(resultAlreadySubmitted) after a status read only', () async {
    server.reply = StubReply(200, [
      {'status': 'FINISHED'},
    ]);

    final result = await service.submitResult(
      'league-1',
      'm-1',
      input,
      allowOverwrite: false,
    );

    final error = (result as Err<Match>).error;
    expect(error, isA<Conflict>());
    expect((error as Conflict).kind, ConflictKind.resultAlreadySubmitted);
    expect(server.requests.map((r) => r.method), ['GET']);
    expect(server.requests.single.query['select'], 'status');
    expect(server.requests.single.query['league_id'], 'eq.league-1');
  });

  test(
    'allowOverwrite false: a SCHEDULED match is updated after the status read',
    () async {
      server.queue.addAll([
        StubReply(200, [
          {'status': 'SCHEDULED'},
        ]),
        StubReply(200, [_matchRow()]),
      ]);

      final result = await service.submitResult(
        'league-1',
        'm-1',
        input,
        allowOverwrite: false,
      );

      expect(result, isA<Ok<Match>>());
      expect(server.requests.map((r) => r.method), ['GET', 'PATCH']);
    },
  );

  test('allowOverwrite false: a match that is not in the league is NotFound, no update', () async {
    server.reply = const StubReply(200, []);

    final result = await service.submitResult(
      'league-1',
      'm-1',
      input,
      allowOverwrite: false,
    );

    expect((result as Err<Match>).error, isA<NotFound>());
    expect(server.requests.map((r) => r.method), ['GET']);
  });
}

Map<String, dynamic> _matchRow() => {
  'id': 'm-1',
  'scheduled_at': '2026-12-07T10:30:00+00:00',
  'status': 'FINISHED',
  'home_score': 3,
  'away_score': 1,
  'set_scores': null,
  'started_at': null,
  'stats_status': 'none',
  'home_team': {'id': 't-1', 'name': 'Red Hawks', 'logo_url': null},
  'away_team': {'id': 't-2', 'name': 'Blue Foxes', 'logo_url': null},
};
