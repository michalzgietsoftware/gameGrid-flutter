import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/models/team_profile_suggestion.dart';
import 'package:game_grid/pages/teams/link_accept_dialog.dart';

import '../../fakes/fake_team_link_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/team_dialog_helpers.dart';

const Duration _debounce = Duration(milliseconds: 310);

const TeamProfileSuggestion _own = TeamProfileSuggestion(
  id: 'p1',
  name: 'Siatkarz Zabki',
  hasManager: true,
);

const TeamProfileSuggestion _foreign = TeamProfileSuggestion(
  id: 'p2',
  name: 'Siatkarz Other',
  hasManager: true,
);

League _league({required bool isPublic}) => League(
  id: 'l1',
  userId: 'u1',
  name: 'Spring League',
  seasonName: '2027',
  status: LeagueStatus.planned,
  startDate: DateTime.utc(2027, 3, 1),
  isPublic: isPublic,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
  version: 1,
);

/// Opens the dialog, types the name and picks [name] from the list.
Future<void> _pick(WidgetTester tester, String name) async {
  await openDialog(tester);
  await tester.enterText(field('Team Name'), 'Siatkarz');
  await tester.pump(_debounce);
  await tester.tap(find.text(name));
  await tester.pump();
}

void main() {
  setUpAll(loadBundledRoboto);

  Future<(FakeTeamService, FakeTeamLinkService)> mount(
    WidgetTester tester, {
    required bool isPublic,
  }) async {
    setView(tester, 1000);
    final fake = FakeTeamService();
    final links = FakeTeamLinkService(
      suggestions: const [_own, _foreign],
      teams: fake,
    )..managedProfileIds.add('p1');
    await pumpHost(
      tester,
      fake: fake,
      links: links,
      league: _league(isPublic: isPublic),
    );
    return (fake, links);
  }

  testWidgets('an own team asks first; Accept saves and says Team linked', (
    tester,
  ) async {
    final (_, links) = await mount(tester, isPublic: false);
    links.nextLinkStatus = TeamLinkStatus.accepted;
    await _pick(tester, 'Siatkarz Zabki');

    await tapSave(tester);

    // Nothing is saved before the answer.
    expect(links.recorder.countOf('addTeamWithLinkRequest'), 0);
    expect(find.textContaining('Spring League (2027) wants to add'), findsOne);
    expect(
      find.text('If the league is public, your team page becomes public.'),
      findsNothing,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Accept'));
    await tester.pumpAndSettle();

    expect(links.recorder.calls.last.args, ['l1', 'Siatkarz Zabki', 'p1']);
    expect(find.text('Team linked'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('a public league adds the public team note', (tester) async {
    await mount(tester, isPublic: true);
    await _pick(tester, 'Siatkarz Zabki');

    await tapSave(tester);

    expect(
      find.text('If the league is public, your team page becomes public.'),
      findsOneWidget,
    );
  });

  testWidgets('Cancel saves nothing and keeps the form open', (tester) async {
    final (_, links) = await mount(tester, isPublic: false);
    await _pick(tester, 'Siatkarz Zabki');
    await tapSave(tester);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
    await tester.pumpAndSettle();

    expect(links.recorder.countOf('addTeamWithLinkRequest'), 0);
    expect(find.byType(Dialog), findsOneWidget);
    expect(field('Team Name'), findsOneWidget);
    expect(find.text('Team linked'), findsNothing);
  });

  testWidgets('a team the user does not manage saves without asking', (
    tester,
  ) async {
    final (_, links) = await mount(tester, isPublic: false);
    await _pick(tester, 'Siatkarz Other');

    await tapSave(tester);

    expect(find.textContaining('wants to add'), findsNothing);
    expect(links.recorder.countOf('addTeamWithLinkRequest'), 1);
    expect(find.text('Team added successfully!'), findsOneWidget);
  });

  testWidgets('Accept with a pending server answer does not say Team linked', (
    tester,
  ) async {
    final (_, links) = await mount(tester, isPublic: false);
    links.nextLinkStatus = TeamLinkStatus.pending;
    await _pick(tester, 'Siatkarz Zabki');
    await tapSave(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Accept'));
    await tester.pumpAndSettle();

    expect(links.recorder.countOf('addTeamWithLinkRequest'), 1);
    expect(find.text('Team linked'), findsNothing);
    expect(find.text('Team added successfully!'), findsOneWidget);
  });

  testWidgets('a second tap on Save while the check runs does nothing', (
    tester,
  ) async {
    final (_, links) = await mount(tester, isPublic: false);
    links.nextLinkStatus = TeamLinkStatus.accepted;
    links.managesDelay = const Duration(milliseconds: 200);
    await _pick(tester, 'Siatkarz Zabki');

    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.tap(save);
    await tester.pump(const Duration(milliseconds: 50));
    // The form is busy from the first tap: Save is disabled, a forced second tap is ignored.
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.tap(save, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));

    expect(links.recorder.countOf('managesTeam'), 1);
    expect(find.byType(LinkAcceptDialog), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Accept'));
    await tester.pumpAndSettle();

    expect(links.recorder.countOf('addTeamWithLinkRequest'), 1);
    expect(find.text('Team linked'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
