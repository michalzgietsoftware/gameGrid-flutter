import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/app_scaffold.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/design/backdrop.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';

import '../fakes/fake_preferences_service.dart';
import '../helpers/test_dependencies.dart';

const _bodyKey = Key('body');

Future<void> _pumpAt(
  WidgetTester tester,
  Size size, {
  bool flat = false,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    Dependencies(
      dependencies: fakeDependencies(
        preferences: FakePreferencesService(),
        flags: const FeatureFlags.allOn(),
        buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
      ),
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppScaffold(
          title: 'Title',
          flat: flat,
          body: const SizedBox.expand(key: _bodyKey),
        ),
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

  for (final brightness in Brightness.values) {
    testWidgets(
      '${brightness.name}: painted backdrop by default, transparent scaffold',
      (tester) async {
        await _pumpAt(tester, const Size(800, 800), brightness: brightness);

        expect(find.byType(AppBackdrop), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AppBackdrop),
            matching: find.byType(CustomPaint),
          ),
          findsOneWidget,
        );
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffold.backgroundColor, Colors.transparent);
      },
    );

    testWidgets('${brightness.name}: flat uses the theme page colour', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        const Size(800, 800),
        flat: true,
        brightness: brightness,
      );

      expect(
        find.descendant(
          of: find.byType(AppBackdrop),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, isNull);
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('${brightness.name}: version footer below the body', (
      tester,
    ) async {
      await _pumpAt(tester, const Size(800, 800), brightness: brightness);

      final body = tester.getRect(find.byKey(_bodyKey));
      final footer = tester.getRect(find.text('v0.1.2 · local'));
      expect(footer.top, greaterThanOrEqualTo(body.bottom));
    });
  }

  testWidgets('version footer does not overflow at 320 dp', (tester) async {
    await _pumpAt(tester, const Size(320, 640));

    expect(tester.takeException(), isNull);
    expect(find.text('v0.1.2 · local'), findsOneWidget);
  });
}
