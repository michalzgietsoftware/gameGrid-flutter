import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/services/supabase/supabase_team_link_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:game_grid/services/team_link_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/stub_http_server.dart';

/// SupabaseTeamLinkService inbox reads (S98): incomingRequests and pendingForLeague on the loopback
/// stub. Split from supabase_team_link_service_test.dart to keep both files under 500 lines.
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

  group('incomingRequests', () {
    test('selects pending requests of the caller, newest first', () async {
      server.reply = const StubReply(200, []);

      await service.incomingRequests();

      final request = server.single();
      expect(request.method, 'GET');
      expect(request.path, '/rest/v1/team_link_requests');
      expect(request.query['status'], 'eq.pending');
      expect(
        request.query['team_profiles.team_managers.user_id'],
        'eq.user-me',
      );
      expect(request.query['order'], 'created_at.desc.nullslast');
      expect(request.query['select'], contains('teams(name,leagues('));
      expect(request.query['select'], contains('team_profiles!inner('));
    });

    test('maps the embedded league and profile names', () async {
      server.reply = StubReply(200, [_requestRow()]);

      final requests =
          (await service.incomingRequests() as Ok<List<TeamLinkRequest>>).value;

      expect(requests.single.id, 'r1');
      expect(requests.single.status, TeamLinkStatus.pending);
      expect(requests.single.teamName, 'Aces');
      expect(requests.single.profileName, 'Blue Foxes');
      expect(requests.single.leagueName, 'Summer Cup');
      expect(requests.single.season, '2027');
      expect(requests.single.leagueIsPublic, isTrue);
      expect(requests.single.createdAt, DateTime.utc(2026, 12, 16, 9));
    });

    test('a hidden league embed (null) keeps the request', () async {
      final row = _requestRow()..['teams'] = {'name': 'Aces', 'leagues': null};
      server.reply = StubReply(200, [row]);

      final request =
          (await service.incomingRequests() as Ok<List<TeamLinkRequest>>)
              .value
              .single;

      expect(request.teamName, 'Aces');
      expect(request.leagueName, isNull);
      expect(request.season, isNull);
      expect(request.leagueIsPublic, isNull);
    });

    test('no session is Unauthenticated with no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.incomingRequests()),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });

    test('a network failure is Network', () async {
      final offline = SupabaseClient('http://127.0.0.1:1', 'anon-key');
      addTearDown(offline.dispose);
      final offlineService = SupabaseTeamLinkService(
        provider: SupabaseProvider(client: offline),
        currentUserId: () => 'user-me',
      );

      expect(_errorOf(await offlineService.incomingRequests()), isA<Network>());
    });
  });

  group('pendingForLeague', () {
    test(
      'filters pending requests by the entry league, newest first',
      () async {
        server.reply = const StubReply(200, []);

        await service.pendingForLeague('league-1');

        final request = server.single();
        expect(request.method, 'GET');
        expect(request.path, '/rest/v1/team_link_requests');
        expect(request.query['status'], 'eq.pending');
        expect(request.query['teams.league_id'], 'eq.league-1');
        expect(request.query['order'], 'created_at.desc.nullslast');
        expect(request.query['select'], contains('teams!inner('));
      },
    );

    test('maps the rows with the profile name', () async {
      server.reply = StubReply(200, [_requestRow()..remove('teams')]);

      final request = (await service.pendingForLeague(
        'league-1',
      ) as Ok<List<TeamLinkRequest>>).value.single;

      expect(request.profileName, 'Blue Foxes');
      expect(request.leagueName, isNull);
    });

    test('a malformed league id (22P02) is NotFound', () async {
      server.reply = _pg(400, '22P02', 'invalid input syntax for type uuid');

      expect(_errorOf(await service.pendingForLeague('abc')), isA<NotFound>());
    });

    test('no session is Unauthenticated with no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.pendingForLeague('league-1')),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });
}

/// An inbox row with the S98 embeds: the entry with its league, and the profile.
Map<String, dynamic> _requestRow() => {
  'id': 'r1',
  'team_id': 'team-1',
  'team_profile_id': 'p1',
  'status': 'pending',
  'created_at': '2026-12-16T09:00:00Z',
  'teams': {
    'name': 'Aces',
    'leagues': {'name': 'Summer Cup', 'season_name': '2027', 'is_public': true},
  },
  'team_profiles': {
    'name': 'Blue Foxes',
    'team_managers': [
      {'user_id': 'user-me'},
    ],
  },
};

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
StubReply _pg(int status, String code, String message) => StubReply(status, {
  'code': code,
  'message': message,
  'details': null,
  'hint': null,
});
