import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/visibility_badge.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';

import '../fakes/fake_preferences_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

final _deps = fakeDependencies(
  preferences: FakePreferencesService(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.6.0', envName: 'local'),
);

void main() {
  setUpAll(loadBundledRoboto);

  const cases = {
    (true, 'en'): ('Public', Icons.public),
    (true, 'pl'): ('Publiczna', Icons.public),
    (false, 'en'): ('Private', Icons.lock_outline),
    (false, 'pl'): ('Prywatna', Icons.lock_outline),
  };

  for (final entry in cases.entries) {
    final (isPublic, locale) = entry.key;
    final (label, icon) = entry.value;
    testWidgets('${isPublic ? 'public' : 'private'} shows "$label" ($locale)', (
      tester,
    ) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Center(child: VisibilityBadge(isPublic: isPublic)),
        ),
        deps: _deps,
        locale: Locale(locale),
      );

      expect(find.text(label), findsOneWidget);
      expect(find.byIcon(icon), findsOneWidget);
      expect(find.bySemanticsLabel(label), findsOneWidget);
    });
  }

  testWidgets('public is a gold tint, private is neutral (S167)', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const Scaffold(
        body: Column(
          children: [
            VisibilityBadge(isPublic: true),
            VisibilityBadge(isPublic: false),
          ],
        ),
      ),
      deps: _deps,
    );
    final ctx = tester.element(find.byType(Scaffold));
    Color fill(IconData icon) =>
        (tester
                    .widget<DecoratedBox>(
                      find
                          .ancestor(
                            of: find.byIcon(icon),
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color!;
    expect(fill(Icons.public), AppColors.goldTint);
    expect(fill(Icons.lock_outline), AppColors.surfaceVariant(ctx));
    expect(
      tester.widget<Icon>(find.byIcon(Icons.public)).color,
      AppColors.onGold,
    );
    expect(
      tester.widget<Icon>(find.byIcon(Icons.lock_outline)).color,
      AppColors.textSecondary(ctx),
    );
  });

  testWidgets('long Polish label does not overflow at 320 dp, text scale 2', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(
      tester,
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: VisibilityBadge(isPublic: false),
            ),
          ),
        ),
      ),
      deps: _deps,
      locale: const Locale('pl'),
    );

    expect(tester.takeException(), isNull);
  });
}
