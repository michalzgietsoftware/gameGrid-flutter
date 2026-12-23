import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/my_referee_assignment.dart';
import 'package:game_grid/services/match_referee_service.dart';
import 'package:game_grid/services/supabase/supabase_match_referee_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/stub_http_server.dart';

/// SupabaseMatchRefereeService (S64) on the loopback stub: the real PostgREST client, so the tests assert the
/// RPC path, the parameters and the mapped results.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  String? currentUser = 'user-owner';
  late MatchRefereeService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    currentUser = 'user-owner';
    service = SupabaseMatchRefereeService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => currentUser,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  AppError errorOf(Result<Object?> result) => (result as Err<Object?>).error;

  test(
    'listForLeague calls list_league_match_referees and maps the rows',
    () async {
      server.reply = const StubReply(200, [
        {
          'match_id': 'm1',
          'referee_user_id': 'r1',
          'display_name': 'Ann',
          'avatar_url': 'https://img.test/a.png',
          'status': 'pending',
          'responded_at': null,
        },
        {
          'match_id': 'm2',
          'referee_user_id': 'r2',
          'display_name': null,
          'avatar_url': null,
          'status': 'declined',
          'responded_at': '2026-12-20T10:00:00Z',
        },
      ]);

      final result = await service.listForLeague('league-1');

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/list_league_match_referees');
      expect(request.body, {'p_league_id': 'league-1'});
      final rows = (result as Ok<List<MatchReferee>>).value;
      expect(rows.map((r) => r.status), [
        RefereeStatus.pending,
        RefereeStatus.declined,
      ]);
      expect(rows.first.displayName, 'Ann');
      expect(rows.last.displayName, isNull);
    },
  );

  test(
    'a malformed league id is NotFound; a non-member is Forbidden',
    () async {
      server.reply = const StubReply(400, {
        'code': '22P02',
        'message': 'invalid input syntax for type uuid: "x"',
        'details': null,
        'hint': null,
      });
      expect(errorOf(await service.listForLeague('x')), isA<NotFound>());

      server.reply = const StubReply(403, {
        'code': '42501',
        'message': 'not_league_member',
        'details': null,
        'hint': null,
      });
      expect(
        errorOf(await service.listForLeague('league-1')),
        isA<Forbidden>(),
      );
    },
  );

  test(
    'assign posts the match and the referee and maps the returned row',
    () async {
      server.reply = const StubReply(200, {
        'match_id': 'm1',
        'referee_user_id': 'r1',
        'status': 'pending',
      });

      final result = await service.assign('m1', 'r1');

      final request = server.single();
      expect(request.path, '/rest/v1/rpc/assign_match_referee');
      expect(request.body, {'p_match_id': 'm1', 'p_referee_user_id': 'r1'});
      final row = (result as Ok<MatchReferee>).value;
      expect(row.status, RefereeStatus.pending);
      expect(row.userId, 'r1');
    },
  );

  test('assign refusals map to their kinds', () async {
    final cases = {
      'not_a_referee': const Conflict(ConflictKind.notAReferee),
      'match_already_has_referee': const Conflict(
        ConflictKind.matchAlreadyHasReferee,
      ),
      'match_already_started': const Conflict(ConflictKind.matchAlreadyStarted),
      'match_finished': const Conflict(ConflictKind.matchFinished),
      'not_league_admin': const Forbidden(),
    };
    for (final entry in cases.entries) {
      server.reply = StubReply(entry.key == 'not_league_admin' ? 403 : 400, {
        'code': entry.key == 'not_league_admin' ? '42501' : 'P0001',
        'message': entry.key,
        'details': null,
        'hint': null,
      });
      final error = errorOf(await service.assign('m1', 'r1'));
      expect(error, entry.value, reason: entry.key);
    }
  });

  test('unassign posts the match and maps match_is_live', () async {
    server.reply = const StubReply(200, '');
    expect(await service.unassign('m1'), isA<Ok<void>>());
    expect(server.single().path, '/rest/v1/rpc/unassign_match_referee');

    server.reply = const StubReply(400, {
      'code': 'P0001',
      'message': 'match_is_live',
      'details': null,
      'hint': null,
    });
    expect(
      errorOf(await service.unassign('m1')),
      const Conflict(ConflictKind.matchIsLive),
    );
  });

  test(
    'hasRefereeCapability asks has_capability for the signed-in user',
    () async {
      server.reply = const StubReply(200, true);

      final result = await service.hasRefereeCapability();

      final request = server.single();
      expect(request.path, '/rest/v1/rpc/has_capability');
      expect(request.body, {'p_user': 'user-owner', 'p_cap': 'referee'});
      expect((result as Ok<bool>).value, isTrue);
    },
  );

  test(
    'hasRefereeCapability with no user is Unauthenticated without a request',
    () async {
      currentUser = null;
      expect(
        errorOf(await service.hasRefereeCapability()),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    },
  );

  test('setRefereeCapability posts the flag', () async {
    server.reply = const StubReply(200, '');
    expect(await service.setRefereeCapability(true), isA<Ok<void>>());
    final request = server.single();
    expect(request.path, '/rest/v1/rpc/set_referee_capability');
    expect(request.body, {'p_on': true});
  });

  test(
    'myAssignments calls my_referee_assignments and maps the rows',
    () async {
      server.reply = const StubReply(200, [
        {
          'match_id': 'm1',
          'league_name': 'Spring Cup',
          'season_name': '2027',
          'home_team_name': 'Blue',
          'away_team_name': 'Red',
          'scheduled_at': '2027-01-10T17:00:00+00:00',
          'status': 'confirmed',
        },
      ]);
      final result = await service.myAssignments();
      expect(server.single().path, '/rest/v1/rpc/my_referee_assignments');
      final rows = (result as Ok<List<MyRefereeAssignment>>).value;
      expect(rows.single.matchId, 'm1');
      expect(rows.single.leagueName, 'Spring Cup');
      expect(rows.single.status, RefereeStatus.confirmed);
      expect(rows.single.scheduledAt, DateTime.utc(2027, 1, 10, 17));
    },
  );

  test('respond posts the match and the answer', () async {
    server.reply = const StubReply(200, {
      'match_id': 'm1',
      'referee_user_id': 'user-owner',
      'status': 'declined',
    });
    expect(await service.respond('m1', accept: false), isA<Ok<void>>());
    final request = server.single();
    expect(request.path, '/rest/v1/rpc/respond_match_referee');
    expect(request.body, {'p_match_id': 'm1', 'p_accept': false});
  });

  test('respond maps assignment_not_pending to a rule conflict', () async {
    server.reply = const StubReply(400, {
      'code': 'P0001',
      'message': 'assignment_not_pending',
      'details': null,
      'hint': null,
    });
    expect(errorOf(await service.respond('m1', accept: true)), isA<Conflict>());
  });
}
