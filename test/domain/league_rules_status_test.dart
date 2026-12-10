import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/models/league.dart';

League _league(LeagueStatus status) => League(
  id: 'league-1',
  userId: 'user-1',
  name: 'Spring Cup',
  seasonName: '2027',
  status: status,
  startDate: DateTime.utc(2027, 4, 1),
  isPublic: true,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
  version: 1,
);

/// The status overloads (S23, list rows carry only the status) must agree with the League methods
/// for every status and flag combination.
void main() {
  for (final status in LeagueStatus.values) {
    for (final lifecycle in [true, false]) {
      for (final deleteLeague in [true, false]) {
        test('status ${status.value}, lifecycle $lifecycle, deleteLeague '
            '$deleteLeague: overloads match the League methods', () {
          final rules = LeagueRules(
            FeatureFlags(
              registerAccount: true,
              deleteLeague: deleteLeague,
              lifecycle: lifecycle,
              detailPages: true,
            ),
          );
          final league = _league(status);

          expect(rules.canDeleteStatus(status), rules.canDelete(league));
          expect(rules.canArchiveStatus(status), rules.canArchive(league));
          expect(
            rules.deleteBlockerForStatus(status),
            rules.deleteBlocker(league),
          );
          expect(
            rules.archiveBlockerForStatus(status),
            rules.archiveBlocker(league),
          );
        });
      }
    }
  }

  test(
    'status overloads: delete only while PLANNED, archive only when not',
    () {
      const rules = LeagueRules(FeatureFlags.allOn());

      expect(rules.deleteBlockerForStatus(LeagueStatus.planned), isNull);
      expect(
        rules.deleteBlockerForStatus(LeagueStatus.started),
        ConflictKind.leagueStateForbidsDelete,
      );
      expect(
        rules.deleteBlockerForStatus(LeagueStatus.finished),
        ConflictKind.leagueStateForbidsDelete,
      );
      expect(
        rules.archiveBlockerForStatus(LeagueStatus.planned),
        ConflictKind.leagueStateForbidsArchive,
      );
      expect(rules.archiveBlockerForStatus(LeagueStatus.started), isNull);
      expect(rules.archiveBlockerForStatus(LeagueStatus.finished), isNull);
    },
  );
}
