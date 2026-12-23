import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/referee_avatar.dart';
import 'package:game_grid/models/match_referee.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

MatchReferee _ref(RefereeStatus status) => MatchReferee(
  matchId: 'm1',
  userId: 'r1',
  status: status,
  displayName: 'Ann',
);

Future<void> _pump(
  WidgetTester tester,
  RefereeStatus status, {
  double scale = 1,
}) {
  return pumpApp(
    tester,
    Scaffold(
      body: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Center(child: RefereeAvatar(referee: _ref(status))),
      ),
    ),
    deps: testAppDependencies(),
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('confirmed is a normal avatar labelled Confirmed', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, RefereeStatus.confirmed);
    expect(find.bySemanticsLabel('Confirmed'), findsOneWidget);
    expect(find.byType(ColorFiltered), findsNothing);
    handle.dispose();
  });

  testWidgets('pending is greyed out and labelled Waiting for confirmation', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, RefereeStatus.pending);
    expect(find.bySemanticsLabel('Waiting for confirmation'), findsOneWidget);
    expect(find.byType(ColorFiltered), findsOneWidget);
    handle.dispose();
  });

  testWidgets('declined and expired show a chip with the state text', (
    tester,
  ) async {
    await _pump(tester, RefereeStatus.declined);
    expect(find.text('Declined'), findsOneWidget);
    await _pump(tester, RefereeStatus.expired);
    expect(find.text('No answer'), findsOneWidget);
    expect(find.byType(ColorFiltered), findsNothing);
  });

  testWidgets('revoked shows nothing', (tester) async {
    await _pump(tester, RefereeStatus.revoked);
    expect(find.byType(ClipOval), findsNothing);
    expect(find.text('Declined'), findsNothing);
  });

  for (final status in [RefereeStatus.pending, RefereeStatus.expired]) {
    testWidgets('${status.name} at 320 dp and text scale 2 does not overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, status, scale: 2);
      expect(tester.takeException(), isNull);
    });
  }
}
