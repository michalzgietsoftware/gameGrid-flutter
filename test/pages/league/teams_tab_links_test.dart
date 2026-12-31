import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_controller.dart';
import 'package:game_grid/controllers/teams_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/pages/league/team_link_actions.dart';
import 'package:game_grid/pages/league/teams_tab.dart';

import '../../fakes/fake_schedule_service.dart';
import '../../fakes/fake_team_link_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';
import '../../helpers/team_menu.dart';

/// Lions is linked to a team profile; Tigers has a request waiting for its manager (S98).
FakeTeamService _teamService() => FakeTeamService(
  teams: [
    Team(id: 't1', leagueId: 'l1', name: 'Lions', teamProfileId: 'p1'),
    Team(id: 't2', leagueId: 'l1', name: 'Tigers'),
  ],
);

FakeTeamLinkService _linkService() => FakeTeamLinkService(
  requests: [
    const TeamLinkRequest(
      id: 'r1',
      teamId: 't2',
      teamProfileId: 'p2',
      status: TeamLinkStatus.pending,
    ),
  ],
);

League _league() {
  final created = DateTime.utc(2026, 1, 1, 12);
  return League(
    id: 'l1',
    userId: 'user-1',
    name: 'Summer Cup',
    seasonName: 'Season 2027',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2027, 3, 1, 12),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

/// The Teams tab wired as the league page wires it: revoke and unlink through the link actions.
class _Host extends StatelessWidget {
  const _Host({required this.controller, required this.canManage});

  final TeamsController controller;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: TeamsTab(
        controller: controller,
        league: _league(),
        rules: LeagueRules(const FeatureFlags.allOn()),
        schedule: ScheduleController(FakeScheduleService()),
        onAdd: () {},
        onEdit: (_) {},
        onDelete: (_) {},
        onScheduleCreated: () {},
        canManageLink: canManage,
        onRevoke: (team) =>
            revokeTeamLink(context, teams: controller, team: team),
        onUnlink: (team) =>
            showUnlinkTeamDialog(context, teams: controller, team: team),
        onRenew: (team) =>
            renewTeamInvitation(context, teams: controller, team: team),
      ),
    );
  }
}

Future<TeamsController> _pump(
  WidgetTester tester, {
  required FakeTeamService teams,
  required FakeTeamLinkService links,
  bool canManage = true,
}) async {
  tester.view.physicalSize = const Size(800, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final controller = TeamsController(teams, 'l1', links: links);
  await controller.load();
  addTearDown(controller.dispose);
  await pumpApp(
    tester,
    _Host(controller: controller, canManage: canManage),
    deps: testAppDependencies(),
  );
  await tester.pumpAndSettle();
  return controller;
}

/// The arguments of the first call to [method] (the list refresh after it makes other calls).
List<Object?> _argsOf(FakeTeamLinkService links, String method) =>
    links.recorder.calls.firstWhere((c) => c.method == method).args;

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('badges: linked team and pending request', (tester) async {
    await _pump(tester, teams: _teamService(), links: _linkService());

    expect(find.text('Linked team'), findsOneWidget);
    expect(find.text('Waiting for the team manager'), findsOneWidget);
  });

  testWidgets('a viewer sees the badges and no link actions', (tester) async {
    await _pump(
      tester,
      teams: _teamService(),
      links: _linkService(),
      canManage: false,
    );

    await openTeamMenu(tester, index: 1);
    expect(find.text('Cancel request'), findsNothing);
    expect(find.text('Unlink team'), findsNothing);
  });

  testWidgets('owner cancels a pending request: call, refresh, snackbar', (
    tester,
  ) async {
    final links = _linkService();
    final teams = _teamService();
    await _pump(tester, teams: teams, links: links);

    await tapTeamAction(tester, 'Cancel request', index: 1);

    expect(links.recorder.countOf('revoke'), 1);
    expect(_argsOf(links, 'revoke'), ['r1']);
    expect(find.text('Request cancelled.'), findsOneWidget);
    // The fake keeps its request list, so the refresh still returns it: only the call is checked.
  });

  testWidgets('a refused cancel shows the error snackbar', (tester) async {
    final links = _linkService()
      ..revokeError = const Conflict(ConflictKind.linkRequestNotPending);
    await _pump(tester, teams: _teamService(), links: links);

    await tapTeamAction(tester, 'Cancel request', index: 1);

    expect(
      find.text('This link request has already been answered.'),
      findsOneWidget,
    );
    expect(find.text('Request cancelled.'), findsNothing);
  });

  testWidgets('owner unlinks after a confirm: call and snackbar', (
    tester,
  ) async {
    final links = _linkService();
    await _pump(tester, teams: _teamService(), links: links);

    await tapTeamAction(tester, 'Unlink team');
    // The confirm dialog repeats the label on its button.
    await tester.tap(find.widgetWithText(FilledButton, 'Unlink team'));
    await tester.pumpAndSettle();

    expect(links.recorder.countOf('unlink'), 1);
    expect(_argsOf(links, 'unlink'), ['t1']);
    expect(find.text('Team unlinked.'), findsOneWidget);
  });

  testWidgets('cancelling the unlink confirm makes no call', (tester) async {
    final links = _linkService();
    await _pump(tester, teams: _teamService(), links: links);

    await tapTeamAction(tester, 'Unlink team');
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(links.recorder.countOf('unlink'), 0);
    expect(find.text('Linked team'), findsOneWidget);
  });

  testWidgets('320 dp, text scale 2, dark: badges and actions, no overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = TeamsController(
      _teamService(),
      'l1',
      links: _linkService(),
    );
    await controller.load();
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      _Host(controller: controller, canManage: true),
      deps: testAppDependencies(),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await openTeamMenu(tester);
    expect(find.text('Unlink team'), findsOneWidget);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    await openTeamMenu(tester, index: 1);
    expect(find.text('Cancel request'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'cancelling an invitation of an added entry asks first and removes it',
    (tester) async {
      final teams = FakeTeamService(
        teams: [
          Team(id: 't2', leagueId: 'l1', name: 'Tigers', addedForLink: true),
        ],
      );
      final links = FakeTeamLinkService(
        teams: teams,
        requests: [
          const TeamLinkRequest(
            id: 'r2',
            teamId: 't2',
            teamProfileId: 'p2',
            status: TeamLinkStatus.pending,
          ),
        ],
      );
      await _pump(tester, teams: teams, links: links);

      await tapTeamAction(tester, 'Cancel request');
      expect(
        find.text('Cancel the invitation and remove Tigers from the league?'),
        findsOneWidget,
      );
      expect(links.recorder.countOf('revoke'), 0);

      // The dialog title and its confirm button both read "Cancel request"; the button comes last.
      await tester.tap(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Cancel request'),
            )
            .last,
      );
      await tester.pumpAndSettle();

      expect(links.recorder.countOf('revoke'), 1);
      expect(find.text('Tigers'), findsNothing);
      expect(
        find.text('Invitation cancelled, team removed from the league.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('a declined entry is red, and the owner renews it', (
    tester,
  ) async {
    final teams = FakeTeamService(
      teams: [
        Team(
          id: 't4',
          leagueId: 'l1',
          name: 'Owls',
          addedForLink: true,
          linkDeclinedAt: DateTime.utc(2027, 1, 2),
        ),
      ],
    );
    final links = FakeTeamLinkService(teams: teams)
      ..declined.add(
        const TeamLinkRequest(
          id: 'd4',
          teamId: 't4',
          teamProfileId: 'p4',
          status: TeamLinkStatus.declined,
        ),
      );
    await _pump(tester, teams: teams, links: links);

    expect(
      find.textContaining("The team's owner declined to take part."),
      findsOneWidget,
    );
    await tapTeamAction(tester, 'Renew invitation');

    expect(_argsOf(links, 'requestLink'), ['t4', 'p4']);
    expect(find.text('Invitation sent again.'), findsOneWidget);
    expect(find.textContaining("The team's owner declined"), findsNothing);
  });
}
