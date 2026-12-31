import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/league/team_card.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';
import '../../helpers/team_menu.dart';

Team _team({String? profileId}) =>
    Team(id: 't1', leagueId: 'l1', name: 'Lions', teamProfileId: profileId);

Future<void> _pump(
  WidgetTester tester,
  TeamCard card, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  await pumpApp(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Center(child: SizedBox(width: 320, child: card)),
        ),
      ),
    ),
    deps: testAppDependencies(),
  );
  await tester.pumpAndSettle();
}

/// The titles of the open team menu, in order (S166).
List<String> _menuLabels(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
    (tile.title! as Text).data!,
];

/// Whether the open menu entry [label] is enabled.
bool _entryEnabled(WidgetTester tester, String label) => tester
    .widget<ListTile>(
      find.ancestor(of: find.text(label), matching: find.byType(ListTile)),
    )
    .enabled;

void main() {
  setUpAll(loadBundledRoboto);

  group('unlinked card (unchanged from S26)', () {
    testWidgets('no badge and no link actions, even for owner and admin', (
      tester,
    ) async {
      await _pump(
        tester,
        TeamCard(
          team: _team(),
          editable: true,
          canManageLink: true,
          onRevoke: () {},
          onUnlink: () {},
        ),
      );

      expect(find.text('Linked team'), findsNothing);
      expect(find.text('Waiting for the team manager'), findsNothing);
      await openTeamMenu(tester);
      expect(_menuLabels(tester), ['Edit', 'Delete']);
    });
  });

  group('linked card', () {
    testWidgets('viewer sees the linked badge only', (tester) async {
      await _pump(
        tester,
        TeamCard(
          team: _team(profileId: 'p1'),
          editable: true,
          link: TeamLinkState.linked,
          onUnlink: () {},
        ),
      );

      expect(find.text('Linked team'), findsOneWidget);
      await openTeamMenu(tester);
      expect(_menuLabels(tester), ['Edit', 'Delete']);
    });

    testWidgets('owner or admin sees Unlink and it calls back', (tester) async {
      var unlinked = 0;
      await _pump(
        tester,
        TeamCard(
          team: _team(profileId: 'p1'),
          editable: true,
          link: TeamLinkState.linked,
          canManageLink: true,
          onUnlink: () => unlinked++,
        ),
      );

      await openTeamMenu(tester);
      expect(_menuLabels(tester), ['Edit', 'Delete', 'Unlink team']);
      await tester.tap(find.text('Unlink team'));
      await tester.pumpAndSettle();

      expect(unlinked, 1);
    });

    testWidgets('Unlink is not disabled by a frozen league', (tester) async {
      var unlinked = 0;
      await _pump(
        tester,
        TeamCard(
          team: _team(profileId: 'p1'),
          editable: false,
          frozenMessage: 'Frozen',
          link: TeamLinkState.linked,
          canManageLink: true,
          onUnlink: () => unlinked++,
        ),
      );

      await openTeamMenu(tester);
      // Edit and Delete are disabled with the reason as subtitle; Unlink stays enabled.
      expect(find.text('Frozen'), findsNWidgets(2));
      expect(_entryEnabled(tester, 'Edit'), isFalse);
      expect(_entryEnabled(tester, 'Delete'), isFalse);
      expect(_entryEnabled(tester, 'Unlink team'), isTrue);
      await tester.tap(find.text('Unlink team'));
      await tester.pumpAndSettle();

      expect(unlinked, 1);
    });
  });

  group('pending card', () {
    testWidgets('viewer sees the waiting badge only', (tester) async {
      await _pump(
        tester,
        TeamCard(
          team: _team(),
          editable: true,
          link: TeamLinkState.pending,
          onRevoke: () {},
        ),
      );

      expect(find.text('Waiting for the team manager'), findsOneWidget);
      await openTeamMenu(tester);
      expect(_menuLabels(tester), ['Edit', 'Delete']);
    });

    testWidgets('owner or admin sees Cancel request and it calls back', (
      tester,
    ) async {
      var revoked = 0;
      await _pump(
        tester,
        TeamCard(
          team: _team(),
          editable: true,
          link: TeamLinkState.pending,
          canManageLink: true,
          onRevoke: () => revoked++,
        ),
      );

      await openTeamMenu(tester);
      expect(_menuLabels(tester), ['Edit', 'Delete', 'Cancel request']);
      await tester.tap(find.text('Cancel request'));
      await tester.pumpAndSettle();

      expect(revoked, 1);
    });
  });

  group('menu (S166)', () {
    testWidgets('a team row is compact and has one menu button', (
      tester,
    ) async {
      await _pump(tester, TeamCard(team: _team(), editable: true));

      expect(find.byTooltip('Team actions'), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
      expect(tester.getSize(find.byType(TeamCard)).height, lessThan(72));
    });

    testWidgets('a frozen league disables Edit and Delete with the reason', (
      tester,
    ) async {
      await _pump(
        tester,
        TeamCard(
          team: _team(),
          editable: false,
          frozenMessage: 'Frozen',
          onEdit: () {},
          onDelete: () {},
        ),
      );

      await openTeamMenu(tester);

      expect(find.text('Frozen'), findsNWidgets(2));
      expect(_entryEnabled(tester, 'Edit'), isFalse);
      expect(_entryEnabled(tester, 'Delete'), isFalse);
    });
  });

  group('layout', () {
    testWidgets(
      '320 dp, text scale 2, dark theme, linked with actions: no overflow',
      (tester) async {
        await _pump(
          tester,
          TeamCard(
            team: _team(profileId: 'p1'),
            editable: true,
            link: TeamLinkState.linked,
            canManageLink: true,
            onEdit: () {},
            onDelete: () {},
            onUnlink: () {},
          ),
          brightness: Brightness.dark,
          textScale: 2,
        );

        expect(tester.takeException(), isNull);
        await openTeamMenu(tester);
        expect(find.text('Unlink team'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('320 dp, text scale 2, pending: no overflow', (tester) async {
      await _pump(
        tester,
        TeamCard(
          team: _team(),
          editable: true,
          link: TeamLinkState.pending,
          canManageLink: true,
          onRevoke: () {},
        ),
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
      await openTeamMenu(tester);
      expect(find.text('Cancel request'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('declined invitation (S140)', () {
    Team declinedTeam() => Team(
      id: 't1',
      leagueId: 'l1',
      name: 'Lions',
      addedForLink: true,
      linkDeclinedAt: DateTime.utc(2027, 1, 2),
    );

    const note =
        "The team's owner declined to take part. The team is removed when the schedule is created or the league starts.";

    testWidgets('a declined card is red with the note and no link badge', (
      tester,
    ) async {
      await _pump(
        tester,
        TeamCard(
          team: declinedTeam(),
          editable: true,
          link: TeamLinkState.declined,
        ),
      );

      expect(find.text(note), findsOneWidget);
      expect(find.text('Waiting for the team manager'), findsNothing);
      final card = tester.widget<Card>(find.byType(Card));
      final scheme = Theme.of(tester.element(find.byType(Card))).colorScheme;
      expect(card.color, scheme.errorContainer);
    });

    testWidgets('a viewer sees the note and no Renew invitation', (
      tester,
    ) async {
      await _pump(
        tester,
        TeamCard(
          team: declinedTeam(),
          editable: true,
          link: TeamLinkState.declined,
          onRenew: () {},
        ),
      );

      expect(find.text(note), findsOneWidget);
      await openTeamMenu(tester);
      expect(_menuLabels(tester), ['Edit', 'Delete']);
    });

    testWidgets('owner or admin sees Renew invitation and it calls back', (
      tester,
    ) async {
      var renewed = 0;
      await _pump(
        tester,
        TeamCard(
          team: declinedTeam(),
          editable: true,
          link: TeamLinkState.declined,
          canManageLink: true,
          onRenew: () => renewed++,
        ),
      );

      await openTeamMenu(tester);
      expect(_menuLabels(tester), ['Edit', 'Delete', 'Renew invitation']);
      await tester.tap(find.text('Renew invitation'));
      await tester.pumpAndSettle();

      expect(renewed, 1);
    });

    test(
      'teamLinkStateOf: a declined entry is declined, whatever the map says',
      () {
        expect(
          teamLinkStateOf(declinedTeam(), const {}),
          TeamLinkState.declined,
        );
      },
    );
  });
}
