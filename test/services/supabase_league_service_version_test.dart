import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/services/league_service.dart';
import 'package:game_grid/services/supabase/supabase_league_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// Optimistic concurrency (S24) on the stub server: archive is a compare-and-set on `version`, and
/// the status RPC is mapped from its (success, new_version, error_message) row.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  String? currentUser = 'user-1';
  late LeagueService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    currentUser = 'user-1';
    service = SupabaseLeagueService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => currentUser,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('archive compare-and-set', () {
    test('the PATCH filters on the expected version and the owner', () async {
      server.queue.addAll([
        const StubReply(200, [
          {'status': 'STARTED'},
        ]),
        const StubReply(200, [
          {'id': 'league-1'},
        ]),
      ]);

      expect(await service.archive('league-1', 4), isA<Ok<void>>());

      final patch = server.requests.last;
      expect(patch.method, 'PATCH');
      expect(patch.query['version'], 'eq.4');
      expect(patch.query['id'], 'eq.league-1');
      expect(patch.query['user_id'], 'eq.user-1');
      // The trigger bumps the version; the client sends only archived_at.
      expect((patch.body as Map<String, dynamic>).keys, ['archived_at']);
    });

    test(
      'stale version: Conflict(versionMismatch) after the no-row write',
      () async {
        server.queue.addAll([
          const StubReply(200, [
            {'status': 'STARTED'},
          ]),
          // The compare-and-set matches no row.
          const StubReply(200, []),
          // The follow-up read finds the league at a newer version.
          const StubReply(200, [
            {'version': 5},
          ]),
        ]);

        final error = _errorOf(await service.archive('league-1', 4));

        expect(error, isA<Conflict>());
        expect((error as Conflict).kind, ConflictKind.versionMismatch);
        expect(server.requests.map((r) => r.method), ['GET', 'PATCH', 'GET']);
      },
    );

    test('row gone or not owned after the no-row write is NotFound', () async {
      server.queue.addAll([
        const StubReply(200, [
          {'status': 'STARTED'},
        ]),
        const StubReply(200, []),
        const StubReply(200, []),
      ]);

      expect(_errorOf(await service.archive('league-1', 4)), isA<NotFound>());
    });

    test(
      'same version but no row written means the status refused it',
      () async {
        server.queue.addAll([
          const StubReply(200, [
            {'status': 'STARTED'},
          ]),
          const StubReply(200, []),
          const StubReply(200, [
            {'version': 4},
          ]),
        ]);

        final error = _errorOf(await service.archive('league-1', 4));

        expect(
          (error as Conflict).kind,
          ConflictKind.leagueStateForbidsArchive,
        );
      },
    );
  });

  group('transitionStatus (transition_league_status_safe)', () {
    StubReply rpcRow({
      required bool success,
      int? newVersion,
      String? message,
    }) => StubReply(200, [
      {'success': success, 'new_version': newVersion, 'error_message': message},
    ]);

    test('posts the three parameters and returns the new version', () async {
      server.reply = rpcRow(success: true, newVersion: 4);

      final result = await service.transitionStatus(
        'league-1',
        3,
        LeagueStatus.started,
      );

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/transition_league_status_safe');
      expect(request.body, {
        'p_league_id': 'league-1',
        'p_expected_version': 3,
        'p_new_status': 'STARTED',
      });
      expect((result as Ok<int>).value, 4);
    });

    test('"Version mismatch" message is versionMismatch', () async {
      server.reply = rpcRow(
        success: false,
        newVersion: 5,
        message: 'Version mismatch - league was updated by another process',
      );

      final error = _errorOf(
        await service.transitionStatus('league-1', 3, LeagueStatus.started),
      );

      expect((error as Conflict).kind, ConflictKind.versionMismatch);
    });

    test('"already in target status" is invalidStatusTransition', () async {
      server.reply = rpcRow(
        success: false,
        newVersion: 3,
        message: 'League is already in target status',
      );

      final error = _errorOf(
        await service.transitionStatus('league-1', 3, LeagueStatus.started),
      );

      expect((error as Conflict).kind, ConflictKind.invalidStatusTransition);
    });

    test('backward transition is invalidStatusTransition', () async {
      server.reply = rpcRow(
        success: false,
        newVersion: 3,
        message: 'Invalid status transition - cannot move backward',
      );

      final error = _errorOf(
        await service.transitionStatus('league-1', 3, LeagueStatus.planned),
      );

      expect((error as Conflict).kind, ConflictKind.invalidStatusTransition);
    });

    test('"League not found" is NotFound', () async {
      server.reply = rpcRow(
        success: false,
        newVersion: 0,
        message: 'League not found',
      );

      expect(
        _errorOf(
          await service.transitionStatus('league-1', 3, LeagueStatus.started),
        ),
        isA<NotFound>(),
      );
    });

    test('unrecognised message is Unknown', () async {
      server.reply = rpcRow(
        success: false,
        newVersion: 3,
        message: 'something new',
      );

      expect(
        _errorOf(
          await service.transitionStatus('league-1', 3, LeagueStatus.started),
        ),
        isA<Unknown>(),
      );
    });

    test('RPC 42501 (not an owner or admin) is Forbidden', () async {
      server.reply = const StubReply(403, {
        'code': '42501',
        'message': 'not_league_admin',
        'details': null,
        'hint': null,
      });

      expect(
        _errorOf(
          await service.transitionStatus('league-1', 3, LeagueStatus.started),
        ),
        isA<Forbidden>(),
      );
    });

    test('malformed uuid (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(
        _errorOf(
          await service.transitionStatus('abc', 3, LeagueStatus.started),
        ),
        isA<NotFound>(),
      );
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(
        _errorOf(
          await service.transitionStatus('league-1', 3, LeagueStatus.started),
        ),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });
}

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};

const Map<String, dynamic> _pgrstBadUuid = {
  'code': '22P02',
  'message': 'invalid input syntax for type uuid: "abc"',
  'details': null,
  'hint': null,
};
