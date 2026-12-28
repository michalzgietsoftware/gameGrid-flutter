import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/league/team_card.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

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
      expect(find.text('Cancel request'), findsNothing);
      expect(find.text('Unlink team'), findsNothing);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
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
      expect(find.text('Unlink team'), findsNothing);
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

      await tester.tap(find.text('Unlink team'));
      await tester.pump();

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

      await tester.tap(find.text('Unlink team'));
      await tester.pump();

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
      expect(find.text('Cancel request'), findsNothing);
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

      await tester.tap(find.text('Cancel request'));
      await tester.pump();

      expect(revoked, 1);
      expect(find.text('Unlink team'), findsNothing);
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
        expect(find.text('Unlink team'), findsOneWidget);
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
      expect(find.text('Cancel request'), findsOneWidget);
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
      expect(find.text('Renew invitation'), findsNothing);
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

      await tester.tap(find.text('Renew invitation'));
      await tester.pump();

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
