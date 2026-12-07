import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/app_logo.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/services/preferences_service.dart';
import 'package:game_grid/domain/build_info.dart';

import '../helpers/pump_app.dart';

class _NoopPreferences implements PreferencesService {
  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<void> setString(String key, String value) async {}

  @override
  Future<void> remove(String key) async {}
}

final _deps = AppDependencies(
  preferences: _NoopPreferences(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
);

void main() {
  testWidgets('renders the registered brand asset at the default size', (
    tester,
  ) async {
    await pumpApp(tester, const AppLogo(), deps: _deps);

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<AssetImage>());
    expect((image.image as AssetImage).assetName, brandLogoAsset);
    expect(image.width, 32);
    expect(image.height, 32);
  });

  testWidgets('the asset is registered in pubspec and loads', (tester) async {
    // Throws when the asset is missing from the bundle.
    final data = await rootBundle.load(brandLogoAsset);
    expect(data.lengthInBytes, greaterThan(0));
  });

  testWidgets('size parameter sets the edge length', (tester) async {
    await pumpApp(tester, const AppLogo(size: 64), deps: _deps);

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.width, 64);
    expect(image.height, 64);
  });

  testWidgets('semantics label is the localised logo label (EN)', (
    tester,
  ) async {
    await pumpApp(tester, const AppLogo(), deps: _deps);

    expect(
      find.bySemanticsLabel(AppLocalizationsEn().appLogoSemantics),
      findsOneWidget,
    );
  });

  testWidgets('semantics label follows the locale (PL)', (tester) async {
    await pumpApp(
      tester,
      const AppLogo(),
      deps: _deps,
      locale: const Locale('pl'),
    );

    expect(
      find.bySemanticsLabel(AppLocalizationsPl().appLogoSemantics),
      findsOneWidget,
    );
  });
}
