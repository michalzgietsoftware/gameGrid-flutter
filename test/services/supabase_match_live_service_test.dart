import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match_live.dart';
import 'package:game_grid/models/referee_invite.dart';
import 'package:game_grid/services/match_live_service.dart';
import 'package:game_grid/services/supabase/supabase_match_live_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// [MatchLiveService] (S86) against the loopback stub server: the `match_live` read and the two
/// owner RPCs. PostgREST answers a raised exception with its message in the body, so the RPC error
/// rows are driven by the message.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  MatchLiveService service() =>
      SupabaseMatchLiveService(provider: SupabaseProvider(client: client));

  Map<String, dynamic> liveRow() => {
    'match_id': 'm1',
    'rev': 4,
    'home_is_team_a': true,
    'current_set': 2,
    'home_points': 12,
    'away_points': 10,
    'home_sets': 1,
    'away_sets': 0,
    'completed_sets': [
      {'home': 25, 'away': 20},
    ],
    'serving': 'away',
    'updated_at': '2026-12-08T17:05:00Z',
  };

  group('getLive', () {
    test('reads match_live by match id with the live columns', () async {
      server.reply = const StubReply(200, []);

      await service().getLive('m1');

      final request = server.single();
      expect(request.method, 'GET');
      expect(request.path, '/rest/v1/match_live');
      expect(request.query['match_id'], 'eq.m1');
      expect(request.query['limit'], '1');
      expect(
        request.query['select'],
        'match_id,rev,home_is_team_a,current_set,home_points,away_points,'
        'home_sets,away_sets,completed_sets,serving,updated_at',
      );
    });

    test('no row is Ok(null): the match is not live', () async {
      server.reply = const StubReply(200, []);

      final result = await service().getLive('m1');

      expect(result, isA<Ok<MatchLive?>>());
      expect((result as Ok<MatchLive?>).value, isNull);
    });

    test('maps the row, sets and serving', () async {
      server.reply = StubReply(200, [liveRow()]);

      final live = (await service().getLive('m1') as Ok<MatchLive?>).value!;

      expect(live.matchId, 'm1');
      expect(live.rev, 4);
      expect(live.currentSet, 2);
      expect(live.homePoints, 12);
      expect(live.awayPoints, 10);
      expect(live.homeSets, 1);
      expect(live.completedSets.single.home, 25);
      expect(live.serving, ServingSide.away);
    });

    test('a malformed id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, {
        'code': '22P02',
        'message': 'invalid input syntax for type uuid',
      });

      final error = _errorOf(await service().getLive('not-a-uuid'));

      expect(error, isA<NotFound>());
    });
  });

  group('createRefereeInvite', () {
    test('calls the RPC with p_match_id and maps token and expiry', () async {
      server.reply = const StubReply(200, {
        'token': 'abcDEF123_-xyzABC0987',
        'expires_at': '2026-12-08T18:30:00Z',
      });

      final result = await service().createRefereeInvite('m1');

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/create_referee_invite');
      expect(request.body, {'p_match_id': 'm1'});
      final invite = (result as Ok<RefereeInvite>).value;
      expect(invite.token, 'abcDEF123_-xyzABC0987');
      expect(invite.expiresAt, DateTime.utc(2026, 12, 8, 18, 30));
    });

    test('the invite never prints its token', () {
      final invite = RefereeInvite(
        token: 'secret-token',
        expiresAt: DateTime.utc(2026, 12, 8, 18, 30),
      );
      expect(invite.toString().contains('secret-token'), isFalse);
    });
  });

  group('abortLiveMatch', () {
    test('calls the RPC with p_match_id and returns Ok', () async {
      server.reply = const StubReply(200, '');

      final result = await service().abortLiveMatch('m1');

      final request = server.single();
      expect(request.path, '/rest/v1/rpc/abort_live_match');
      expect(request.body, {'p_match_id': 'm1'});
      expect(result, isA<Ok<void>>());
    });
  });

  group('referee RPC errors', () {
    // Every row of agent_docs/error-codes.md "Referee RPCs" that a GameGrid call can reach.
    final cases = <String, Matcher>{
      'not_authenticated': isA<Unauthenticated>(),
      'not_league_owner': isA<Forbidden>(),
      'not_match_referee': isA<Forbidden>(),
      'match_already_started': _kind(ConflictKind.matchAlreadyStarted),
      'match_not_started': _kind(ConflictKind.matchNotStarted),
      'match_finished': _kind(ConflictKind.matchFinished),
      'match_already_has_referee': _kind(ConflictKind.matchAlreadyHasReferee),
      'claim_rate_limited': _kind(ConflictKind.claimRateLimited),
      'stats_status_window_closed': _kind(ConflictKind.statsWindowClosed),
      'invalid_live_payload': isA<Unknown>(),
      'invalid_result': isA<Validation>(),
      'invalid_stats_status': isA<Validation>(),
    };

    cases.forEach((message, matcher) {
      test('"$message" maps to its AppError', () async {
        server.reply = StubReply(400, {
          'code': 'P0001',
          'details': null,
          'hint': null,
          'message': message,
        });

        final error = _errorOf(await service().createRefereeInvite('m1'));

        expect(error, matcher);
      });
    });

    test(
      'a 42501 without a message (no execute privilege) is Forbidden',
      () async {
        server.reply = const StubReply(403, {
          'code': '42501',
          'details': null,
          'hint': null,
          'message': 'permission denied for function abort_live_match',
        });

        final error = _errorOf(await service().abortLiveMatch('m1'));

        expect(error, isA<Forbidden>());
      },
    );

    test('abort on a match that is not live is matchNotStarted', () async {
      server.reply = const StubReply(400, {
        'code': 'P0001',
        'details': null,
        'hint': null,
        'message': 'match_not_started',
      });

      final error = _errorOf(await service().abortLiveMatch('m1'));

      expect(error, _kind(ConflictKind.matchNotStarted));
    });
  });
}

Matcher _kind(ConflictKind kind) =>
    isA<Conflict>().having((e) => e.kind, 'kind', kind);

AppError _errorOf(Result<Object?> result) => (result as Err<Object?>).error;
