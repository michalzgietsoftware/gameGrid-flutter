import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/request_card.dart';

import '../helpers/bundled_fonts.dart';

const _pad = 16.0;

/// A list at [width] with a request card and, as on My teams, a team card (a Card with a ListTile).
Future<void> _pumpList(
  WidgetTester tester,
  double width, {
  bool narrowActions = false,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(_pad),
          children: [
            RequestCard(
              key: const ValueKey('request'),
              text: const Text('Summer Cup (2027) wants to add Blue Foxes.'),
              actions: [
                FilledButton(onPressed: () {}, child: const Text('Accept')),
                OutlinedButton(
                  onPressed: () {},
                  child: Text(
                    narrowActions ? 'Decline the request for good' : 'Decline',
                  ),
                ),
              ],
            ),
            Card(
              key: const ValueKey('team'),
              child: ListTile(title: const Text('Blue Foxes')),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('shows the text and the actions', (tester) async {
    await _pumpList(tester, 1200);

    expect(
      find.text('Summer Cup (2027) wants to add Blue Foxes.'),
      findsOneWidget,
    );
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
  });

  testWidgets('full width: as wide as the team card at 1200 dp and at 360 dp', (
    tester,
  ) async {
    for (final width in [1200.0, 360.0]) {
      await _pumpList(tester, width);

      final request = tester.getSize(find.byKey(const ValueKey('request')));
      final team = tester.getSize(find.byKey(const ValueKey('team')));
      expect(request.width, team.width, reason: 'at $width dp');
      expect(request.width, width - 2 * _pad, reason: 'at $width dp');
    }
  });

  testWidgets('the actions wrap on a narrow screen, without overflow', (
    tester,
  ) async {
    await _pumpList(tester, 320, narrowActions: true);

    expect(tester.takeException(), isNull);
    final accept = tester.getTopLeft(find.text('Accept'));
    final decline = tester.getTopLeft(
      find.text('Decline the request for good'),
    );
    expect(decline.dy, greaterThan(accept.dy));
  });
}
