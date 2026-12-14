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

/// The one-time result rule of [MatchService.submitResult] (decision 0002, S69). The client does not
/// pre-read the status any more: the database refuses a second entry in the same PATCH
/// (`result_already_submitted`, P0001), so the answer is the same for both values of `allowOverwrite`.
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

  test('the flag is false since S69: a result is entered once', () {
    expect(kAllowResultOverwrite, isFalse);
  });

  test('default submit: one PATCH and no status read', () async {
    server.reply = StubReply(200, [_matchRow()]);

    final result = await service.submitResult('league-1', 'm-1', input);

    expect(result, isA<Ok<Match>>());
    expect(server.requests.map((r) => r.method), ['PATCH']);
  });

  test(
    'the database refuses a second entry: Conflict(resultAlreadySubmitted)',
    () async {
      server.reply = const StubReply(400, _resultAlreadySubmitted);

      final result = await service.submitResult('league-1', 'm-1', input);

      final error = (result as Err<Match>).error;
      expect(error, isA<Conflict>());
      expect((error as Conflict).kind, ConflictKind.resultAlreadySubmitted);
      expect(server.requests.map((r) => r.method), ['PATCH']);
    },
  );

  test(
    'allowOverwrite true does not bypass the database: the same refusal',
    () async {
      server.reply = const StubReply(400, _resultAlreadySubmitted);

      final result = await service.submitResult(
        'league-1',
        'm-1',
        input,
        allowOverwrite: true,
      );

      final error = (result as Err<Match>).error;
      expect((error as Conflict).kind, ConflictKind.resultAlreadySubmitted);
      expect(server.requests.map((r) => r.method), ['PATCH']);
    },
  );

  test('a SCHEDULED match is updated with one PATCH', () async {
    server.reply = StubReply(200, [_matchRow()]);

    final result = await service.submitResult(
      'league-1',
      'm-1',
      input,
      allowOverwrite: false,
    );

    expect(result, isA<Ok<Match>>());
    expect(server.requests.single.query['league_id'], 'eq.league-1');
  });

  test('a match that is not in the league is NotFound', () async {
    server.reply = const StubReply(200, []);

    final result = await service.submitResult('league-1', 'm-1', input);

    expect((result as Err<Match>).error, isA<NotFound>());
    expect(server.requests.map((r) => r.method), ['PATCH']);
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

const Map<String, dynamic> _resultAlreadySubmitted = {
  'code': 'P0001',
  'message': 'result_already_submitted',
  'details': null,
  'hint': null,
};
