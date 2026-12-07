import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/app_logo.dart';
import 'package:game_grid/components/team_avatar.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/services/preferences_service.dart';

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
);

final _en = AppLocalizationsEn();

/// The single [Image] under test; asserts there is exactly one.
Image _onlyImage(WidgetTester tester) {
  expect(find.byType(Image), findsOneWidget);
  return tester.widget<Image>(find.byType(Image));
}

void main() {
  testWidgets('null logoUrl renders the default asset', (tester) async {
    await pumpApp(tester, const TeamAvatar(size: 40), deps: _deps);

    final image = _onlyImage(tester);
    expect(image.image, isA<AssetImage>());
    expect((image.image as AssetImage).assetName, brandLogoAsset);
    expect(find.byType(ClipOval), findsOneWidget);
    expect(find.bySemanticsLabel(_en.teamAvatarSemantics), findsOneWidget);
  });

  testWidgets('empty logoUrl renders the default asset', (tester) async {
    await pumpApp(tester, const TeamAvatar(logoUrl: '', size: 40), deps: _deps);

    expect(_onlyImage(tester).image, isA<AssetImage>());
  });

  testWidgets('blank logoUrl renders the default asset', (tester) async {
    await pumpApp(
      tester,
      const TeamAvatar(logoUrl: '   ', size: 40),
      deps: _deps,
    );

    expect(_onlyImage(tester).image, isA<AssetImage>());
  });

  testWidgets('non-empty URL renders a network image of the given size', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const TeamAvatar(logoUrl: 'https://example.com/logo.png', size: 40),
      deps: _deps,
    );

    final image = _onlyImage(tester);
    expect(image.image, isA<NetworkImage>());
    expect((image.image as NetworkImage).url, 'https://example.com/logo.png');
    expect(image.width, 40);
    expect(image.height, 40);
  });

  testWidgets('URL that fails to load shows the default asset', (tester) async {
    // flutter_test answers network requests with HTTP 400, so the load fails and
    // errorBuilder swaps in the default asset. The failed Image stays in the tree
    // around it, so look for the asset image by type rather than counting Images.
    await pumpApp(
      tester,
      const TeamAvatar(logoUrl: 'https://example.com/missing.png', size: 40),
      deps: _deps,
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();

    expect(
      find.byWidgetPredicate((w) => w is Image && w.image is AssetImage),
      findsOneWidget,
    );
  });
}
