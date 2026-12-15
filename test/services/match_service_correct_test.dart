import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/result_input.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/services/match_service.dart';
import 'package:game_grid/services/supabase/supabase_match_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// [MatchService.correctResult] (S69) against the loopback stub: the reason and the S34 checks run
/// before any request, the match must belong to the league, the RPC carries the values and the trimmed
/// reason, and the database refusals map to AppErrors.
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

  final threeTwoSets = SetScores(
    sets: const [
      SetScore(home: 25, away: 20),
      SetScore(home: 20, away: 25),
      SetScore(home: 25, away: 20),
      SetScore(home: 20, away: 25),
      SetScore(home: 15, away: 10),
    ],
  );
  final input = ResultInput(
    homeScore: 3,
    awayScore: 2,
    setScores: threeTwoSets,
  );

  group('checks before any request', () {
    test('a blank reason is Validation and nothing is sent', () async {
      final result = await service.correctResult(
        'league-1',
        'm-1',
        input,
        reason: '   ',
      );

      expect(_errorOf(result), isA<Validation>());
      expect(server.requests, isEmpty);
    });

    test(
      'a reason over 500 characters is Validation and nothing is sent',
      () async {
        final result = await service.correctResult(
          'league-1',
          'm-1',
          input,
          reason: 'x' * (maxCorrectionReasonLength + 1),
        );

        expect(_errorOf(result), isA<Validation>());
        expect(server.requests, isEmpty);
      },
    );

    test('an invalid final score is Validation and nothing is sent', () async {
      final result = await service.correctResult(
        'league-1',
        'm-1',
        const ResultInput(homeScore: 3, awayScore: 3),
        reason: 'typo',
      );

      expect(_errorOf(result), isA<Validation>());
      expect(server.requests, isEmpty);
    });

    test('missing set scores is Validation and nothing is sent', () async {
      final result = await service.correctResult(
        'league-1',
        'm-1',
        const ResultInput(homeScore: 3, awayScore: 0),
        reason: 'typo',
      );

      expect(_errorOf(result), isA<Validation>());
      expect(server.requests, isEmpty);
    });
  });

  group('scoping and the RPC call', () {
    test('a match of another league is NotFound, no RPC call', () async {
      server.reply = const StubReply(200, []);

      final result = await service.correctResult(
        'league-1',
        'm-1',
        input,
        reason: 'wrong away score',
      );

      expect(_errorOf(result), isA<NotFound>());
      expect(server.requests.map((r) => r.method), ['GET']);
      expect(server.requests.single.query['league_id'], 'eq.league-1');
    });

    test('owner: scope check, one RPC with the values and the trimmed reason, then the row', () async {
      server.queue.addAll([
        StubReply(200, [
          {'id': 'm-1'},
        ]),
        const StubReply(204, ''),
        StubReply(200, [_matchRow()]),
      ]);

      final result = await service.correctResult(
        'league-1',
        'm-1',
        input,
        reason: '  wrong away score  ',
      );

      expect(result, isA<Ok<Match>>());
      expect(server.requests.map((r) => r.method), ['GET', 'POST', 'GET']);
      final rpc = server.requests[1];
      expect(rpc.path, '/rest/v1/rpc/correct_match_result');
      final body = rpc.body as Map<String, dynamic>;
      expect(body['p_match_id'], 'm-1');
      expect(body['p_home'], 3);
      expect(body['p_away'], 2);
      expect(body['p_reason'], 'wrong away score');
      expect(body['p_set_scores'], isA<Map<dynamic, dynamic>>());
    });
  });

  group('database refusals', () {
    test('not_league_owner (42501) is Forbidden', () async {
      server.queue.addAll([
        StubReply(200, [
          {'id': 'm-1'},
        ]),
        const StubReply(403, _notLeagueOwner),
      ]);

      final result = await service.correctResult(
        'league-1',
        'm-1',
        input,
        reason: 'wrong away score',
      );

      expect(_errorOf(result), isA<Forbidden>());
    });

    test('correction_no_change (P0001) is businessRuleViolation', () async {
      server.queue.addAll([
        StubReply(200, [
          {'id': 'm-1'},
        ]),
        const StubReply(400, _noChange),
      ]);

      final result = await service.correctResult(
        'league-1',
        'm-1',
        input,
        reason: 'same result',
      );

      final error = _errorOf(result);
      expect(error, isA<Conflict>());
      expect((error as Conflict).kind, ConflictKind.businessRuleViolation);
    });
  });
}

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};

Map<String, dynamic> _matchRow() => {
  'id': 'm-1',
  'scheduled_at': '2026-12-07T10:30:00+00:00',
  'status': 'FINISHED',
  'home_score': 3,
  'away_score': 2,
  'set_scores': null,
  'started_at': null,
  'stats_status': 'none',
  'home_team': {'id': 't-1', 'name': 'Red Hawks', 'logo_url': null},
  'away_team': {'id': 't-2', 'name': 'Blue Foxes', 'logo_url': null},
};

const Map<String, dynamic> _notLeagueOwner = {
  'code': '42501',
  'message': 'not_league_owner',
  'details': null,
  'hint': null,
};

const Map<String, dynamic> _noChange = {
  'code': 'P0001',
  'message': 'correction_no_change',
  'details': null,
  'hint': null,
};
