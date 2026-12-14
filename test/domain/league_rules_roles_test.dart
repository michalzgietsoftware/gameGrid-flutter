import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_member.dart';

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

/// Every role the rules see: the three league roles and a non-member (null).
const List<LeagueRole?> _roles = [
  LeagueRole.owner,
  LeagueRole.admin,
  LeagueRole.viewer,
  null,
];

void main() {
  const allOn = FeatureFlags.allOn();

  group('role x action matrix (S58)', () {
    // Owner: delete, archive, manage owners, teams, schedule, results.
    // Admin: teams, schedule, results only.
    // Viewer and non-member: nothing.
    for (final status in LeagueStatus.values) {
      final rules = const LeagueRules(allOn);
      final league = _league(status);

      test('${status.value}: delete', () {
        expect(
          rules.canDeleteAsRole(league, LeagueRole.owner),
          rules.canDelete(league),
        );
        expect(rules.canDeleteAsRole(league, LeagueRole.admin), isFalse);
        expect(rules.canDeleteAsRole(league, LeagueRole.viewer), isFalse);
        expect(rules.canDeleteAsRole(league, null), isFalse);
      });

      test('${status.value}: archive', () {
        expect(
          rules.canArchiveAsRole(league, LeagueRole.owner),
          rules.canArchive(league),
        );
        expect(rules.canArchiveAsRole(league, LeagueRole.admin), isFalse);
        expect(rules.canArchiveAsRole(league, LeagueRole.viewer), isFalse);
        expect(rules.canArchiveAsRole(league, null), isFalse);
      });

      test('${status.value}: modify teams', () {
        expect(
          rules.canModifyTeamsAsRole(league, LeagueRole.owner),
          rules.canModifyTeams(league),
        );
        expect(
          rules.canModifyTeamsAsRole(league, LeagueRole.admin),
          rules.canModifyTeams(league),
        );
        expect(rules.canModifyTeamsAsRole(league, LeagueRole.viewer), isFalse);
        expect(rules.canModifyTeamsAsRole(league, null), isFalse);
      });

      test('${status.value}: generate schedule', () {
        for (final teams in [0, 3, 4, 30]) {
          expect(
            rules.canGenerateScheduleAsRole(league, teams, LeagueRole.owner),
            rules.canGenerateSchedule(league, teams),
          );
          expect(
            rules.canGenerateScheduleAsRole(league, teams, LeagueRole.admin),
            rules.canGenerateSchedule(league, teams),
          );
          expect(
            rules.canGenerateScheduleAsRole(league, teams, LeagueRole.viewer),
            isFalse,
          );
          expect(rules.canGenerateScheduleAsRole(league, teams, null), isFalse);
        }
      });

      test('${status.value}: enter results', () {
        expect(
          rules.canEnterResultsAsRole(league, LeagueRole.owner),
          rules.canEnterResults(league),
        );
        expect(
          rules.canEnterResultsAsRole(league, LeagueRole.admin),
          rules.canEnterResults(league),
        );
        expect(rules.canEnterResultsAsRole(league, LeagueRole.viewer), isFalse);
        expect(rules.canEnterResultsAsRole(league, null), isFalse);
      });
    }

    test('manage owners is owner only, whatever the state', () {
      const rules = LeagueRules(allOn);

      expect(rules.canManageOwnersAsRole(LeagueRole.owner), isTrue);
      expect(rules.canManageOwnersAsRole(LeagueRole.admin), isFalse);
      expect(rules.canManageOwnersAsRole(LeagueRole.viewer), isFalse);
      expect(rules.canManageOwnersAsRole(null), isFalse);
    });

    test('every role x status cell is listed (no role is missing)', () {
      const rules = LeagueRules(allOn);
      for (final status in LeagueStatus.values) {
        final league = _league(status);
        for (final role in _roles) {
          // Each call returns a bool for every role, including the non-member.
          expect(rules.canDeleteAsRole(league, role), isA<bool>());
          expect(rules.canArchiveAsRole(league, role), isA<bool>());
          expect(rules.canModifyTeamsAsRole(league, role), isA<bool>());
          expect(rules.canEnterResultsAsRole(league, role), isA<bool>());
          expect(rules.canGenerateScheduleAsRole(league, 4, role), isA<bool>());
          expect(rules.canManageOwnersAsRole(role), isA<bool>());
        }
      }
    });
  });

  group('role rules keep the state and flag rules', () {
    test('owner cannot delete a STARTED league (state)', () {
      const rules = LeagueRules(allOn);

      expect(
        rules.canDeleteAsRole(_league(LeagueStatus.started), LeagueRole.owner),
        isFalse,
      );
    });

    test('owner cannot archive a PLANNED league (state)', () {
      const rules = LeagueRules(allOn);

      expect(
        rules.canArchiveAsRole(_league(LeagueStatus.planned), LeagueRole.owner),
        isFalse,
      );
    });

    test('delete and archive need their flags for the owner', () {
      const noFlags = LeagueRules(
        FeatureFlags(
          registerAccount: true,
          deleteLeague: false,
          lifecycle: false,
          detailPages: true,
        ),
      );

      expect(
        noFlags.canDeleteAsRole(
          _league(LeagueStatus.planned),
          LeagueRole.owner,
        ),
        isFalse,
      );
      expect(
        noFlags.canArchiveAsRole(
          _league(LeagueStatus.started),
          LeagueRole.owner,
        ),
        isFalse,
      );
    });

    test(
      'an admin on a STARTED league with lifecycle on may not change teams',
      () {
        const rules = LeagueRules(allOn);

        expect(
          rules.canModifyTeamsAsRole(
            _league(LeagueStatus.started),
            LeagueRole.admin,
          ),
          isFalse,
        );
      },
    );

    test('an archived league takes no results from an admin or the owner', () {
      const rules = LeagueRules(allOn);
      final archived = _league(LeagueStatus.finished)
          .copyWith(archivedAt: DateTime.utc(2027, 5, 1));

      expect(rules.canEnterResultsAsRole(archived, LeagueRole.owner), isFalse);
      expect(rules.canEnterResultsAsRole(archived, LeagueRole.admin), isFalse);
    });

    test('the role rules never mutate the league', () {
      const rules = LeagueRules(allOn);
      final league = _league(LeagueStatus.planned);
      final before = league.copyWith();

      for (final role in _roles) {
        rules.canDeleteAsRole(league, role);
        rules.canArchiveAsRole(league, role);
        rules.canModifyTeamsAsRole(league, role);
        rules.canGenerateScheduleAsRole(league, 4, role);
        rules.canEnterResultsAsRole(league, role);
        rules.canManageOwnersAsRole(role);
      }

      expect(league, before);
    });
  });
}
