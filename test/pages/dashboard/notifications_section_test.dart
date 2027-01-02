import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/request_card.dart';
import 'package:game_grid/controllers/notifications_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/my_referee_assignment.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/models/team_profile.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/pages/dashboard/notifications_section.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_invitation_accept_service.dart';
import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_match_referee_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_team_link_service.dart';
import '../../fakes/fake_team_profile_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();

TeamLinkRequest _request(String id, {DateTime? createdAt, bool? public}) =>
    TeamLinkRequest(
      id: id,
      teamId: 'team-$id',
      teamProfileId: 'p1',
      status: TeamLinkStatus.pending,
      createdAt: createdAt ?? DateTime.utc(2027, 1, 10),
      profileName: 'Blue Foxes',
      leagueName: 'Summer Cup',
      season: '2027',
      leagueIsPublic: public,
    );

MyRefereeAssignment _assignment(String matchId) => MyRefereeAssignment(
  matchId: matchId,
  leagueName: 'Winter Cup',
  seasonName: 'Season 2027',
  homeTeamName: 'Home',
  awayTeamName: 'Away',
  scheduledAt: DateTime.utc(2027, 3, 1, 18),
  status: RefereeStatus.pending,
);

/// The section alone (a list, no page) with fake services. [answered] collects the answered items.
class _Section {
  _Section({
    List<TeamLinkRequest> requests = const [],
    List<MyRefereeAssignment> assignments = const [],
  }) : links = FakeTeamLinkService(requests: [...requests]),
       referees = FakeMatchRefereeService()..myRows = [...assignments];

  final FakeTeamLinkService links;
  final FakeMatchRefereeService referees;
  final List<PendingItem> answered = [];

  Future<NotificationsController> pump(WidgetTester tester) async {
    final accountRoles = signedInAccountRoles(
      FakeAccountRoleService(roles: const {AccountRole.referee}),
    );
    await accountRoles.refresh();
    final c = NotificationsController(
      links,
      referees,
      accountRoles,
      FakeInvitationAcceptService(),
    );
    await c.load();
    await pumpApp(
      tester,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListenableBuilder(
              listenable: c,
              builder: (context, _) => c.showSection
                  ? NotificationsSection(
                      controller: c,
                      onAnswered: (item, {required accept}) =>
                          answered.add(item),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
      deps: testAppDependencies(),
    );
    await tester.pumpAndSettle();
    return c;
  }
}

Future<void> _pumpDashboard(
  WidgetTester tester, {
  required FakeTeamLinkService links,
  required FakeMatchRefereeService referees,
  required FakeTeamProfileService teams,
  Set<AccountRole> roles = const {AccountRole.teamOwner},
}) async {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.9.1', envName: 'local'),
    leagues: FakeLeagueService(),
    teamProfiles: teams,
    teamRoster: FakeTeamRosterService(),
    teamLinks: links,
    matchReferees: referees,
    accountRoles: FakeAccountRoleService(roles: roles),
  );
  await pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.dashboard,
    routes: [
      GoRoute(
        path: Routes.dashboard,
        builder: (context, state) => const DashboardPage(),
      ),
      GoRoute(
        path: Routes.myTeams,
        builder: (context, state) => const Scaffold(body: Text('my teams')),
      ),
    ],
  );
  await tester.pumpAndSettle();
}

Finder _dialogAccept() => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.text(_en.linkRequestAccept),
);

void main() {
  setUpAll(loadBundledRoboto);

  group('section', () {
    testWidgets('a league request and a referee assignment, newest first', (
      tester,
    ) async {
      await _Section(
        // The request is newer than the match time, which stands in for the assignment's time.
        requests: [_request('r1', createdAt: DateTime.utc(2027, 3, 5))],
        assignments: [_assignment('m1')],
      ).pump(tester);

      expect(find.text(_en.dashboardSectionNotifications), findsOneWidget);
      expect(
        find.text(_en.linkRequestText('Summer Cup', '2027', 'Blue Foxes')),
        findsOneWidget,
      );
      expect(find.textContaining('Winter Cup'), findsOneWidget);
      final link = tester.getTopLeft(
        find.text(_en.linkRequestText('Summer Cup', '2027', 'Blue Foxes')),
      );
      final referee = tester.getTopLeft(find.textContaining('Winter Cup'));
      expect(link.dy, lessThan(referee.dy));
    });

    testWidgets(
      'accept asks first; the public-league note shows for a public league',
      (tester) async {
        final section = _Section(requests: [_request('r1', public: true)]);
        await section.pump(tester);

        await tester.tap(find.text(_en.linkRequestAccept));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text(_en.linkRequestAcceptNote), findsOneWidget);

        await tester.tap(_dialogAccept());
        await tester.pumpAndSettle();

        expect(section.links.recorder.calls.last.args, ['r1', true]);
        expect(find.text(_en.linkRequestAccepted), findsOneWidget);
        expect(section.answered.single, isA<TeamLinkItem>());
      },
    );

    testWidgets('cancelling the accept dialog answers nothing', (tester) async {
      final section = _Section(requests: [_request('r1')]);
      await section.pump(tester);

      await tester.tap(find.text(_en.linkRequestAccept));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_en.commonCancel));
      await tester.pumpAndSettle();

      expect(section.links.recorder.countOf('respond'), 0);
      expect(find.text(_en.linkRequestAccept), findsOneWidget);
    });

    testWidgets('decline acts at once and the item leaves the section', (
      tester,
    ) async {
      final section = _Section(requests: [_request('r1')]);
      await section.pump(tester);

      await tester.tap(find.text(_en.linkRequestDecline));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(section.links.recorder.calls.last.args, ['r1', false]);
      expect(find.text(_en.dashboardSectionNotifications), findsNothing);
      expect(find.text(_en.linkRequestDeclined), findsOneWidget);
    });

    testWidgets(
      'confirm a referee assignment: the item leaves and no snackbar',
      (tester) async {
        final section = _Section(assignments: [_assignment('m1')]);
        await section.pump(tester);

        await tester.tap(find.text(_en.myRefereeingConfirm));
        await tester.pumpAndSettle();

        expect(section.referees.recorder.calls.last.args, ['m1', true]);
        expect(section.answered.single, isA<RefereeAssignmentItem>());
        expect(find.byType(SnackBar), findsNothing);
        expect(find.text(_en.dashboardSectionNotifications), findsNothing);
      },
    );

    testWidgets('a refused answer shows the message and keeps the item', (
      tester,
    ) async {
      final section = _Section(requests: [_request('r1')])
        ..links.respondError = const Forbidden();
      await section.pump(tester);

      await tester.tap(find.text(_en.linkRequestDecline));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(section.answered, isEmpty);
      expect(find.text(_en.linkRequestDecline), findsOneWidget);
    });

    testWidgets('retry keeps the section and its Retry while the read runs', (
      tester,
    ) async {
      final gate = Completer<void>();
      final links = _GatedLinks(gate)
        ..requests.add(_request('r1'))
        ..incomingError = const Network();
      final accountRoles = signedInAccountRoles(FakeAccountRoleService());
      await accountRoles.refresh();
      final c = NotificationsController(
        links,
        FakeMatchRefereeService(),
        accountRoles,
        FakeInvitationAcceptService(),
      );
      await c.load();
      await pumpApp(
        tester,
        Scaffold(
          body: ListView(
            children: [
              ListenableBuilder(
                listenable: c,
                builder: (context, _) => c.showSection
                    ? NotificationsSection(
                        controller: c,
                        onAnswered: (_, {required accept}) {},
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        deps: testAppDependencies(),
      );
      await tester.pumpAndSettle();
      expect(find.text(_en.commonRetry), findsOneWidget);

      links.incomingError = null;
      links.holding = true;
      await tester.tap(find.text(_en.commonRetry));
      await tester.pump();

      expect(find.text(_en.dashboardSectionNotifications), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text(_en.linkRequestAccept), findsOneWidget);
    });

    testWidgets('a double tap on Accept opens one dialog and answers once', (
      tester,
    ) async {
      final section = _Section(requests: [_request('r1', public: false)]);
      await section.pump(tester);

      await tester.tap(find.text(_en.linkRequestAccept));
      await tester.tap(find.text(_en.linkRequestAccept), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(_dialogAccept());
      await tester.pumpAndSettle();

      expect(section.links.recorder.countOf('respond'), 1);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text(_en.linkRequestAccepted), findsOneWidget);
    });

    testWidgets(
      'one failing source shows the items of the others with the error and Retry',
      (tester) async {
        final section = _Section(
          requests: [_request('r1')],
          assignments: [_assignment('m1')],
        )..referees.myAssignmentsError = const Network();
        await section.pump(tester);

        expect(find.byType(RequestCard), findsOneWidget);
        expect(find.text(_en.linkRequestAccept), findsOneWidget);
        expect(find.text(_en.commonRetry), findsOneWidget);

        section.referees.myAssignmentsError = null;
        await tester.tap(find.text(_en.commonRetry));
        await tester.pumpAndSettle();

        expect(find.byType(RequestCard), findsNWidgets(2));
        expect(find.text(_en.commonRetry), findsNothing);
      },
    );

    testWidgets('a failed read shows the error with Retry inside the section', (
      tester,
    ) async {
      final section = _Section(requests: [_request('r1')])
        ..links.incomingError = const Network();
      await section.pump(tester);

      expect(find.text(_en.dashboardSectionNotifications), findsOneWidget);
      expect(find.text(_en.commonRetry), findsOneWidget);
      expect(find.text(_en.linkRequestAccept), findsNothing);

      section.links.incomingError = null;
      await tester.tap(find.text(_en.commonRetry));
      await tester.pumpAndSettle();

      expect(find.text(_en.linkRequestAccept), findsOneWidget);
    });
  });

  group('dashboard', () {
    testWidgets('the section is first, above My teams', (tester) async {
      await _pumpDashboard(
        tester,
        links: FakeTeamLinkService(requests: [_request('r1')]),
        referees: FakeMatchRefereeService(),
        teams: FakeTeamProfileService(
          teams: [
            TeamProfile(
              id: 't1',
              name: 'Blue Foxes',
              isPublic: false,
              myRole: TeamManagerRole.owner,
            ),
          ],
        ),
      );

      final notifications = tester.getTopLeft(
        find.text(_en.dashboardSectionNotifications),
      );
      final teams = tester.getTopLeft(find.text(_en.dashboardSectionTeams));
      expect(notifications.dy, lessThan(teams.dy));
    });

    testWidgets('nothing pending: the section is not shown', (tester) async {
      await _pumpDashboard(
        tester,
        links: FakeTeamLinkService(),
        referees: FakeMatchRefereeService(),
        teams: FakeTeamProfileService(),
      );

      expect(find.text(_en.dashboardSectionNotifications), findsNothing);
    });

    for (final width in [1200.0, 360.0]) {
      testWidgets(
        'the request card is as wide as the team card at ${width.toInt()} dp',
        (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await _pumpDashboard(
            tester,
            links: FakeTeamLinkService(requests: [_request('r1')]),
            referees: FakeMatchRefereeService(),
            teams: FakeTeamProfileService(
              teams: [
                TeamProfile(
                  id: 't1',
                  name: 'Blue Foxes',
                  isPublic: false,
                  myRole: TeamManagerRole.owner,
                ),
              ],
            ),
          );

          final request = tester.getSize(find.byType(RequestCard));
          final team = tester.getSize(
            find.ancestor(
              of: find.text('Blue Foxes'),
              matching: find.byType(ListTile),
            ),
          );
          expect(request.width, team.width);
        },
      );
    }

    testWidgets(
      'accepting on the dashboard removes the item and refreshes My teams',
      (tester) async {
        final links = FakeTeamLinkService(
          requests: [_request('r1', public: false)],
        );
        final teams = FakeTeamProfileService();
        await _pumpDashboard(
          tester,
          links: links,
          referees: FakeMatchRefereeService(),
          teams: teams,
        );
        final before = teams.recorder.countOf('myTeams');

        await tester.tap(find.text(_en.linkRequestAccept));
        await tester.pumpAndSettle();
        await tester.tap(_dialogAccept());
        await tester.pumpAndSettle();

        expect(links.recorder.calls.last.args, ['r1', true]);
        expect(find.text(_en.dashboardSectionNotifications), findsNothing);
        expect(teams.recorder.countOf('myTeams'), greaterThan(before));
      },
    );
  });
}

/// Holds the league read until [gate] completes, so a retry can be seen while it runs.
class _GatedLinks extends FakeTeamLinkService {
  _GatedLinks(this.gate);

  final Completer<void> gate;

  /// Only the reads started while this is true wait for [gate].
  bool holding = false;

  @override
  Future<Result<List<TeamLinkRequest>>> incomingRequests() async {
    if (holding) await gate.future;
    return super.incomingRequests();
  }
}
