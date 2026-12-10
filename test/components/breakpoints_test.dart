import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/breakpoints.dart';
import 'package:game_grid/design/tokens.dart';

Future<bool> _isWideAt(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  late bool result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          result = isWide(context);
          return const SizedBox();
        },
      ),
    ),
  );
  return result;
}

void main() {
  testWidgets('isWide is false below the breakpoint', (tester) async {
    expect(await _isWideAt(tester, AppLayout.wideBreakpoint - 1), isFalse);
  });

  testWidgets('isWide is true at the breakpoint', (tester) async {
    expect(await _isWideAt(tester, AppLayout.wideBreakpoint), isTrue);
  });
}
