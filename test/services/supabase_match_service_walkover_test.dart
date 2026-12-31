import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/services/match_service.dart';
import 'package:game_grid/services/supabase/supabase_match_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// [MatchService.recordWalkover] (S160) against the loopback stub: the RPC request, the read-back of the
/// match with the walkover flag, and the database refusals mapped to AppErrors.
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

  test(
    'calls record_walkover and returns the match with walkover true',
    () async {
      server.queue.addAll([
        const StubReply(200, []),
        StubReply(200, [_walkoverRow()]),
      ]);

      final result = await service.recordWalkover('m-1', 't-1');

      final match = (result as Ok<Match>).value;
      expect(match.walkover, isTrue);
      expect(match.status, MatchStatus.finished);
      expect(match.homeScore, 3);
      expect(match.awayScore, 0);
      expect(match.setScores!.sets.map((s) => '${s.home}:${s.away}'), [
        '25:0',
        '25:0',
        '25:0',
      ]);
      final rpc = server.requests[0];
      expect(rpc.method, 'POST');
      expect(rpc.path, '/rest/v1/rpc/record_walkover');
      expect(rpc.body, {'p_match_id': 'm-1', 'p_winner_team_id': 't-1'});
      final read = server.requests[1];
      expect(read.path, '/rest/v1/matches');
      expect(read.query['id'], 'eq.m-1');
      expect(read.query['select'], contains('walkover'));
    },
  );

  group('database refusals', () {
    test('match_started (P0001) is Conflict(matchAlreadyStarted)', () async {
      server.reply = StubReply(400, _error('P0001', 'match_started'));

      final error = _errorOf(await service.recordWalkover('m-1', 't-1'));

      expect(error, isA<Conflict>());
      expect((error as Conflict).kind, ConflictKind.matchAlreadyStarted);
    });

    test('match_finished (P0001) is Conflict(matchFinished)', () async {
      server.reply = StubReply(400, _error('P0001', 'match_finished'));

      final error = _errorOf(await service.recordWalkover('m-1', 't-1'));

      expect((error as Conflict).kind, ConflictKind.matchFinished);
    });

    test('invalid_winner (22023) is Validation', () async {
      server.reply = StubReply(400, _error('22023', 'invalid_winner'));

      final error = _errorOf(await service.recordWalkover('m-1', 't-9'));

      expect(error, isA<Validation>());
      expect((error as Validation).fieldErrors, {'winner': 'invalid'});
    });

    test('not_league_admin (42501) is Forbidden', () async {
      server.reply = StubReply(403, _error('42501', 'not_league_admin'));

      expect(
        _errorOf(await service.recordWalkover('m-1', 't-1')),
        isA<Forbidden>(),
      );
    });

    test('a malformed match id (22P02) is NotFound', () async {
      server.reply = StubReply(
        400,
        _error('22P02', 'invalid input syntax for type uuid: "abc"'),
      );

      expect(
        _errorOf(await service.recordWalkover('abc', 't-1')),
        isA<NotFound>(),
      );
    });

    test('a match RLS hides after the call is NotFound', () async {
      server.queue.addAll([const StubReply(200, []), const StubReply(200, [])]);

      expect(
        _errorOf(await service.recordWalkover('m-1', 't-1')),
        isA<NotFound>(),
      );
    });
  });

  group('clearWalkover', () {
    test(
      'calls clear_walkover with the trimmed reason and reads the match',
      () async {
        server.queue.addAll([
          const StubReply(200, []),
          StubReply(200, [_scheduledRow()]),
        ]);

        final result = await service.clearWalkover('m-1', reason: '  wrong  ');

        final match = (result as Ok<Match>).value;
        expect(match.walkover, isFalse);
        expect(match.status, MatchStatus.scheduled);
        final rpc = server.requests[0];
        expect(rpc.path, '/rest/v1/rpc/clear_walkover');
        expect(rpc.body, {'p_match_id': 'm-1', 'p_reason': 'wrong'});
      },
    );

    test(
      'a blank or over-500 reason is Validation and sends nothing',
      () async {
        final blank = _errorOf(
          await service.clearWalkover('m-1', reason: '  '),
        );
        final long = _errorOf(
          await service.clearWalkover('m-1', reason: 'x' * 501),
        );

        expect((blank as Validation).fieldErrors, {'reason': 'required'});
        expect((long as Validation).fieldErrors, {'reason': 'tooLong'});
        expect(server.requests, isEmpty);
      },
    );

    test(
      'next_match_has_referee is Conflict(walkoverNextMatchAssigned)',
      () async {
        server.reply = StubReply(
          400,
          _error('P0001', 'next_match_has_referee'),
        );

        final error = _errorOf(await service.clearWalkover('m-1', reason: 'x'));

        expect(
          (error as Conflict).kind,
          ConflictKind.walkoverNextMatchAssigned,
        );
      },
    );

    test('the S151 locks are Conflict(businessRuleViolation)', () async {
      for (final message in ['group_stage_locked', 'knockout_result_locked']) {
        server.reply = StubReply(403, _error('42501', message));

        final error = _errorOf(await service.clearWalkover('m-1', reason: 'x'));

        expect(
          (error as Conflict).kind,
          ConflictKind.businessRuleViolation,
          reason: message,
        );
      }
    });

    test('not_a_walkover is a conflict, not_league_owner Forbidden', () async {
      server.reply = StubReply(400, _error('P0001', 'not_a_walkover'));
      expect(
        _errorOf(await service.clearWalkover('m-1', reason: 'x')),
        isA<Conflict>(),
      );
      server.reply = StubReply(403, _error('42501', 'not_league_owner'));
      expect(
        _errorOf(await service.clearWalkover('m-1', reason: 'x')),
        isA<Forbidden>(),
      );
    });

    test('reason errors of the database are Validation', () async {
      server.reply = StubReply(400, _error('22023', 'reason_too_long'));
      final error = _errorOf(await service.clearWalkover('m-1', reason: 'x'));
      expect((error as Validation).fieldErrors, {'reason': 'tooLong'});
    });
  });

  group('setsToWin (get_match_rules)', () {
    for (final (name, rules, expected) in [
      ('best of 5', 3, 3),
      ('best of 3', 2, 2),
    ]) {
      test('$name reads sets_to_win $expected', () async {
        server.reply = StubReply(200, {
          'format_version': 1,
          'sets_to_win': rules,
        });

        final result = await service.setsToWin('m-1');

        expect((result as Ok<int>).value, expected);
        final rpc = server.requests.single;
        expect(rpc.path, '/rest/v1/rpc/get_match_rules');
        expect(rpc.body, {'p_match_id': 'm-1'});
      });
    }

    test('a refusal (not_match_referee, 42501) is Forbidden', () async {
      server.reply = StubReply(403, _error('42501', 'not_match_referee'));

      expect(_errorOf(await service.setsToWin('m-1')), isA<Forbidden>());
    });

    test('rules without sets_to_win are Unknown', () async {
      server.reply = const StubReply(200, {'format_version': 1});

      expect(_errorOf(await service.setsToWin('m-1')), isA<Unknown>());
    });

    test('a malformed match id (22P02) is NotFound', () async {
      server.reply = StubReply(
        400,
        _error('22P02', 'invalid input syntax for type uuid: "abc"'),
      );

      expect(_errorOf(await service.setsToWin('abc')), isA<NotFound>());
    });
  });
}

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};

Map<String, dynamic> _walkoverRow() => {
  'id': 'm-1',
  'scheduled_at': '2026-12-07T10:30:00+00:00',
  'status': 'FINISHED',
  'home_score': 3,
  'away_score': 0,
  'set_scores': {
    'sets': [
      {'home': 25, 'away': 0},
      {'home': 25, 'away': 0},
      {'home': 25, 'away': 0},
    ],
  },
  'started_at': null,
  'stats_status': 'none',
  'walkover': true,
  'home_team': {'id': 't-1', 'name': 'Red Hawks', 'logo_url': null},
  'away_team': {'id': 't-2', 'name': 'Blue Foxes', 'logo_url': null},
};

Map<String, dynamic> _error(String code, String message) => {
  'code': code,
  'message': message,
  'details': null,
  'hint': null,
};

Map<String, dynamic> _scheduledRow() => {
  ..._walkoverRow(),
  'status': 'SCHEDULED',
  'home_score': null,
  'away_score': null,
  'set_scores': null,
  'walkover': false,
};
