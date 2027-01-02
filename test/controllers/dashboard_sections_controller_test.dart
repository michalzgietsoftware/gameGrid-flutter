import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/dashboard_sections_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/my_referee_assignment.dart';
import 'package:game_grid/models/staff_link.dart';
import 'package:game_grid/models/team_profile.dart';

import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_league_service.dart';
import '../fakes/fake_match_referee_service.dart';
import '../fakes/fake_team_profile_service.dart';
import '../fakes/fake_team_roster_service.dart';
import '../helpers/test_dependencies.dart';

TeamProfile _team(String id, {TeamManagerRole? role = TeamManagerRole.owner}) =>
    TeamProfile(id: id, name: 'Team $id', isPublic: false, myRole: role);

League _league(String id) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: id,
    userId: 'user-1',
    name: 'League $id',
    seasonName: 'Season 2027',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

MyRefereeAssignment _assignment(
  String id, {
  RefereeStatus status = RefereeStatus.pending,
}) => MyRefereeAssignment(
  matchId: id,
  leagueName: 'League',
  seasonName: 'Season 2027',
  homeTeamName: 'Home $id',
  awayTeamName: 'Away $id',
  scheduledAt: DateTime.utc(2027, 3, 1, 18),
  status: status,
);

StaffLink _link(String teamId) => StaffLink(
  personId: 'person-$teamId',
  teamProfileId: teamId,
  teamName: 'Team $teamId',
  linkedAt: DateTime.utc(2026, 1, 1),
  isActive: true,
);

class _Fakes {
  _Fakes({Set<AccountRole> roles = const {}})
    : roles = FakeAccountRoleService(roles: roles),
      teams = FakeTeamProfileService(),
      leagues = FakeLeagueService(),
      referees = FakeMatchRefereeService(),
      roster = FakeTeamRosterService();

  final FakeAccountRoleService roles;
  final FakeTeamProfileService teams;
  final FakeLeagueService leagues;
  final FakeMatchRefereeService referees;
  final FakeTeamRosterService roster;

  Future<DashboardSectionsController> build() async {
    final accountRoles = signedInAccountRoles(roles);
    await accountRoles.refresh();
    final controller = DashboardSectionsController(
      accountRoles,
      teams,
      leagues,
      referees,
      roster,
    );
    await controller.load();
    return controller;
  }
}

void main() {
  group('visibility', () {
    test('team owner without leagues sees only My teams', () async {
      final fakes = _Fakes(roles: {AccountRole.teamOwner});
      final c = await fakes.build();

      expect(c.visible, [DashboardSection.teams]);
      expect(c.noRoles, isFalse);
    });

    test(
      'a team manager without the role sees My teams with its teams',
      () async {
        final fakes = _Fakes()
          ..teams.teams.add(_team('t1', role: TeamManagerRole.manager));
        final c = await fakes.build();

        expect(c.visible, [DashboardSection.teams]);
        expect(c.teams.map((t) => t.id), ['t1']);
      },
    );

    test('a league admin without organizer sees My leagues', () async {
      final fakes = _Fakes()..leagues.leagues.add(_league('l1'));
      final c = await fakes.build();

      expect(c.visible, [DashboardSection.leagues]);
      expect(c.leagueCount, 1);
    });

    test('a referee sees My refereeing with the pending assignment', () async {
      final fakes = _Fakes(roles: {AccountRole.referee})
        ..referees.myRows = [_assignment('m1')];
      final c = await fakes.build();

      expect(c.visible, [DashboardSection.refereeing]);
      expect(c.assignmentsPreview.map((a) => a.matchId), ['m1']);
    });

    test(
      'a held referee role shows My refereeing even without assignments',
      () async {
        final fakes = _Fakes(roles: {AccountRole.referee});
        final c = await fakes.build();

        expect(c.visible, [DashboardSection.refereeing]);
        expect(c.assignmentsPreview, isEmpty);
        expect(c.noRoles, isFalse);
      },
    );

    test(
      'assignments without the referee role do not unlock My refereeing',
      () async {
        final fakes = _Fakes()..referees.myRows = [_assignment('m1')];
        final c = await fakes.build();

        expect(c.visible, isEmpty);
        expect(c.noRoles, isTrue);
      },
    );

    test(
      'statistics links without the statistician role do not unlock Statistics',
      () async {
        final fakes = _Fakes()..roster.staffLinks = [_link('t1')];
        final c = await fakes.build();

        expect(c.visible, isEmpty);
        expect(c.noRoles, isTrue);
      },
    );

    test(
      'a held statistician role shows Statistics even without teams',
      () async {
        final c = await _Fakes(roles: {AccountRole.statistician}).build();

        expect(c.visible, [DashboardSection.statistics]);
        expect(c.statisticsLinks, isEmpty);
      },
    );

    test('a statistician sees Statistics with the teams', () async {
      final fakes = _Fakes(roles: {AccountRole.statistician})
        ..roster.staffLinks = [_link('t1'), _link('t2')];
      final c = await fakes.build();

      expect(c.visible, [DashboardSection.statistics]);
      expect(c.statisticsLinks.map((l) => l.teamProfileId), ['t1', 't2']);
    });

    test('no role and no data: no sections and the no-roles state', () async {
      final c = await _Fakes().build();

      expect(c.visible, isEmpty);
      expect(c.noRoles, isTrue);
    });

    test(
      'sections keep the fixed order: teams, leagues, refereeing, statistics',
      () async {
        final fakes =
            _Fakes(
                roles: {
                  AccountRole.statistician,
                  AccountRole.referee,
                  AccountRole.organizer,
                  AccountRole.teamOwner,
                },
              )
              ..teams.teams.add(_team('t1'))
              ..leagues.leagues.add(_league('l1'))
              ..referees.myRows = [_assignment('m1')]
              ..roster.staffLinks = [_link('t1')];
        final c = await fakes.build();

        expect(c.visible, [
          DashboardSection.teams,
          DashboardSection.leagues,
          DashboardSection.refereeing,
          DashboardSection.statistics,
        ]);
        expect(c.noRoles, isFalse);
      },
    );

    test('noRoles is false until every section has answered', () {
      final c = DashboardSectionsController(
        signedInAccountRoles(FakeAccountRoleService()),
        FakeTeamProfileService(),
        FakeLeagueService(),
        FakeMatchRefereeService(),
        FakeTeamRosterService(),
      );
      expect(c.visible, isEmpty);
      expect(c.noRoles, isFalse);
    });
  });

  group('noRoles waits for every section', () {
    test(
      'noRoles stays false while some sections answered and others did not',
      () async {
        final c = DashboardSectionsController(
          signedInAccountRoles(FakeAccountRoleService()),
          FakeTeamProfileService(),
          FakeLeagueService(),
          FakeMatchRefereeService(),
          FakeTeamRosterService(),
        );
        await c.retry(DashboardSection.teams);
        await c.retry(DashboardSection.leagues);
        expect(c.visible, isEmpty);
        expect(c.noRoles, isFalse);

        await c.retry(DashboardSection.refereeing);
        expect(c.noRoles, isFalse);

        await c.retry(DashboardSection.statistics);
        expect(c.noRoles, isTrue);
      },
    );
  });

  group('one section failing', () {
    test(
      'its error is kept, the others load, the error stays visible',
      () async {
        final fakes =
            _Fakes(roles: {AccountRole.teamOwner, AccountRole.statistician})
              ..teams.myTeamsError = const Network()
              ..roster.staffLinks = [_link('t1')];
        final c = await fakes.build();

        expect(c.stateOf(DashboardSection.teams), ViewState.error);
        expect(c.errorOf(DashboardSection.teams), isA<Network>());
        expect(c.stateOf(DashboardSection.statistics), ViewState.ready);
        expect(c.errorOf(DashboardSection.statistics), isNull);
        expect(c.visible, [
          DashboardSection.teams,
          DashboardSection.statistics,
        ]);
      },
    );

    test('retry reads the section again and clears its error', () async {
      final fakes = _Fakes(roles: {AccountRole.teamOwner})
        ..teams.myTeamsError = const Network();
      final c = await fakes.build();

      fakes.teams
        ..myTeamsError = null
        ..teams.add(_team('t1'));
      await c.retry(DashboardSection.teams);

      expect(c.stateOf(DashboardSection.teams), ViewState.ready);
      expect(c.errorOf(DashboardSection.teams), isNull);
      expect(c.teams.map((t) => t.id), ['t1']);
    });

    test('a failed refresh keeps the data of the section', () async {
      final fakes = _Fakes(roles: {AccountRole.teamOwner})
        ..teams.teams.add(_team('t1'));
      final c = await fakes.build();

      fakes.teams.myTeamsError = const Network();
      await c.refresh();

      expect(c.errorOf(DashboardSection.teams), isA<Network>());
      expect(c.teams.map((t) => t.id), ['t1']);
    });
  });

  group('previews', () {
    test('teams: at most six in the summary', () async {
      final fakes = _Fakes(roles: {AccountRole.teamOwner});
      for (var i = 0; i < 8; i++) {
        fakes.teams.teams.add(_team('t$i'));
      }
      final c = await fakes.build();

      expect(c.teamsPreview, hasLength(6));
    });

    test('assignments: pending first, then confirmed, at most five', () async {
      final fakes = _Fakes(roles: {AccountRole.referee})
        ..referees.myRows = [
          _assignment('c1', status: RefereeStatus.confirmed),
          _assignment('p1'),
          _assignment('c2', status: RefereeStatus.confirmed),
          _assignment('p2'),
          _assignment('c3', status: RefereeStatus.confirmed),
          _assignment('c4', status: RefereeStatus.confirmed),
        ];
      final c = await fakes.build();

      expect(c.assignmentsPreview.map((a) => a.matchId), [
        'p1',
        'p2',
        'c1',
        'c2',
        'c3',
      ]);
    });
  });

  group('respond', () {
    test('accepting keeps the assignment as confirmed', () async {
      final fakes = _Fakes(roles: {AccountRole.referee})
        ..referees.myRows = [_assignment('m1')];
      final c = await fakes.build();

      final result = await c.respond('m1', accept: true);

      expect(result, isA<Ok<void>>());
      expect(c.assignmentsPreview.single.status, RefereeStatus.confirmed);
      expect(c.isBusy('m1'), isFalse);
    });

    test(
      'declining the last assignment keeps My refereeing (the role is held)',
      () async {
        final fakes = _Fakes(roles: {AccountRole.referee})
          ..referees.myRows = [_assignment('m1')];
        final c = await fakes.build();

        await c.respond('m1', accept: false);

        expect(c.assignmentsPreview, isEmpty);
        expect(c.visible, [DashboardSection.refereeing]);
        expect(c.noRoles, isFalse);
      },
    );

    test(
      'a failed answer returns its error and keeps the row pending',
      () async {
        final fakes = _Fakes(roles: {AccountRole.referee})
          ..referees.myRows = [_assignment('m1')]
          ..referees.respondError = const Network();
        final c = await fakes.build();

        final result = await c.respond('m1', accept: true);

        expect(result, isA<Err<void>>());
        expect(c.assignmentsPreview.single.status, RefereeStatus.pending);
      },
    );
  });
}
