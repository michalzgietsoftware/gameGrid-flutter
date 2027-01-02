import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/version_footer.dart';
import 'package:game_grid/design/component_tokens.dart';
import 'package:game_grid/design/palette.dart';
import 'package:game_grid/design/tokens.dart';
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

  testWidgets('the version text uses textPrimary (S168)', (tester) async {
    await pumpApp(tester, const VersionFooter(), deps: _deps('v0.1.2'));

    final text = tester.widget<SelectableText>(find.byType(SelectableText));
    final context = tester.element(find.byType(VersionFooter));
    expect(text.style?.color, AppColors.textPrimary(context));
  });

  test(
    'the footer text meets 4.5:1 on every backdrop colour behind it (S168)',
    () {
      double ratio(Color a, Color b) {
        final la = a.computeLuminance();
        final lb = b.computeLuminance();
        final hi = la > lb ? la : lb;
        final lo = la > lb ? lb : la;
        return (hi + 0.05) / (lo + 0.05);
      }

      Color over(Color top, double opacity, Color base) =>
          Color.alphaBlend(top.withValues(alpha: opacity), base);

      // Colours the footer can sit on: both gradient stops, the tilted panel, the front swoosh and
      // the back swoosh over the front one, each blended over the gradient stop it is painted on.
      final cases = [
        (
          'light',
          AppPaletteLight.textPrimary,
          [
            AppPaletteLight.backgroundTop,
            AppPaletteLight.backgroundBottom,
            over(
              AppPaletteLight.backdropShape,
              AppComponentTokens.backdropShapeOpacityLight,
              AppPaletteLight.backgroundBottom,
            ),
            over(
              AppPaletteLight.backdropSwoosh,
              AppComponentTokens.backdropSwooshOpacityLight,
              AppPaletteLight.backgroundBottom,
            ),
            over(
              AppPaletteLight.backdropSwooshAlt,
              AppComponentTokens.backdropSwooshAltOpacityLight,
              over(
                AppPaletteLight.backdropSwoosh,
                AppComponentTokens.backdropSwooshOpacityLight,
                AppPaletteLight.backgroundBottom,
              ),
            ),
          ],
        ),
        (
          'dark',
          AppPaletteDark.textPrimary,
          [
            AppPaletteDark.backgroundTop,
            AppPaletteDark.backgroundBottom,
            over(
              AppPaletteDark.backdropShape,
              AppComponentTokens.backdropShapeOpacityDark,
              AppPaletteDark.backgroundBottom,
            ),
            over(
              AppPaletteDark.backdropSwoosh,
              AppComponentTokens.backdropSwooshOpacityDark,
              AppPaletteDark.backgroundBottom,
            ),
            over(
              AppPaletteDark.backdropSwooshAlt,
              AppComponentTokens.backdropSwooshAltOpacityDark,
              over(
                AppPaletteDark.backdropSwoosh,
                AppComponentTokens.backdropSwooshOpacityDark,
                AppPaletteDark.backgroundBottom,
              ),
            ),
          ],
        ),
      ];
      for (final (name, text, backgrounds) in cases) {
        final minimum = backgrounds
            .map((bg) => ratio(text, bg))
            .reduce((a, b) => a < b ? a : b);
        expect(minimum, greaterThanOrEqualTo(4.5), reason: name);
      }
    },
  );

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
