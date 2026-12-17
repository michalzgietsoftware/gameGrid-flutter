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
}
