import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/models/team_profile_suggestion.dart';
import 'package:game_grid/services/supabase/supabase_team_link_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:game_grid/services/team_link_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/stub_http_server.dart';

/// SupabaseTeamLinkService (S94, S98) on the loopback stub: the real PostgREST client, so the tests
/// assert the actual RPC and table requests (path, query, body) and the mapped results.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  String? currentUser = 'user-me';
  late TeamLinkService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    currentUser = 'user-me';
    service = SupabaseTeamLinkService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => currentUser,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('search', () {
    test('calls search_team_profiles with the query and the limit', () async {
      server.reply = const StubReply(200, []);

      await service.search('Blue', limit: 5);

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/search_team_profiles');
      expect(request.body, {'p_query': 'Blue', 'p_limit': 5});
    });

    test('defaults the limit to 10', () async {
      server.reply = const StubReply(200, []);

      await service.search('Blu');

      expect(server.single().body, {'p_query': 'Blu', 'p_limit': 10});
    });

    test('maps the rows to suggestions, with the manager flag', () async {
      server.reply = StubReply(200, [
        {
          'id': 'p1',
          'name': 'Blue Foxes',
          'city': 'Kraków',
          'logo_url': null,
          'has_manager': true,
        },
        {
          'id': 'p2',
          'name': 'Blue Owls',
          'city': null,
          'logo_url': 'https://cdn.example/owls.png',
          'has_manager': false,
        },
      ]);

      final result = await service.search('blue');

      expect((result as Ok<List<TeamProfileSuggestion>>).value, [
        const TeamProfileSuggestion(
          id: 'p1',
          name: 'Blue Foxes',
          city: 'Kraków',
          hasManager: true,
        ),
        const TeamProfileSuggestion(
          id: 'p2',
          name: 'Blue Owls',
          logoUrl: 'https://cdn.example/owls.png',
          hasManager: false,
        ),
      ]);
    });

    test('an empty answer is an empty list', () async {
      server.reply = const StubReply(200, []);

      final result = await service.search('ab');

      expect((result as Ok<List<TeamProfileSuggestion>>).value, isEmpty);
    });

    test('no session is Unauthenticated with no request', () async {
      currentUser = null;

      expect(_errorOf(await service.search('Blue')), isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });

    test('a network failure is Network', () async {
      final offline = SupabaseClient('http://127.0.0.1:1', 'anon-key');
      addTearDown(offline.dispose);
      final offlineService = SupabaseTeamLinkService(
        provider: SupabaseProvider(client: offline),
        currentUserId: () => 'user-me',
      );

      expect(_errorOf(await offlineService.search('Blue')), isA<Network>());
    });
  });

  group('requestLink', () {
    test('calls request_team_link with the entry and the profile', () async {
      server.reply = StubReply(200, [
        {'request_id': 'r1', 'status': 'pending'},
      ]);

      await service.requestLink(teamId: 'team-1', teamProfileId: 'p1');

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/request_team_link');
      expect(request.body, {'p_team_id': 'team-1', 'p_team_profile_id': 'p1'});
    });

    test('a team with a manager returns a pending result', () async {
      server.reply = StubReply(200, [
        {'request_id': 'r1', 'status': 'pending'},
      ]);

      final result = await service.requestLink(
        teamId: 'team-1',
        teamProfileId: 'p1',
      );

      final value = (result as Ok<TeamLinkResult>).value;
      expect(value.requestId, 'r1');
      expect(value.status, TeamLinkStatus.pending);
      expect(value.isLinked, isFalse);
    });

    test('a team without a manager is linked at once (accepted)', () async {
      server.reply = StubReply(200, [
        {'request_id': 'r2', 'status': 'accepted'},
      ]);

      final result = await service.requestLink(
        teamId: 'team-1',
        teamProfileId: 'p1',
      );

      final value = (result as Ok<TeamLinkResult>).value;
      expect(value.status, TeamLinkStatus.accepted);
      expect(value.isLinked, isTrue);
    });

    test('a single object answer is read as one row', () async {
      server.reply = const StubReply(200, {
        'request_id': 'r3',
        'status': 'pending',
      });

      final result = await service.requestLink(
        teamId: 'team-1',
        teamProfileId: 'p1',
      );

      expect((result as Ok<TeamLinkResult>).value.requestId, 'r3');
    });

    test('an empty answer is Unknown, not a silent success', () async {
      server.reply = const StubReply(200, []);

      expect(
        _errorOf(
          await service.requestLink(teamId: 'team-1', teamProfileId: 'p1'),
        ),
        isA<Unknown>(),
      );
    });

    test('an entry already linked is Conflict(teamAlreadyLinked)', () async {
      server.reply = _pg(400, 'P0001', 'team_already_linked');

      final error = _errorOf(
        await service.requestLink(teamId: 'team-1', teamProfileId: 'p1'),
      );

      expect((error as Conflict).kind, ConflictKind.teamAlreadyLinked);
    });

    test('a pending request is Conflict(linkRequestPending)', () async {
      server.reply = _pg(400, 'P0001', 'link_request_pending');

      final error = _errorOf(
        await service.requestLink(teamId: 'team-1', teamProfileId: 'p1'),
      );

      expect((error as Conflict).kind, ConflictKind.linkRequestPending);
    });

    test('an unknown profile is Conflict(teamProfileNotFound)', () async {
      server.reply = _pg(400, 'P0001', 'team_profile_not_found');

      final error = _errorOf(
        await service.requestLink(teamId: 'team-1', teamProfileId: 'p9'),
      );

      expect((error as Conflict).kind, ConflictKind.teamProfileNotFound);
    });

    test('an unknown entry (P0002) is NotFound', () async {
      server.reply = _pg(404, 'P0002', 'team_not_found');

      expect(
        _errorOf(
          await service.requestLink(teamId: 'team-x', teamProfileId: 'p1'),
        ),
        isA<NotFound>(),
      );
    });

    test('a caller who is not a league admin is Forbidden', () async {
      server.reply = _pg(403, '42501', 'not_league_admin');

      expect(
        _errorOf(
          await service.requestLink(teamId: 'team-1', teamProfileId: 'p1'),
        ),
        isA<Forbidden>(),
      );
    });

    test('a malformed entry id (22P02) is NotFound', () async {
      server.reply = _pg(400, '22P02', 'invalid input syntax for type uuid');

      expect(
        _errorOf(await service.requestLink(teamId: 'abc', teamProfileId: 'p1')),
        isA<NotFound>(),
      );
    });

    test('no session is Unauthenticated with no request', () async {
      currentUser = null;

      expect(
        _errorOf(
          await service.requestLink(teamId: 'team-1', teamProfileId: 'p1'),
        ),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('respond', () {
    test('calls respond_team_link with the request and the decision', () async {
      server.reply = StubReply(200, [
        {'request_id': 'r1', 'status': 'accepted'},
      ]);

      final result = await service.respond('r1', accept: true);

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/respond_team_link');
      expect(request.body, {'p_request_id': 'r1', 'p_accept': true});
      expect(result, isA<Ok<void>>());
    });

    test('a decline sends accept false', () async {
      server.reply = const StubReply(200, []);

      await service.respond('r1', accept: false);

      expect(server.single().body, {'p_request_id': 'r1', 'p_accept': false});
    });

    test('a request not pending is Conflict(linkRequestNotPending)', () async {
      server.reply = _pg(400, 'P0001', 'link_request_not_pending');

      final error = _errorOf(await service.respond('r1', accept: true));

      expect((error as Conflict).kind, ConflictKind.linkRequestNotPending);
    });

    test('a caller who is not a manager is Forbidden', () async {
      server.reply = _pg(403, '42501', 'not_team_manager');

      expect(
        _errorOf(await service.respond('r1', accept: true)),
        isA<Forbidden>(),
      );
    });

    test('an unknown request (P0002) is NotFound', () async {
      server.reply = _pg(404, 'P0002', 'link_request_not_found');

      expect(
        _errorOf(await service.respond('r9', accept: true)),
        isA<NotFound>(),
      );
    });

    test('no session is Unauthenticated with no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.respond('r1', accept: true)),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('revoke', () {
    test('calls revoke_team_link_request with the request id', () async {
      server.reply = StubReply(200, [
        {'request_id': 'r1', 'status': 'revoked'},
      ]);

      final result = await service.revoke('r1');

      final request = server.single();
      expect(request.path, '/rest/v1/rpc/revoke_team_link_request');
      expect(request.body, {'p_request_id': 'r1'});
      expect(result, isA<Ok<void>>());
    });

    test('a request not pending is Conflict(linkRequestNotPending)', () async {
      server.reply = _pg(400, 'P0001', 'link_request_not_pending');

      final error = _errorOf(await service.revoke('r1'));

      expect((error as Conflict).kind, ConflictKind.linkRequestNotPending);
    });

    test('a viewer is Forbidden', () async {
      server.reply = _pg(403, '42501', 'not_league_admin');

      expect(_errorOf(await service.revoke('r1')), isA<Forbidden>());
    });
  });

  group('unlink', () {
    test('calls unlink_team with the entry id', () async {
      server.reply = const StubReply(200, []);

      final result = await service.unlink('team-1');

      final request = server.single();
      expect(request.path, '/rest/v1/rpc/unlink_team');
      expect(request.body, {'p_team_id': 'team-1'});
      expect(result, isA<Ok<void>>());
    });

    test('an unlinked entry is Conflict(teamNotLinked)', () async {
      server.reply = _pg(400, 'P0001', 'team_not_linked');

      final error = _errorOf(await service.unlink('team-1'));

      expect((error as Conflict).kind, ConflictKind.teamNotLinked);
    });

    test('a stranger is Forbidden (not_allowed)', () async {
      server.reply = _pg(403, '42501', 'not_allowed');

      expect(_errorOf(await service.unlink('team-1')), isA<Forbidden>());
    });

    test('an unknown entry (P0002) is NotFound', () async {
      server.reply = _pg(404, 'P0002', 'team_not_found');

      expect(_errorOf(await service.unlink('team-9')), isA<NotFound>());
    });

    test('no session is Unauthenticated with no request', () async {
      currentUser = null;

      expect(_errorOf(await service.unlink('team-1')), isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });
  });

  group('addTeamWithLinkRequest (S140)', () {
    test(
      'calls add_team_with_link_request with league, name and profile',
      () async {
        server.reply = StubReply(200, [
          {'team_id': 't1', 'request_id': 'r1', 'status': 'pending'},
        ]);

        final result = await service.addTeamWithLinkRequest(
          leagueId: 'l1',
          name: 'Lions',
          teamProfileId: 'p1',
        );

        final request = server.single();
        expect(request.path, '/rest/v1/rpc/add_team_with_link_request');
        expect(request.body, {
          'p_league_id': 'l1',
          'p_name': 'Lions',
          'p_team_profile_id': 'p1',
        });
        final ok = result as Ok<TeamLinkResult>;
        expect(ok.value.requestId, 'r1');
        expect(ok.value.status, TeamLinkStatus.pending);
      },
    );

    test(
      'a team without managers comes back accepted (linked at once)',
      () async {
        server.reply = StubReply(200, [
          {'team_id': 't1', 'request_id': 'r1', 'status': 'accepted'},
        ]);

        final result = await service.addTeamWithLinkRequest(
          leagueId: 'l1',
          name: 'Lions',
          teamProfileId: 'p2',
        );

        expect((result as Ok<TeamLinkResult>).value.isLinked, isTrue);
      },
    );

    test('a duplicate name is Conflict(duplicateTeamName)', () async {
      server.reply = _pg(400, 'P0001', 'duplicate_team_name');

      final error = _errorOf(
        await service.addTeamWithLinkRequest(
          leagueId: 'l1',
          name: 'Lions',
          teamProfileId: 'p1',
        ),
      );

      expect((error as Conflict).kind, ConflictKind.duplicateTeamName);
    });

    test('a league that is not PLANNED is a Conflict(leagueStateForbidsTeamChange)', () async {
      server.reply = _pg(403, '42501', 'league_not_planned');

      final error = _errorOf(
        await service.addTeamWithLinkRequest(
          leagueId: 'l1',
          name: 'Lions',
          teamProfileId: 'p1',
        ),
      );

      expect(
        (error as Conflict).kind,
        ConflictKind.leagueStateForbidsTeamChange,
      );
    });

    test('a name that is too long is a Validation on name', () async {
      server.reply = _pg(400, 'P0001', 'team_name_too_long');

      final error = _errorOf(
        await service.addTeamWithLinkRequest(
          leagueId: 'l1',
          name: 'x',
          teamProfileId: 'p1',
        ),
      );

      expect((error as Validation).fieldErrors, {'name': 'tooLong'});
    });
  });

  group('declinedForLeague (S140)', () {
    test(
      'reads the declined requests of the league, newest decision first',
      () async {
        server.reply = StubReply(200, [
          {
            'id': 'r9',
            'team_id': 't9',
            'team_profile_id': 'p9',
            'status': 'declined',
            'teams': {'name': 'Bears', 'league_id': 'l1'},
          },
        ]);

        final result = await service.declinedForLeague('l1');

        final request = server.single();
        expect(request.path, '/rest/v1/team_link_requests');
        expect(request.query['status'], 'eq.declined');
        expect(request.query['teams.league_id'], 'eq.l1');
        expect(request.query['order'], 'decided_at.desc.nullslast');
        final rows = (result as Ok<List<TeamLinkRequest>>).value;
        expect(rows.single.teamProfileId, 'p9');
        expect(rows.single.status, TeamLinkStatus.declined);
      },
    );
  });
  group('managesTeam (S165)', () {
    test(
      'true when the caller has a team_managers row for the profile',
      () async {
        server.reply = StubReply(200, [
          {'user_id': 'me'},
        ]);

        final result = await service.managesTeam('p1');

        final request = server.single();
        expect(request.path, '/rest/v1/team_managers');
        expect(request.query['team_profile_id'], 'eq.p1');
        expect(request.query['user_id'], startsWith('eq.'));
        expect((result as Ok<bool>).value, isTrue);
      },
    );

    test('false when RLS returns no row', () async {
      server.reply = const StubReply(200, <Object>[]);

      final result = await service.managesTeam('p1');

      expect((result as Ok<bool>).value, isFalse);
    });
  });
}

/// A PostgREST error body for a raised message (the code is the SQLSTATE the RPC raises with).
StubReply _pg(int status, String code, String message) => StubReply(status, {
  'code': code,
  'message': message,
  'details': null,
  'hint': null,
});

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
