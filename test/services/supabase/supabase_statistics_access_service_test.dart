import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/statistics_grant.dart';
import 'package:game_grid/services/statistics_access_service.dart';
import 'package:game_grid/services/supabase/supabase_statistics_access_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/app_error_matchers.dart';
import '../../helpers/stub_http_server.dart';

/// The statistics access RPCs (S112 service over S110) on the loopback stub server.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late StatisticsAccessService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseStatisticsAccessService(
      provider: SupabaseProvider(client: client),
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  test('list keeps the grants and listImplicit the via-role rows', () async {
    server.reply = const StubReply(200, [
      {
        'grant_id': 'g1',
        'user_id': 'u1',
        'display_name': 'Ann',
        'match_id': null,
        'via_role': null,
        'granted_at': '2027-01-02T10:00:00Z',
      },
      {
        'grant_id': null,
        'user_id': 'u2',
        'display_name': 'Bob',
        'match_id': null,
        'via_role': 'statistician',
        'granted_at': null,
      },
    ]);

    final grants = await service.list('tp-1');
    final readers = await service.listImplicit('tp-1');

    expect(grants, isA<Ok<List<StatisticsGrant>>>());
    final grant = (grants as Ok<List<StatisticsGrant>>).value.single;
    expect(grant.id, 'g1');
    expect(grant.userDisplayName, 'Ann');
    expect(grant.matchId, isNull);
    final reader = (readers as Ok<List<ImplicitStatisticsReader>>).value.single;
    expect(reader.viaRole, 'statistician');
    expect(reader.userDisplayName, 'Bob');
    expect(server.requests.first.path, '/rest/v1/rpc/list_statistics_access');
    expect(server.requests.first.body, {'p_team_profile_id': 'tp-1'});
  });

  test('grant returns the new grant with its display name', () async {
    server.reply = const StubReply(200, {
      'id': 'g9',
      'team_profile_id': 'tp-1',
      'user_id': 'u3',
      'match_id': 'm-1',
      'granted_at': '2027-01-02T10:00:00Z',
      'display_name': 'Cy',
    });

    final result = await service.grant(
      'tp-1',
      email: 'cy@test.io',
      matchId: 'm-1',
    );

    final grant = (result as Ok<StatisticsGrant>).value;
    expect(grant.id, 'g9');
    expect(grant.userDisplayName, 'Cy');
    expect(grant.matchId, 'm-1');
    final request = server.single();
    expect(request.path, '/rest/v1/rpc/grant_statistics_access');
    expect(request.body, {
      'p_team_profile_id': 'tp-1',
      'p_email': 'cy@test.io',
      'p_match_id': 'm-1',
    });
  });

  test('user_not_found and already_has_access are returned answers', () async {
    server.reply = const StubReply(200, {'error': 'user_not_found'});
    expect(
      ((await service.grant('tp-1', email: 'x@test.io')) as Err).error,
      isConflict(ConflictKind.statsUserNotFound),
    );

    server.reply = const StubReply(200, {'error': 'already_has_access'});
    expect(
      ((await service.grant('tp-1', email: 'x@test.io')) as Err).error,
      isConflict(ConflictKind.statsAlreadyHasAccess),
    );
  });

  test('not_authenticated is Unauthenticated', () async {
    server.reply = StubReply(400, {
      'code': '42501',
      'message': 'not_authenticated',
      'details': null,
      'hint': null,
    });

    final result = await service.myGrants();

    expect(result, isA<Err<List<MyStatisticsGrant>>>());
    expect(
      (result as Err<List<MyStatisticsGrant>>).error,
      isA<Unauthenticated>(),
    );
  });

  test('not_allowed is Forbidden and no session sends no request', () async {
    server.reply = StubReply(400, {
      'code': '42501',
      'message': 'not_allowed',
      'details': null,
      'hint': null,
    });

    final result = await service.listMatches('tp-1');

    expect((result as Err).error, isA<Forbidden>());
  });

  test('my grants carry the team and the match label', () async {
    server.reply = const StubReply(200, [
      {
        'grant_id': 'g1',
        'team_profile_id': 'tp-1',
        'team_name': 'Aces',
        'match_id': 'm-1',
        'match_label': 'Aces - Wolves',
        'granted_at': '2027-01-02T10:00:00Z',
      },
    ]);

    final result = await service.myGrants();

    final grant = (result as Ok<List<MyStatisticsGrant>>).value.single;
    expect(grant.teamName, 'Aces');
    expect(grant.matchLabel, 'Aces - Wolves');
    expect(server.single().path, '/rest/v1/rpc/my_statistics_grants');
  });

  test('revoke and listMatches send their parameters', () async {
    server.reply = const StubReply(200, '');
    expect(await service.revoke('g1'), isA<Ok<void>>());
    expect(server.single().body, {'p_grant_id': 'g1'});

    server.requests.clear();
    server.reply = const StubReply(200, [
      {
        'match_id': 'm-1',
        'league_name': 'Summer',
        'match_label': 'Aces - Wolves',
        'scheduled_at': '2027-01-09T18:00:00Z',
        'status': 'SCHEDULED',
      },
    ]);
    final result = await service.listMatches('tp-1');
    final match = (result as Ok<List<StatisticsMatch>>).value.single;
    expect(match.label, 'Aces - Wolves');
    expect(match.leagueName, 'Summer');
    expect(server.single().path, '/rest/v1/rpc/list_team_statistics_matches');
  });
}
