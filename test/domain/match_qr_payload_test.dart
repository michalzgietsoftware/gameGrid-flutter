import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/match_qr_payload.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';

void main() {
  group('matchQrPayloadV1 (S44 golden)', () {
    test(
      'payload is byte-identical to the legacy JSON.stringify of MatchQRData',
      () {
        final detail = MatchDetail(
          match: Match(
            id: '3f2b1c0e-0000-4000-8000-000000000003',
            scheduledAt: DateTime.utc(2026, 12, 7, 10, 30),
            status: MatchStatus.scheduled,
            homeTeam: const MatchTeam(
              id: '3f2b1c0e-0000-4000-8000-000000000001',
              name: 'Red Hawks',
            ),
            awayTeam: const MatchTeam(
              id: '3f2b1c0e-0000-4000-8000-000000000002',
              name: 'Blue Foxes',
            ),
          ),
          league: const LeagueInfo(
            id: '3f2b1c0e-0000-4000-8000-0000000000aa',
            name: 'Summer Cup',
            seasonName: 'Season 2027',
            ownerId: 'owner',
            isPublic: true,
          ),
        );

        expect(
          matchQrPayloadV1(detail),
          '{"league_uuid":"3f2b1c0e-0000-4000-8000-0000000000aa",'
          '"match_uuid":"3f2b1c0e-0000-4000-8000-000000000003",'
          '"teams":{'
          '"home_team_id":"3f2b1c0e-0000-4000-8000-000000000001",'
          '"away_team_id":"3f2b1c0e-0000-4000-8000-000000000002"}}',
        );
      },
    );
  });

  group('matchQrPayloadV2 (S86)', () {
    const matchId = '3f2b1c0e-0000-4000-8000-000000000003';
    const token = 'abcDEF123_-xyzABC0987';

    test('is the referee URL with the token in the fragment and v=2', () {
      expect(
        matchQrPayloadV2('https://gamegrid.example', matchId, token),
        'https://gamegrid.example/referee/$matchId#t=$token&v=2',
      );
    });

    test('trailing slashes of the site URL are dropped', () {
      expect(
        matchQrPayloadV2('https://gamegrid.example///', matchId, token),
        'https://gamegrid.example/referee/$matchId#t=$token&v=2',
      );
    });

    test('a sub-path of the site is kept', () {
      expect(
        matchQrPayloadV2('https://example.com/gg/', matchId, token),
        'https://example.com/gg/referee/$matchId#t=$token&v=2',
      );
    });

    test(
      'rejects a token outside base64url, an empty token and a padded one',
      () {
        for (final bad in ['', 'abc=', 'a b', 'abc+/', 'abc/def', 'abc#x']) {
          expect(
            () => matchQrPayloadV2('https://gamegrid.example', matchId, bad),
            throwsArgumentError,
            reason: 'token "$bad"',
          );
        }
      },
    );

    test('the v1 payload never carries a token', () {
      final v1 = matchQrPayloadV1(_detail());
      expect(v1.contains('#t='), isFalse);
      expect(v1.contains('v=2'), isFalse);
    });
  });
}

MatchDetail _detail() => MatchDetail(
  match: Match(
    id: '3f2b1c0e-0000-4000-8000-000000000003',
    scheduledAt: DateTime.utc(2026, 12, 7, 10, 30),
    status: MatchStatus.scheduled,
    homeTeam: const MatchTeam(
      id: '3f2b1c0e-0000-4000-8000-000000000001',
      name: 'Red Hawks',
    ),
    awayTeam: const MatchTeam(
      id: '3f2b1c0e-0000-4000-8000-000000000002',
      name: 'Blue Foxes',
    ),
  ),
  league: const LeagueInfo(
    id: '3f2b1c0e-0000-4000-8000-0000000000aa',
    name: 'Summer Cup',
    seasonName: 'Season 2027',
    ownerId: 'owner',
    isPublic: true,
  ),
);
