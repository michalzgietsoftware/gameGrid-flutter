import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/services/supabase/supabase_tournament_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:game_grid/services/tournament_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../fakes/fake_tournament_service.dart';
import '../helpers/stub_http_server.dart';

/// [TournamentService.generatePlayoffBracket] (S157) against the loopback stub: the RPC request, the answer and the
/// database refusals mapped to AppErrors. The fake is checked at the end.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late TournamentService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseTournamentService(
      provider: SupabaseProvider(client: client),
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  test(
    'calls generate_playoff_bracket and returns the matches created',
    () async {
      server.reply = const StubReply(200, {
        'stage_id': 's-1',
        'nodes': 8,
        'matches': 2,
        'byes': 2,
      });

      final result = await service.generatePlayoffBracket('l-1');

      expect((result as Ok<int>).value, 2);
      final rpc = server.requests.single;
      expect(rpc.method, 'POST');
      expect(rpc.path, '/rest/v1/rpc/generate_playoff_bracket');
      expect(rpc.body, {'p_league_id': 'l-1'});
    },
  );

  group('database refusals', () {
    test(
      'playoff_tie_blocks (42501) is Conflict(businessRuleViolation)',
      () async {
        server.reply = StubReply(403, _error('42501', 'playoff_tie_blocks'));

        final error = _errorOf(await service.generatePlayoffBracket('l-1'));

        expect(error, isA<Conflict>());
        expect((error as Conflict).kind, ConflictKind.businessRuleViolation);
      },
    );

    test(
      'stage_not_ready (42501) is Conflict(businessRuleViolation)',
      () async {
        server.reply = StubReply(403, _error('42501', 'stage_not_ready'));

        final error = _errorOf(await service.generatePlayoffBracket('l-1'));

        expect((error as Conflict).kind, ConflictKind.businessRuleViolation);
      },
    );

    test('not_league_admin (42501) is Forbidden', () async {
      server.reply = StubReply(403, _error('42501', 'not_league_admin'));

      final error = _errorOf(await service.generatePlayoffBracket('l-1'));

      expect(error, isA<Forbidden>());
    });

    test('a malformed league id (22P02) is NotFound', () async {
      server.reply = StubReply(
        400,
        _error('22P02', 'invalid input syntax for type uuid: "x"'),
      );

      final error = _errorOf(await service.generatePlayoffBracket('x'));

      expect(error, isA<NotFound>());
    });

    test('an unexpected answer is Unknown', () async {
      server.reply = const StubReply(200, []);

      final error = _errorOf(await service.generatePlayoffBracket('l-1'));

      expect(error, isA<Unknown>());
    });
  });

  group('FakeTournamentService', () {
    test('records the call and returns the configured matches', () async {
      final fake = FakeTournamentService()..matchesCreated = 4;

      final result = await fake.generatePlayoffBracket('l-9');

      expect((result as Ok<int>).value, 4);
      expect(fake.recorder.calls.single.method, 'generatePlayoffBracket');
      expect(fake.recorder.calls.single.args, ['l-9']);
    });

    test('returns the configured error', () async {
      final fake = FakeTournamentService()..error = const Forbidden();

      final result = await fake.generatePlayoffBracket('l-9');

      expect(_errorOf(result), isA<Forbidden>());
    });
  });
}

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};

Map<String, dynamic> _error(String code, String message) => {
  'code': code,
  'message': message,
  'details': null,
  'hint': null,
};
