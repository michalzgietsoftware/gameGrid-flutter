import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/design/backdrop_painter.dart';
import 'package:game_grid/components/bracket/bracket_view.dart';
import 'package:game_grid/components/loading_view.dart';
import 'package:game_grid/controllers/locale_controller.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/pages/dev_gallery_page.dart';
import 'package:game_grid/domain/build_info.dart';

import '../fakes/fake_preferences_service.dart';
import '../helpers/test_dependencies.dart';

const _plWelcome = 'Panel ligi dla amatorskiej siatkówki';

/// Pumps the gallery in a MaterialApp whose locale follows [LocaleController], as the app does.
/// Spinners never settle, so tests pump by duration instead of pumpAndSettle.
Future<LocaleController> _pumpGallery(WidgetTester tester) async {
  final controller = LocaleController(FakePreferencesService());
  await controller.load();
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
  );
  await tester.pumpWidget(
    ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Dependencies(
        dependencies: deps,
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: controller.locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: DevGalleryPage(localeController: controller),
        ),
      ),
    ),
  );
  await _settle(tester);
  return controller;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void _useSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('renders every section', (tester) async {
    _useSize(tester, const Size(800, 4200));
    await _pumpGallery(tester);

    expect(find.text('Dev gallery'), findsOneWidget);
    for (final title in [
      'Locale',
      'Colours and typography',
      'Feedback',
      'Team avatars and logo',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    // Two LoadingViews by design: the spinner and the skeleton sample.
    expect(find.byType(LoadingView), findsNWidgets(2));
  });

  testWidgets('shows the five bracket samples (S153)', (tester) async {
    _useSize(tester, const Size(800, 4200));
    await _pumpGallery(tester);

    final views = tester
        .widgetList<BracketView>(find.byType(BracketView, skipOffstage: false))
        .toList();
    expect(views.map((v) => v.size), [2, 8, 8, 16, 64]);
  });

  testWidgets('success and error snackbar buttons show a snackbar', (
    tester,
  ) async {
    _useSize(tester, const Size(800, 4200));
    await _pumpGallery(tester);

    await tester.tap(find.text('Success snackbar'));
    await _settle(tester);
    expect(find.text('Success snackbar (dev gallery)'), findsOneWidget);

    await tester.tap(find.text('Error snackbar'));
    await _settle(tester);
    expect(find.text('Error snackbar (dev gallery)'), findsOneWidget);
  });

  testWidgets('confirm that succeeds closes the dialog and reports it', (
    tester,
  ) async {
    _useSize(tester, const Size(800, 4200));
    await _pumpGallery(tester);

    await tester.tap(find.text('Confirm succeeds'));
    await _settle(tester);
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.text('Confirm'));
    await _settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Confirm (succeeds): confirmed'), findsOneWidget);
  });

  testWidgets('a throwing confirm keeps the dialog open with the error', (
    tester,
  ) async {
    _useSize(tester, const Size(800, 4200));
    await _pumpGallery(tester);

    await tester.tap(find.text('Confirm throws'));
    await _settle(tester);
    await tester.tap(find.text('Confirm'));
    await _settle(tester);

    expect(find.byType(AlertDialog), findsOneWidget);
    // The gallery's own ErrorView also shows this text, so scope the check to the dialog.
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Something went wrong. Please try again.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the language toggle switches the localised sample', (
    tester,
  ) async {
    _useSize(tester, const Size(800, 4200));
    final controller = await _pumpGallery(tester);
    expect(
      find.text('Localised sample: League admin for amateur volleyball'),
      findsOneWidget,
    );

    await tester.tap(find.text('Polish'));
    await _settle(tester);

    expect(controller.locale, const Locale('pl'));
    expect(find.text('Localised sample: $_plWelcome'), findsOneWidget);
  });

  testWidgets('the Flat/Painted toggle switches the page backdrop', (
    tester,
  ) async {
    _useSize(tester, const Size(800, 4200));
    await _pumpGallery(tester);
    // Matched by painter type: the gallery's own widgets also use CustomPaint.
    Finder backdropPaint() => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is AppBackdropPainter,
    );
    expect(backdropPaint(), findsOneWidget);

    await tester.tap(find.text('Flat'));
    await _settle(tester);
    expect(backdropPaint(), findsNothing);

    await tester.tap(find.text('Painted'));
    await _settle(tester);
    expect(backdropPaint(), findsOneWidget);
  });

  for (final width in [360.0, 1400.0]) {
    testWidgets('lays out without overflow at ${width.toInt()} dp', (
      tester,
    ) async {
      _useSize(tester, Size(width, 4200));
      await _pumpGallery(tester);

      expect(tester.takeException(), isNull);
    });
  }
}
