import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/match_display_status.dart';
import 'package:game_grid/models/match.dart';

Match _match({
  MatchStatus status = MatchStatus.scheduled,
  DateTime? startedAt,
}) => Match(
  id: 'm1',
  scheduledAt: DateTime.utc(2026, 12, 7, 10, 30),
  status: status,
  homeTeam: const MatchTeam(id: 't1', name: 'Red Hawks'),
  awayTeam: const MatchTeam(id: 't2', name: 'Blue Foxes'),
  startedAt: startedAt,
);

void main() {
  group('matchDisplayStatus (S86)', () {
    test('SCHEDULED without a start is scheduled', () {
      expect(matchDisplayStatus(_match()), MatchDisplayStatus.scheduled);
    });

    test('SCHEDULED with a start is live', () {
      expect(
        matchDisplayStatus(_match(startedAt: DateTime.utc(2026, 12, 7, 10))),
        MatchDisplayStatus.live,
      );
    });

    test('FINISHED is finished, also when it kept its start', () {
      expect(
        matchDisplayStatus(_match(status: MatchStatus.finished)),
        MatchDisplayStatus.finished,
      );
      expect(
        matchDisplayStatus(
          _match(
            status: MatchStatus.finished,
            startedAt: DateTime.utc(2026, 12, 7, 10),
          ),
        ),
        MatchDisplayStatus.finished,
      );
    });
  });
}
