import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/version_footer.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';

import '../fakes/fake_preferences_service.dart';
import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

AppDependencies _deps(String version) => fakeDependencies(
  preferences: FakePreferencesService(),
  flags: const FeatureFlags.allOn(),
  buildInfo: BuildInfo(version: version, envName: 'local'),
);

void main() {
  testWidgets('renders version and environment, selectable', (tester) async {
    await pumpApp(tester, const VersionFooter(), deps: _deps('v0.1.2'));

    expect(find.text('v0.1.2 · local'), findsOneWidget);
    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets('EN semantics label', (tester) async {
    await pumpApp(tester, const VersionFooter(), deps: _deps('v0.1.2'));

    expect(
      find.bySemanticsLabel('Build v0.1.2, environment local'),
      findsOneWidget,
    );
  });

  testWidgets('PL semantics label', (tester) async {
    await pumpApp(
      tester,
      const VersionFooter(),
      deps: _deps('v0.1.2'),
      locale: const Locale('pl'),
    );

    expect(
      find.bySemanticsLabel('Wersja v0.1.2, środowisko local'),
      findsOneWidget,
    );
  });

  testWidgets('unknown version is shown when APP_VERSION is absent', (
    tester,
  ) async {
    await pumpApp(tester, const VersionFooter(), deps: _deps('unknown'));

    expect(find.text('unknown · local'), findsOneWidget);
  });

  testWidgets('long dirty version wraps without overflow at 320 dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(
      tester,
      const Center(child: VersionFooter()),
      deps: _deps('v0.1.1-12-gabc1234def-dirty'),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the privacy policy link beside the version (S101)', (
    tester,
  ) async {
    await pumpApp(tester, const VersionFooter(), deps: _deps('v0.1.2'));

    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('v0.1.2 · local'), findsOneWidget);
  });

  testWidgets('the policy link is Polish in Polish (S101)', (tester) async {
    await pumpApp(
      tester,
      const VersionFooter(),
      deps: _deps('v0.1.2'),
      locale: const Locale('pl'),
    );

    expect(find.text('Polityka prywatności'), findsOneWidget);
  });
}
