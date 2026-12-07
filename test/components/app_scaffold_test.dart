import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/app_scaffold.dart';
import 'package:game_grid/design/tokens.dart';

const _bodyKey = Key('body');

Future<void> _pumpAt(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: AppScaffold(
        title: 'Title',
        body: const SizedBox.expand(key: _bodyKey),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('narrow surface keeps a 16 dp gutter', (tester) async {
    await _pumpAt(tester, const Size(360, 800));

    final body = tester.getRect(find.byKey(_bodyKey));
    expect(body.left, AppSpacing.gutter);
    expect(body.right, 360 - AppSpacing.gutter);
    expect(body.width, lessThanOrEqualTo(AppLayout.maxContentWidth));
  });

  testWidgets('wide surface caps content width and centres it', (tester) async {
    await _pumpAt(tester, const Size(1400, 900));

    final body = tester.getRect(find.byKey(_bodyKey));
    expect(body.width, lessThanOrEqualTo(AppLayout.maxContentWidth));
    expect(body.width, AppLayout.maxContentWidth - 2 * AppSpacing.gutter);
    expect(body.center.dx, closeTo(1400 / 2, 0.5));
  });
}
