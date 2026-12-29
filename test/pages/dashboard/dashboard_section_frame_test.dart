import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/pages/dashboard/dashboard_section_frame.dart';

import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _deps = fakeDependencies(
  preferences: FakePreferencesService(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.9.2', envName: 'local'),
);

Future<void> _pump(WidgetTester tester, {String title = 'My leagues'}) async {
  tester.view.physicalSize = const Size(1100, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpApp(
    tester,
    Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: DashboardSectionFrame(
          title: title,
          state: ViewState.ready,
          error: null,
          onRetry: () {},
          action: FilledButton(onPressed: () {}, child: const Text('Create')),
          child: const SizedBox(height: 10),
        ),
      ),
    ),
    deps: _deps,
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('the action sits at the right end of the heading row', (
    tester,
  ) async {
    await _pump(tester);

    final frame = tester.getRect(find.byType(DashboardSectionFrame));
    final button = tester.getRect(find.byType(FilledButton));
    expect(button.right, frame.right);
    expect(button.left, greaterThan(frame.right - 300));
  });

  testWidgets('a long title ellipsises before the action does', (tester) async {
    await _pump(tester, title: 'A very long section title ' * 20);

    final frame = tester.getRect(find.byType(DashboardSectionFrame));
    final button = tester.getRect(find.byType(FilledButton));
    expect(button.right, frame.right);
    expect(tester.takeException(), isNull);
  });
}
