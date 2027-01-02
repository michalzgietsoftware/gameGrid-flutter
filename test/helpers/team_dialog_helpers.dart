import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/teams_controller.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/league/team_dialog.dart';
import 'package:game_grid/services/team_link_service.dart';

import '../fakes/fake_team_link_service.dart';
import '../fakes/fake_team_service.dart';
import 'pump_app.dart';
import 'test_dependencies.dart';

Team team(String id, String name, {String? logo}) =>
    Team(id: id, leagueId: 'l1', name: name, logoUrl: logo);

/// Host page: a button that opens the dialog, and the names of the teams (refreshed by the
/// controller), so tests can see the list update.
class TeamDialogHost extends StatelessWidget {
  const TeamDialogHost({
    super.key,
    required this.teams,
    this.editing,
    this.links,
    this.league,
  });

  final TeamsController teams;

  /// The team to edit, or null for the add form.
  final Team? editing;

  /// The link service of the suggestions (S98), or null for no search.
  final TeamLinkService? links;

  /// The league of the confirmation text (S165), or null.
  final League? league;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: teams,
        builder: (context, _) => Column(
          children: [
            FilledButton(
              onPressed: () => showTeamDialog(
                context,
                teams: teams,
                team: editing,
                links: links,
                league: league,
              ),
              child: const Text('open'),
            ),
            for (final t in teams.teams) Text(t.name, key: ValueKey(t.id)),
          ],
        ),
      ),
    );
  }
}

/// Mounts a [TeamDialogHost] for [teams] (loaded first) in [locale]. [links] turns on the S98 search.
Future<TeamsController> pumpHost(
  WidgetTester tester, {
  required FakeTeamService fake,
  Team? editing,
  Locale locale = const Locale('en'),
  FakeTeamLinkService? links,
  League? league,
}) async {
  final controller = TeamsController(fake, 'l1');
  await controller.load();
  addTearDown(controller.dispose);
  await pumpApp(
    tester,
    TeamDialogHost(
      teams: controller,
      editing: editing,
      links: links,
      league: league,
    ),
    deps: testAppDependencies(),
    locale: locale,
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<void> openDialog(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

Future<void> enter(WidgetTester tester, {String? name, String? logo}) async {
  if (name != null) await tester.enterText(field('Team Name'), name);
  if (logo != null) await tester.enterText(field('Logo (URL)'), logo);
}

Future<void> tapSave(WidgetTester tester, {String label = 'Save'}) async {
  await tester.tap(find.widgetWithText(FilledButton, label));
  await tester.pumpAndSettle();
}

void setView(WidgetTester tester, double width, {double bottomInset = 0}) {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  tester.view.viewInsets = FakeViewPadding(bottom: bottomInset);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
}
