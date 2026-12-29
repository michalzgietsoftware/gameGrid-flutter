import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/app_scaffold.dart';
import 'package:game_grid/components/app_top_bar.dart';
import 'package:game_grid/components/back_overlay_button.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/design/backdrop.dart';
import 'package:game_grid/design/backdrop_painter.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';

import '../fakes/fake_preferences_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/test_dependencies.dart';

const _bodyKey = Key('body');

Future<void> _pumpAt(
  WidgetTester tester,
  Size size, {
  bool flat = false,
  Brightness brightness = Brightness.light,
  bool showTopBar = true,
  String? title = 'Title',
  String? backPath,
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
          title: title,
          showTopBar: showTopBar,
          backPath: backPath,
          flat: flat,
          body: const SizedBox.expand(key: _bodyKey),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The backdrop's own painter. The footer's text button paints ink with CustomPaint too (S101),
/// so the backdrop is counted by its painter, not by every CustomPaint under it.
final _backdropPaints = find.descendant(
  of: find.byType(AppBackdrop),
  matching: find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is AppBackdropPainter,
  ),
);

void main() {
  setUpAll(loadBundledRoboto);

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
        expect(_backdropPaints, findsOneWidget);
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

      expect(_backdropPaints, findsNothing);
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

  testWidgets('the default is the top bar, and the title is not in it', (
    tester,
  ) async {
    await _pumpAt(tester, const Size(800, 800));

    expect(find.byType(AppTopBar), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Title')),
      findsNothing,
    );
  });

  testWidgets('title reaches the Title widget with the brand first (S113)', (
    tester,
  ) async {
    await _pumpAt(tester, const Size(800, 800));

    final title = tester.widget<Title>(
      find.descendant(
        of: find.byType(AppScaffold),
        matching: find.byType(Title),
      ),
    );
    expect(title.title, 'SMYLE-volley - Title');
  });

  testWidgets('without a title the Title widget has the plain brand', (
    tester,
  ) async {
    await _pumpAt(tester, const Size(800, 800), title: null);

    final title = tester.widget<Title>(
      find.descendant(
        of: find.byType(AppScaffold),
        matching: find.byType(Title),
      ),
    );
    expect(title.title, 'SMYLE-volley');
  });

  testWidgets('title is the screen reader label of the page (S113)', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pumpAt(tester, const Size(800, 800));

    expect(find.bySemanticsLabel('Title'), findsOneWidget);
    handle.dispose();
  });

  testWidgets(
    'showTopBar false without actions has no app bar, with the title in Title',
    (tester) async {
      await _pumpAt(tester, const Size(800, 800), showTopBar: false);

      expect(find.byType(AppTopBar), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Title'), findsNothing);
      expect(
        tester
            .widget<Title>(
              find.descendant(
                of: find.byType(AppScaffold),
                matching: find.byType(Title),
              ),
            )
            .title,
        'SMYLE-volley - Title',
      );
    },
  );

  testWidgets('showTopBar false without a title has no app bar', (
    tester,
  ) async {
    await _pumpAt(tester, const Size(800, 800), showTopBar: false, title: null);

    expect(find.byType(AppBar), findsNothing);
    expect(find.byKey(_bodyKey), findsOneWidget);
  });

  testWidgets('no app bar without a title or actions, even with backPath', (
    tester,
  ) async {
    await _pumpAt(
      tester,
      const Size(800, 800),
      showTopBar: false,
      title: null,
      backPath: '/x',
    );

    expect(find.byType(AppBar), findsNothing);
    expect(find.byTooltip('Back'), findsOneWidget);
  });

  testWidgets('plain app bar has no leading back button', (tester) async {
    await _pumpAt(
      tester,
      const Size(800, 800),
      showTopBar: false,
      backPath: '/x',
    );

    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.arrow_back),
      ),
      findsNothing,
    );
    expect(find.byTooltip('Back'), findsOneWidget);
  });

  group('plain app bar on a pushed route (owner rule)', () {
    testWidgets('showTopBar false has no leading back button', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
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
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AppScaffold(
                          title: 'Not found',
                          showTopBar: false,
                          actions: [SizedBox()],
                          body: SizedBox(),
                        ),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        Navigator.of(tester.element(find.byType(AppBar))).canPop(),
        isTrue,
      );
      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(bar.automaticallyImplyLeading, isFalse);
      expect(bar.leading, isNull);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byType(BackButtonIcon), findsNothing);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
    });
  });

  group('back button overlay', () {
    testWidgets('absent without backPath, with either app bar', (tester) async {
      await _pumpAt(tester, const Size(800, 800));
      expect(find.byType(BackOverlayButton), findsNothing);

      await _pumpAt(tester, const Size(800, 800), showTopBar: false);
      expect(find.byType(BackOverlayButton), findsNothing);
    });

    for (final showTopBar in [true, false]) {
      testWidgets(
        'shown in the side margin at the top with ${showTopBar ? 'top bar' : 'plain app bar'}',
        (tester) async {
          await _pumpAt(
            tester,
            const Size(800, 800),
            showTopBar: showTopBar,
            backPath: '/x',
          );

          // 800 dp: the column is the full width, so the body is clearance-shifted.
          final button = tester.getRect(find.byType(BackOverlayButton));
          final body = tester.getRect(find.byKey(_bodyKey));
          expect(button.left, backButtonInset);
          expect(button.top, body.top - backButtonClearance + backButtonInset);
          expect(button.width, backButtonExtent);
          expect(find.byTooltip('Back'), findsOneWidget);
        },
      );
    }

    // The body keeps its size and horizontal position; only a narrow viewport moves it down, past
    // the button. Wide viewports (body left edge past the button) get zero clearance.
    final clearanceAt = {
      const Size(320, 640): backButtonClearance,
      const Size(600, 800): backButtonClearance,
      const Size(800, 800): backButtonClearance,
      const Size(1400, 900): 0.0,
      const Size(1900, 1000): 0.0,
    };
    testWidgets(
      'body keeps its layout without the button where clearance is zero',
      (tester) async {
        for (final entry in clearanceAt.entries) {
          final size = entry.key;
          await _pumpAt(tester, size);
          final without = tester.getRect(find.byKey(_bodyKey));
          final footerWithout = tester.getRect(find.text('v0.1.2 · local'));

          await _pumpAt(tester, size, backPath: '/x');
          final withBack = tester.getRect(find.byKey(_bodyKey));
          final footerWith = tester.getRect(find.text('v0.1.2 · local'));
          final button = tester.getRect(find.byType(BackOverlayButton));

          final shift = entry.value;
          expect(withBack.left, without.left, reason: '$size');
          expect(withBack.width, without.width, reason: '$size');
          expect(withBack.top, without.top + shift, reason: '$size');
          expect(footerWith, footerWithout, reason: '$size');
          if (shift == 0) {
            expect(withBack, without, reason: '$size');
          } else {
            // Content starts below the button, so nothing intersects it.
            expect(
              withBack.top,
              greaterThanOrEqualTo(button.bottom),
              reason: '$size',
            );
            expect(button.overlaps(withBack), isFalse, reason: '$size');
          }
        }
      },
    );

    testWidgets('sits just left of the content column on a wide viewport', (
      tester,
    ) async {
      await _pumpAt(tester, const Size(1900, 1000), backPath: '/x');

      final button = tester.getRect(find.byType(BackOverlayButton));
      final body = tester.getRect(find.byKey(_bodyKey));
      expect(button.right, body.left - AppSpacing.xs);
      expect(button.width, backButtonExtent);
    });

    testWidgets('does not overflow at 320 dp with a long title', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        const Size(320, 640),
        title: 'Bardzo długa nazwa ligi siatkówki amatorskiej',
        backPath: '/x',
      );

      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Back'), findsOneWidget);
    });
  });
}
