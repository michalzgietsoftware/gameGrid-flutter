import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/match_qr_payload.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';

/// Checks the referee link against the shared vector file (S86 section "Tests to write"). The file is
/// read as text from the project root, so both repos can keep the same copy.
void main() {
  final vectors = jsonDecode(
    File('test/contract/referee_link_v2_vectors.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  group('referee link contract vectors', () {
    test('V1 payload matches the shared expected JSON', () {
      for (final raw in vectors['v1'] as List<dynamic>) {
        final v = raw as Map<String, dynamic>;
        final detail = MatchDetail(
          match: Match(
            id: v['matchId'] as String,
            scheduledAt: DateTime.utc(2026, 12, 7, 10, 30),
            status: MatchStatus.scheduled,
            homeTeam: MatchTeam(id: v['homeTeamId'] as String, name: 'Home'),
            awayTeam: MatchTeam(id: v['awayTeamId'] as String, name: 'Away'),
            statsStatus: MatchStatsStatus.none,
          ),
          league: LeagueInfo(
            id: v['leagueId'] as String,
            name: 'League',
            seasonName: '2027',
            ownerId: 'owner',
            isPublic: true,
          ),
        );
        expect(matchQrPayloadV1(detail), v['expected']);
        expect(matchQrPayloadV1(detail).contains('#t='), isFalse);
      }
    });

    test('V2 URL matches every shared vector', () {
      for (final raw in vectors['v2'] as List<dynamic>) {
        final v = raw as Map<String, dynamic>;
        expect(
          matchQrPayloadV2(
            v['siteUrl'] as String,
            v['matchId'] as String,
            v['token'] as String,
          ),
          v['expected'],
        );
      }
    });

    test('every invalid token is refused', () {
      for (final bad in vectors['invalidTokens'] as List<dynamic>) {
        expect(
          () =>
              matchQrPayloadV2('https://gamegrid.example', 'm1', bad as String),
          throwsArgumentError,
          reason: 'token "$bad"',
        );
      }
    });
  });
}
