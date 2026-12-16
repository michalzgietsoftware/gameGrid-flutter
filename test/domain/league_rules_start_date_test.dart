import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/domain/start_readiness.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_member.dart';

const _lifecycleOn = FeatureFlags.allOn();
const _lifecycleOff = FeatureFlags(
  registerAccount: true,
  deleteLeague: true,
  lifecycle: false,
  detailPages: true,
);

League _league({
  LeagueStatus status = LeagueStatus.planned,
  DateTime? archivedAt,
  DateTime? startDate,
}) => League(
  id: 'league-1',
  userId: 'user-1',
  name: 'Spring Cup',
  seasonName: '2027',
  status: status,
  startDate: startDate ?? DateTime.utc(2027, 4, 1, 18),
  archivedAt: archivedAt,
  isPublic: true,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
  version: 1,
);

void main() {
  group('canEditStartDate (S132)', () {
    test('PLANNED league with lifecycle on: editable', () {
      expect(LeagueRules(_lifecycleOn).canEditStartDate(_league()), isTrue);
    });

    test('STARTED and FINISHED leagues: not editable', () {
      final rules = LeagueRules(_lifecycleOn);
      expect(
        rules.canEditStartDate(_league(status: LeagueStatus.started)),
        isFalse,
      );
      expect(
        rules.canEditStartDate(_league(status: LeagueStatus.finished)),
        isFalse,
      );
    });

    test('archived league: not editable, whatever its status', () {
      final archived = _league(
        status: LeagueStatus.finished,
        archivedAt: DateTime.utc(2027, 5, 1),
      );
      expect(LeagueRules(_lifecycleOn).canEditStartDate(archived), isFalse);
    });

    test('lifecycle off: the state rule is off, as for teams', () {
      final rules = LeagueRules(_lifecycleOff);
      expect(
        rules.canEditStartDate(_league(status: LeagueStatus.started)),
        isTrue,
      );
    });

    test(
      'startDateBlocker names the state conflict only with lifecycle on',
      () {
        expect(
          LeagueRules(_lifecycleOn)
              .startDateBlocker(_league(status: LeagueStatus.started)),
          ConflictKind.leagueStateForbidsStartDateChange,
        );
        expect(
          LeagueRules(_lifecycleOff)
              .startDateBlocker(_league(status: LeagueStatus.started)),
          isNull,
        );
      },
    );
  });

  group('canEditStartDateAsRole (S132)', () {
    final rules = LeagueRules(_lifecycleOn);

    test('owner and admin may edit a PLANNED league', () {
      expect(rules.canEditStartDateAsRole(_league(), LeagueRole.owner), isTrue);
      expect(rules.canEditStartDateAsRole(_league(), LeagueRole.admin), isTrue);
    });

    test('a viewer and a non-member may not', () {
      expect(
        rules.canEditStartDateAsRole(_league(), LeagueRole.viewer),
        isFalse,
      );
      expect(rules.canEditStartDateAsRole(_league(), null), isFalse);
    });

    test('owner of a STARTED league may not (state rule applies)', () {
      expect(
        rules.canEditStartDateAsRole(
          _league(status: LeagueStatus.started),
          LeagueRole.owner,
        ),
        isFalse,
      );
    });
  });

  group('startReadiness (S132)', () {
    final now = DateTime(2027, 4, 1, 9);
    final rules = LeagueRules(_lifecycleOn);

    StartReadiness ready({
      required DateTime startDate,
      LeagueStatus status = LeagueStatus.planned,
      int teams = 4,
      bool schedule = true,
    }) => rules.startReadiness(
      _league(status: status, startDate: startDate),
      teamCount: teams,
      hasSchedule: schedule,
      now: now,
    );

    test('date reached, 4 teams and a schedule: not waiting', () {
      final r = ready(startDate: DateTime(2027, 4, 1, 18));
      expect(r.startDateReached, isTrue);
      expect(r.isWaiting, isFalse);
    });

    test('date reached with fewer than 4 teams: waiting', () {
      expect(
        ready(startDate: DateTime(2027, 3, 30, 18), teams: 3).isWaiting,
        isTrue,
      );
    });

    test('date reached with 4 teams and no schedule: waiting', () {
      expect(
        ready(startDate: DateTime(2027, 3, 30, 18), schedule: false).isWaiting,
        isTrue,
      );
    });

    test('date reached with no teams and no schedule: waiting', () {
      expect(
        ready(
          startDate: DateTime(2027, 3, 1, 18),
          teams: 0,
          schedule: false,
        ).isWaiting,
        isTrue,
      );
    });

    test('date in the future: not waiting, whatever is missing', () {
      final r = ready(
        startDate: DateTime(2027, 4, 2, 18),
        teams: 0,
        schedule: false,
      );
      expect(r.startDateReached, isFalse);
      expect(r.isWaiting, isFalse);
    });

    test('a start date on today counts as reached', () {
      expect(
        ready(
          startDate: DateTime(2027, 4, 1, 0, 30),
          teams: 0,
        ).startDateReached,
        isTrue,
      );
    });

    test('a STARTED league never waits', () {
      expect(
        ready(
          startDate: DateTime(2027, 3, 1, 18),
          status: LeagueStatus.started,
          teams: 0,
          schedule: false,
        ).isWaiting,
        isFalse,
      );
    });

    test('minTeams is the schedule minimum (4)', () {
      expect(LeagueRules.minTeams, 4);
      expect(
        const StartReadiness(
          planned: true,
          teamCount: 4,
          hasSchedule: true,
          startDateReached: true,
        ).minTeams,
        4,
      );
    });
  });
}
