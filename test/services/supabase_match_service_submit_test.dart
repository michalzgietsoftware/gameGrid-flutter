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

/// [MatchService.submitResult] against the loopback stub: the PATCH payload, the league scoping,
/// the S34 checks before any request, and the error mapping. The client never writes the result
/// log (S70): the only write request is the match update.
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

  final threeNilSets = SetScores(
    sets: const [
      SetScore(home: 25, away: 20),
      SetScore(home: 25, away: 18),
      SetScore(home: 25, away: 22),
    ],
  );

  group('payload and scoping', () {
    test(
      'final score only: PATCH with the scores and FINISHED, no set_scores key',
      () async {
        server.reply = StubReply(200, [_matchRow(homeScore: 3, awayScore: 0)]);

        await service.submitResult(
          'league-1',
          'm-1',
          const ResultInput(homeScore: 3, awayScore: 0),
        );

        final request = server.single();
        expect(request.method, 'PATCH');
        expect(request.path, '/rest/v1/matches');
        expect(request.query['id'], 'eq.m-1');
        expect(request.query['league_id'], 'eq.league-1');
        final body = request.body as Map<String, dynamic>;
        expect(body, {'home_score': 3, 'away_score': 0, 'status': 'FINISHED'});
        expect(body.containsKey('set_scores'), isFalse);
      },
    );

    test('with sets: the set_scores object is sent too', () async {
      server.reply = StubReply(200, [_matchRow(homeScore: 3, awayScore: 0)]);

      await service.submitResult(
        'league-1',
        'm-1',
        ResultInput(homeScore: 3, awayScore: 0, setScores: threeNilSets),
      );

      final body = server.single().body as Map<String, dynamic>;
      expect(body['set_scores'], {
        'sets': [
          {'home': 25, 'away': 20},
          {'home': 25, 'away': 18},
          {'home': 25, 'away': 22},
        ],
      });
      expect(body['status'], 'FINISHED');
    });

    test('returns the updated match with its teams', () async {
      server.reply = StubReply(200, [_matchRow(homeScore: 3, awayScore: 0)]);

      final result = await service.submitResult(
        'league-1',
        'm-1',
        const ResultInput(homeScore: 3, awayScore: 0),
      );

      final match = (result as Ok<Match>).value;
      expect(match.status, MatchStatus.finished);
      expect(match.homeScore, 3);
      expect(match.homeTeam.name, 'Red Hawks');
    });
  });

  group('validation short-circuit', () {
    test('an invalid final score is Validation and sends nothing', () async {
      final result = await service.submitResult(
        'league-1',
        'm-1',
        const ResultInput(homeScore: 2, awayScore: 2),
      );

      final error = _errorOf(result) as Validation;
      expect(error.fieldErrors.keys, containsAll(['homeScore', 'awayScore']));
      expect(server.requests, isEmpty);
    });

    test('an invalid set is Validation with the set key', () async {
      final result = await service.submitResult(
        'league-1',
        'm-1',
        ResultInput(
          homeScore: 3,
          awayScore: 0,
          setScores: SetScores(
            sets: const [
              SetScore(home: 25, away: 24),
              SetScore(home: 25, away: 20),
              SetScore(home: 25, away: 20),
            ],
          ),
        ),
      );

      final error = _errorOf(result) as Validation;
      expect(error.fieldErrors, {'set1': 'leadTooSmall'});
      expect(server.requests, isEmpty);
    });

    test(
      'too few sets for the final score is a setScores form error',
      () async {
        final result = await service.submitResult(
          'league-1',
          'm-1',
          ResultInput(
            homeScore: 3,
            awayScore: 0,
            setScores: SetScores(
              sets: const [
                SetScore(home: 25, away: 20),
                SetScore(home: 25, away: 20),
              ],
            ),
          ),
        );

        final error = _errorOf(result) as Validation;
        expect(error.fieldErrors, {'setScores': 'tooFewSets'});
        expect(server.requests, isEmpty);
      },
    );

    test('sets that do not match the final score are rejected', () async {
      final result = await service.submitResult(
        'league-1',
        'm-1',
        ResultInput(homeScore: 3, awayScore: 1, setScores: threeNilSets),
      );

      final error = _errorOf(result) as Validation;
      expect(error.fieldErrors.keys, containsAll(['homeScore', 'awayScore']));
      expect(server.requests, isEmpty);
    });
  });

  group('errors', () {
    test('zero rows updated is NotFound', () async {
      server.reply = const StubReply(200, []);

      final result = await service.submitResult(
        'league-1',
        'm-1',
        const ResultInput(homeScore: 3, awayScore: 0),
      );

      expect(_errorOf(result), isA<NotFound>());
    });

    test('a malformed match id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      final result = await service.submitResult(
        'league-1',
        'abc',
        const ResultInput(homeScore: 3, awayScore: 0),
      );

      expect(_errorOf(result), isA<NotFound>());
    });

    test(
      'a set_scores trigger error (P0001) is businessRuleViolation',
      () async {
        server.reply = const StubReply(400, _pgrstTriggerError);

        final result = await service.submitResult(
          'league-1',
          'm-1',
          const ResultInput(homeScore: 3, awayScore: 0),
        );

        final error = _errorOf(result);
        expect(error, isA<Conflict>());
        expect((error as Conflict).kind, ConflictKind.businessRuleViolation);
      },
    );
  });
}

Map<String, dynamic> _matchRow({int? homeScore, int? awayScore}) => {
  'id': 'm-1',
  'scheduled_at': '2026-12-07T10:30:00+00:00',
  'status': 'FINISHED',
  'home_score': homeScore,
  'away_score': awayScore,
  'set_scores': null,
  'started_at': null,
  'stats_status': 'none',
  'home_team': {'id': 't-1', 'name': 'Red Hawks', 'logo_url': null},
  'away_team': {'id': 't-2', 'name': 'Blue Foxes', 'logo_url': null},
};

const Map<String, dynamic> _pgrstBadUuid = {
  'code': '22P02',
  'message': 'invalid input syntax for type uuid: "abc"',
  'details': null,
  'hint': null,
};

const Map<String, dynamic> _pgrstTriggerError = {
  'code': 'P0001',
  'message': 'set_scores must contain "sets" property',
  'details': null,
  'hint': null,
};

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
