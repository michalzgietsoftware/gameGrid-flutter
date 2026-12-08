import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/match_qr_payload.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';

void main() {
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
        matchQrPayload(detail),
        '{"league_uuid":"3f2b1c0e-0000-4000-8000-0000000000aa",'
        '"match_uuid":"3f2b1c0e-0000-4000-8000-000000000003",'
        '"teams":{'
        '"home_team_id":"3f2b1c0e-0000-4000-8000-000000000001",'
        '"away_team_id":"3f2b1c0e-0000-4000-8000-000000000002"}}',
      );
    },
  );
}
