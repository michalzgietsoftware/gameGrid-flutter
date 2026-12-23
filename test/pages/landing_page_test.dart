import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/app_top_bar.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/pages/landing_page.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_preferences_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_router.dart';
import '../helpers/test_dependencies.dart';

Future<GoRouter> _pumpLanding(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  bool registerAccount = true,
  bool deleted = false,
  ClientOrigin? client,
}) {
  return pumpTestRouter(
    tester,
    deps: fakeDependencies(
      preferences: FakePreferencesService(),
      flags: FeatureFlags(
        registerAccount: registerAccount,
        deleteLeague: true,
        lifecycle: true,
        detailPages: true,
      ),
      buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
    ),
    location: '/',
    locale: locale,
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) =>
            LandingPage(deleted: deleted, client: client),
      ),
      labelledRoute('/register', 'register page'),
      labelledRoute('/login', 'login page'),
    ],
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('shows title, tagline and both buttons, no top bar (EN)', (
    tester,
  ) async {
    await _pumpLanding(tester);

    expect(find.text('SMYLE-volley'), findsOneWidget);
    expect(
      find.text('The easiest way to manage your volleyball league.'),
      findsOneWidget,
    );
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.byType(AppTopBar), findsNothing);
  });

  testWidgets('shows the Polish labels in pl', (tester) async {
    await _pumpLanding(tester, locale: const Locale('pl'));

    expect(
      find.text('Najprostszy sposób na prowadzenie ligi siatkówki.'),
      findsOneWidget,
    );
    expect(find.text('Zacznij'), findsOneWidget);
    expect(find.text('Zaloguj'), findsOneWidget);
  });

  testWidgets('Get Started goes to /register', (tester) async {
    final router = await _pumpLanding(tester);

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(currentLocation(router), '/register');
  });

  testWidgets('Sign In goes to /login', (tester) async {
    final router = await _pumpLanding(tester);

    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(currentLocation(router), '/login');
  });

  testWidgets('Get Started is hidden when registration is off', (tester) async {
    await _pumpLanding(tester, registerAccount: false);

    expect(find.text('Get Started'), findsNothing);
    expect(find.text('Sign In'), findsOneWidget);
  });

  testWidgets('no overflow at 320 dp', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await _pumpLanding(tester, locale: const Locale('pl'));

    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the deletion message after a deletion (EN)', (
    tester,
  ) async {
    await _pumpLanding(tester, deleted: true);

    expect(find.text('Your account was deleted.'), findsOneWidget);
    expect(
      find.text(
        'You can close this page; VolleyRef signs you out the next time you open it.',
      ),
      findsNothing,
    );
  });

  testWidgets('adds the client note when the deletion came from VolleyRef', (
    tester,
  ) async {
    await _pumpLanding(tester, deleted: true, client: ClientOrigin.volleyref);

    expect(find.text('Your account was deleted.'), findsOneWidget);
    expect(
      find.text(
        'You can close this page; VolleyRef signs you out the next time you open it.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('no deletion message on a plain landing visit', (tester) async {
    await _pumpLanding(tester);

    expect(find.text('Your account was deleted.'), findsNothing);
  });
}
