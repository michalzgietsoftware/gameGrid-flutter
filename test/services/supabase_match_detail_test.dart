import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';
import 'package:game_grid/services/match_service.dart';
import 'package:game_grid/services/supabase/supabase_match_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// getDetail (S42) against the loopback stub server. The viewer is a function, so the tests cover the
/// owner, another user and a signed-out visitor without a real session.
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

  MatchService serviceFor({String? viewerId}) => SupabaseMatchService(
    provider: SupabaseProvider(client: client),
    currentUserId: () => viewerId,
  );

  group('getDetail request', () {
    test(
      'selects the match by id with both teams and the league embedded',
      () async {
        server.reply = StubReply(200, [_detailRow(isPublic: true)]);

        await serviceFor().getDetail('match-1');

        final request = server.single();
        expect(request.method, 'GET');
        expect(request.path, '/rest/v1/matches');
        expect(request.query['id'], 'eq.match-1');
        expect(request.query['limit'], '1');
        expect(request.query.containsKey('league_id'), isFalse);
        expect(
          request.query['select'],
          'id,scheduled_at,status,home_score,away_score,set_scores,'
          'started_at,stats_status,walkover,stage_id,'
          'home_team:home_team_id(id,name,logo_url),'
          'away_team:away_team_id(id,name,logo_url),'
          'league:league_id(id,name,season_name,user_id,is_public,archived_at)',
        );
      },
    );
  });

  group('getDetail mapping', () {
    test('maps the match and the league of a public match', () async {
      server.reply = StubReply(200, [
        _detailRow(
          isPublic: true,
          status: 'FINISHED',
          homeScore: 3,
          awayScore: 1,
        ),
      ]);

      final result = await serviceFor().getDetail('match-1');

      final detail = (result as Ok<MatchDetail>).value;
      expect(detail.match.id, 'match-1');
      expect(detail.match.status, MatchStatus.finished);
      expect(detail.match.homeScore, 3);
      expect(detail.match.homeTeam.name, 'Red Hawks');
      expect(detail.match.awayTeam.logoUrl, 'https://cdn.example/fox.png');
      expect(detail.league.id, 'league-1');
      expect(detail.league.name, 'Friday League');
      expect(detail.league.seasonName, '2026/27');
      expect(detail.league.ownerId, 'user-owner');
      expect(detail.league.isPublic, isTrue);
    });
  });

  group('getDetail visibility', () {
    test('public league: anonymous visitor gets the match', () async {
      server.reply = StubReply(200, [_detailRow(isPublic: true)]);

      final result = await serviceFor().getDetail('match-1');

      expect(result, isA<Ok<MatchDetail>>());
    });

    test('private league: the owner gets the match', () async {
      server.reply = StubReply(200, [_detailRow(isPublic: false)]);

      final result = await serviceFor(viewerId: 'user-owner')
          .getDetail('match-1');

      expect(result, isA<Ok<MatchDetail>>());
    });

    test('private league: another signed-in user gets NotFound', () async {
      server.reply = StubReply(200, [_detailRow(isPublic: false)]);

      final error = _errorOf(
        await serviceFor(viewerId: 'user-other').getDetail('match-1'),
      );

      expect(error, isA<NotFound>());
    });

    test(
      'private league: a signed-out visitor gets NotFound, not Forbidden',
      () async {
        server.reply = StubReply(200, [_detailRow(isPublic: false)]);

        final error = _errorOf(await serviceFor().getDetail('match-1'));

        expect(error, isA<NotFound>());
      },
    );

    test('a league hidden by RLS (null embed) is NotFound', () async {
      server.reply = StubReply(200, [
        _detailRow(isPublic: true)..['league'] = null,
      ]);

      final error = _errorOf(await serviceFor().getDetail('match-1'));

      expect(error, isA<NotFound>());
    });
  });

  group('getDetail not found', () {
    test('an unknown id (empty result) is NotFound', () async {
      server.reply = const StubReply(200, []);

      final error = _errorOf(await serviceFor().getDetail('match-missing'));

      expect(error, isA<NotFound>());
    });

    test('a malformed id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      final error = _errorOf(await serviceFor().getDetail('abc'));

      expect(error, isA<NotFound>());
    });

    test('an unreachable server is Network', () async {
      final offline = SupabaseClient('http://127.0.0.1:1', 'anon-key');
      addTearDown(offline.dispose);
      final offlineService = SupabaseMatchService(
        provider: SupabaseProvider(client: offline),
      );

      expect(
        _errorOf(await offlineService.getDetail('match-1')),
        isA<Network>(),
      );
    });
  });
}

Map<String, dynamic> _detailRow({
  required bool isPublic,
  String status = 'SCHEDULED',
  int? homeScore,
  int? awayScore,
}) => {
  'id': 'match-1',
  'scheduled_at': '2026-12-07T10:30:00+00:00',
  'status': status,
  'home_score': homeScore,
  'away_score': awayScore,
  'set_scores': null,
  'started_at': null,
  'stats_status': 'none',
  'home_team': {'id': 't-1', 'name': 'Red Hawks', 'logo_url': null},
  'away_team': {
    'id': 't-2',
    'name': 'Blue Foxes',
    'logo_url': 'https://cdn.example/fox.png',
  },
  'league': {
    'id': 'league-1',
    'name': 'Friday League',
    'season_name': '2026/27',
    'user_id': 'user-owner',
    'is_public': isPublic,
  },
};

const Map<String, dynamic> _pgrstBadUuid = {
  'code': '22P02',
  'message': 'invalid input syntax for type uuid: "abc"',
  'details': null,
  'hint': null,
};

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
