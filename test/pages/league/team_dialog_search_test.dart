import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/models/team_profile_suggestion.dart';
import 'package:game_grid/models/team_link_request.dart';

import '../../fakes/fake_team_link_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/team_dialog_helpers.dart';

/// Search debounce of the controller (S98): pump past it after each keystroke.
const Duration _debounce = Duration(milliseconds: 310);

const TeamProfileSuggestion _managed = TeamProfileSuggestion(
  id: 'p1',
  name: 'Lions Club',
  city: 'Krakow',
  hasManager: true,
);

const TeamProfileSuggestion _unmanaged = TeamProfileSuggestion(
  id: 'p2',
  name: 'Lions Free',
  hasManager: false,
);

/// The link fake of a dialog test. [teams] is the team fake of the host, so a suggestion pick adds its
/// entry there as the server does.
FakeTeamLinkService _links({FakeTeamService? teams}) => FakeTeamLinkService(
  suggestions: const [_managed, _unmanaged],
  teams: teams,
);

/// Types [text] in the name field and waits past the debounce.
Future<void> _typeName(WidgetTester tester, String text) async {
  await tester.enterText(field('Team Name'), text);
  await tester.pump(_debounce);
}

void main() {
  setUpAll(loadBundledRoboto);

  group('search', () {
    testWidgets('no search call for 0 to 2 characters', (tester) async {
      setView(tester, 1000);
      final links = _links();
      await pumpHost(tester, fake: FakeTeamService(), links: links);
      await openDialog(tester);

      await _typeName(tester, 'L');
      await _typeName(tester, 'Li');

      expect(links.recorder.countOf('search'), 0);
      expect(
        find.text('Type at least 3 letters to find a team'),
        findsOneWidget,
      );
    });

    testWidgets('one search after 3 characters lists the matches', (
      tester,
    ) async {
      setView(tester, 1000);
      final links = _links();
      await pumpHost(tester, fake: FakeTeamService(), links: links);
      await openDialog(tester);

      await _typeName(tester, 'Lio');
      expect(links.recorder.countOf('search'), 1);
      expect(find.text('Lions Club'), findsOneWidget);

      await _typeName(tester, 'Lions');
      expect(links.recorder.countOf('search'), 2);
      expect(find.text('Lions Club'), findsOneWidget);
      expect(find.text('Krakow'), findsOneWidget);
      expect(find.text('Lions Free'), findsOneWidget);
      expect(find.text('Add "Lions" as a new team'), findsOneWidget);
      expect(find.text('Type at least 3 letters to find a team'), findsNothing);
    });

    testWidgets('picking a suggestion fills the name and requests the link', (
      tester,
    ) async {
      setView(tester, 1000);
      final fake = FakeTeamService();
      final links = _links(teams: fake);
      await pumpHost(tester, fake: fake, links: links);
      await openDialog(tester);
      await _typeName(tester, 'Lions');

      await tester.tap(find.text('Lions Club'));
      await tester.pump();

      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: field('Team Name'),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        'Lions Club',
      );
      expect(find.text('Lions Free'), findsNothing);

      await tapSave(tester);

      expect(fake.recorder.countOf('add'), 0);
      expect(links.recorder.countOf('addTeamWithLinkRequest'), 1);
      expect(links.recorder.calls.last.args, ['l1', 'Lions Club', 'p1']);
      // A team with a manager waits for the answer: the normal added text.
      expect(find.text('Team added successfully!'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('a team without a manager is linked at once', (tester) async {
      setView(tester, 1000);
      final fake = FakeTeamService();
      final links = _links(teams: fake)
        ..nextLinkStatus = TeamLinkStatus.accepted;
      await pumpHost(tester, fake: fake, links: links);
      await openDialog(tester);
      await _typeName(tester, 'Lions');

      await tester.tap(find.text('Lions Free'));
      await tester.pump();
      await tapSave(tester);

      expect(links.recorder.calls.last.args, ['l1', 'Lions Free', 'p2']);
      expect(
        find.text('Linked. The team has no manager yet; you can invite one.'),
        findsOneWidget,
      );
      expect(find.text('Team added successfully!'), findsNothing);
    });

    testWidgets('editing the name after a pick drops the pick', (tester) async {
      setView(tester, 1000);
      final fake = FakeTeamService();
      final links = _links(teams: fake);
      await pumpHost(tester, fake: fake, links: links);
      await openDialog(tester);
      await _typeName(tester, 'Lions');
      await tester.tap(find.text('Lions Club'));
      await tester.pump();

      await enter(tester, name: 'Lions Club X');
      await tapSave(tester);

      expect(fake.recorder.countOf('add'), 1);
      expect(links.recorder.countOf('addTeamWithLinkRequest'), 0);
    });

    testWidgets('manual name without a pick keeps the S27 flow, no link', (
      tester,
    ) async {
      setView(tester, 1000);
      final fake = FakeTeamService();
      final links = _links();
      await pumpHost(tester, fake: fake, links: links);
      await openDialog(tester);
      await _typeName(tester, 'Lions');

      await tester.tap(find.text('Add "Lions" as a new team'));
      await tester.pump();
      expect(find.text('Lions Club'), findsNothing);

      await tapSave(tester);

      expect(fake.recorder.countOf('add'), 1);
      expect(links.recorder.countOf('requestLink'), 0);
      expect(find.text('Team added successfully!'), findsOneWidget);
      expect(find.text('Lions'), findsOneWidget);
    });

    testWidgets(
      'a refused link request saves nothing and keeps the form open',
      (tester) async {
        setView(tester, 1000);
        final fake = FakeTeamService();
        final links = _links(teams: fake)
          ..addWithLinkError = const Conflict(ConflictKind.teamProfileNotFound);
        await pumpHost(tester, fake: fake, links: links);
        await openDialog(tester);
        await _typeName(tester, 'Lions');
        await tester.tap(find.text('Lions Club'));
        await tester.pump();

        await tapSave(tester);

        // A refused request saves nothing: the form stays open and no entry is added.
        expect(find.byType(Dialog), findsOneWidget);
        expect(fake.teams, isEmpty);
        expect(find.text('Team added successfully!'), findsNothing);
      },
    );

    testWidgets('without links there is no search UI', (tester) async {
      setView(tester, 1000);
      final links = _links();
      await pumpHost(tester, fake: FakeTeamService());
      await openDialog(tester);

      await _typeName(tester, 'Lions');

      expect(links.recorder.countOf('search'), 0);
      expect(find.text('Type at least 3 letters to find a team'), findsNothing);
      expect(find.text('Lions Club'), findsNothing);
    });

    testWidgets('edit mode has no search UI even with links', (tester) async {
      setView(tester, 1000);
      final lions = team('t1', 'Lions');
      final links = _links();
      await pumpHost(
        tester,
        fake: FakeTeamService(teams: [lions]),
        editing: lions,
        links: links,
      );
      await openDialog(tester);

      await _typeName(tester, 'Lions Club');

      expect(links.recorder.countOf('search'), 0);
    });
  });

  group('layout', () {
    testWidgets('320 dp, text scale 2, suggestions and hint: no overflow', (
      tester,
    ) async {
      setView(tester, 320);
      await pumpHost(tester, fake: FakeTeamService(), links: _links());
      await openDialog(tester);
      await _textScaled(tester, 2);

      expect(tester.takeException(), isNull);
      await _typeName(tester, 'Lions');
      expect(find.text('Lions Club'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dark theme with suggestions: no overflow', (tester) async {
      setView(tester, 390);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await pumpHost(tester, fake: FakeTeamService(), links: _links());
      await openDialog(tester);
      await _typeName(tester, 'Lions');

      expect(find.text('Lions Club'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed search clears the list silently', (tester) async {
      setView(tester, 1000);
      final links = _links()..searchError = const Unknown('x');
      await pumpHost(tester, fake: FakeTeamService(), links: links);
      await openDialog(tester);

      await _typeName(tester, 'Lions');

      expect(find.text('Lions Club'), findsNothing);
      expect(find.text('Add "Lions" as a new team'), findsOneWidget);
    });
  });
}

/// Sets the text scale of the whole test app: the dialog route is built below the MaterialApp, so the
/// scale is applied through the platform dispatcher.
Future<void> _textScaled(WidgetTester tester, double scale) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpAndSettle();
}
