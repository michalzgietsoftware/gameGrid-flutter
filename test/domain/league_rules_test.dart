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

FeatureFlags _flags({required bool lifecycle, required bool deleteLeague}) =>
    FeatureFlags(
      registerAccount: true,
      deleteLeague: deleteLeague,
      lifecycle: lifecycle,
      detailPages: true,
    );

void main() {
  for (final status in LeagueStatus.values) {
    for (final lifecycle in [true, false]) {
      for (final deleteLeague in [true, false]) {
        group('status ${status.value}, lifecycle ${lifecycle ? 'on' : 'off'}, '
            'deleteLeague ${deleteLeague ? 'on' : 'off'}', () {
          final league = _league(status);
          final rules = LeagueRules(
            _flags(lifecycle: lifecycle, deleteLeague: deleteLeague),
          );
          final isPlanned = status == LeagueStatus.planned;

          test('canModifyTeams', () {
            expect(rules.canModifyTeams(league), !lifecycle || isPlanned);
          });

          test('canGenerateSchedule follows canModifyTeams and the count', () {
            final modifiable = !lifecycle || isPlanned;
            expect(rules.canGenerateSchedule(league, 3), false);
            expect(rules.canGenerateSchedule(league, 4), modifiable);
            expect(rules.canGenerateSchedule(league, 30), modifiable);
          });

          test('canDelete needs PLANNED and the deleteLeague flag', () {
            expect(rules.canDelete(league), isPlanned && deleteLeague);
          });

          test(
            'canArchive needs STARTED or FINISHED and the lifecycle flag',
            () {
              expect(rules.canArchive(league), !isPlanned && lifecycle);
            },
          );

          test('deleteBlocker is a state conflict only, never a flag', () {
            expect(
              rules.deleteBlocker(league),
              isPlanned ? null : ConflictKind.leagueStateForbidsDelete,
            );
          });

          test('archiveBlocker is a state conflict only, never a flag', () {
            expect(
              rules.archiveBlocker(league),
              isPlanned ? ConflictKind.leagueStateForbidsArchive : null,
            );
          });

          test('teamChangeBlocker applies only with lifecycle on', () {
            expect(
              rules.teamChangeBlocker(league),
              !lifecycle || isPlanned
                  ? null
                  : ConflictKind.leagueStateForbidsTeamChange,
            );
          });

          test('blockers agree with the can* methods', () {
            expect(
              rules.canDelete(league),
              deleteLeague && rules.deleteBlocker(league) == null,
            );
            expect(
              rules.canArchive(league),
              lifecycle && rules.archiveBlocker(league) == null,
            );
            expect(
              rules.canModifyTeams(league),
              rules.teamChangeBlocker(league) == null,
            );
          });

          test('rules never mutate the league', () {
            final before = _league(status);
            rules
              ..canModifyTeams(league)
              ..canGenerateSchedule(league, 4)
              ..canDelete(league)
              ..canArchive(league)
              ..deleteBlocker(league)
              ..archiveBlocker(league)
              ..teamChangeBlocker(league);
            expect(league, before);
          });
        });
      }
    }
  }

  group('canEnterResults (S36)', () {
    for (final status in LeagueStatus.values) {
      test('$status: allowed unless archived', () {
        final rules = LeagueRules(_flags(lifecycle: true, deleteLeague: true));
        final league = _league(status);
        expect(rules.canEnterResults(league), isTrue);
        expect(
          rules.canEnterResults(
            league.copyWith(archivedAt: DateTime.utc(2027, 1, 1)),
          ),
          isFalse,
        );
      });
    }
  });
}
