import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/pages/auth/login_page.dart';
import 'package:game_grid/pages/auth/register_page.dart';
import 'package:game_grid/pages/placeholder_page.dart';
import 'package:game_grid/components/user_menu.dart';
import 'package:game_grid/pages/landing_page.dart';
import 'package:game_grid/pages/splash_page.dart';
import 'package:game_grid/services/app_config.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_preferences_service.dart';
import '../helpers/test_dependencies.dart';

const _config = AppConfig(
  supabaseUrl: 'http://127.0.0.1:54321',
  supabaseAnonKey: 'k',
  siteUrl: 'http://localhost:8080',
  envName: 'local',
);

const _user = AppUser(id: 'user-1', email: 'player@example.com');

/// Mounts the whole app (router, guard and placeholders) on [location] with the fake session.
Future<void> _mount(
  WidgetTester tester,
  AppDependencies deps,
  String location,
) async {
  tester.binding.platformDispatcher.defaultRouteNameTestValue = location;
  addTearDown(
    () => tester.binding.platformDispatcher.defaultRouteNameTestValue = '/',
  );
  await tester.pumpWidget(
    Dependencies(
      dependencies: deps,
      child: GameGridApp(
        config: _config,
        session: deps.session,
        flags: deps.flags,
      ),
    ),
  );
  await _settle(tester);
}

/// Pumps until pending session events are applied. Not `pumpAndSettle`: the splash spinner never
/// settles.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// The location the router currently shows, including the query string.
String _location(WidgetTester tester) {
  final context = tester.element(find.byType(Navigator).first);
  return GoRouter.of(context).routeInformationProvider.value.uri.toString();
}

FakeAuthService _auth(AppDependencies deps) => deps.auth as FakeAuthService;

void main() {
  testWidgets('unknown status shows the splash page', (tester) async {
    final deps = testAppDependencies();
    await _mount(tester, deps, '/dashboard');

    expect(find.byType(SplashPage), findsOneWidget);
    expect(find.byType(PlaceholderPage), findsNothing);
    expect(_location(tester), '/splash?redirect=%2Fdashboard');
  });

  testWidgets('signed-out visit to /dashboard lands on login with redirect', (
    tester,
  ) async {
    final deps = testAppDependencies();
    deps.session.start();
    _auth(deps).emit(AuthEvent.signedOut);
    await _mount(tester, deps, '/dashboard');

    expect(find.byType(SplashPage), findsNothing);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(_location(tester), '/login?redirect=%2Fdashboard');
  });

  testWidgets('signed-in visit to /login ends on /dashboard', (tester) async {
    final deps = testAppDependencies();
    _auth(deps).currentUser = _user;
    deps.session.start();
    await _mount(tester, deps, '/login');

    expect(find.byType(DashboardPage), findsOneWidget);
    expect(_location(tester), '/dashboard');
  });

  testWidgets('signed-out visit to /login while unknown stays on login', (
    tester,
  ) async {
    final deps = testAppDependencies();
    await _mount(tester, deps, '/login?redirect=%2Fdashboard');
    expect(find.byType(SplashPage), findsOneWidget);

    deps.session.start();
    _auth(deps).emit(AuthEvent.signedOut);
    await _settle(tester);

    expect(find.byType(SplashPage), findsNothing);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(_location(tester), '/login?redirect=%2Fdashboard');
  });

  testWidgets('signed-in visit to /login while unknown ends on /dashboard', (
    tester,
  ) async {
    final deps = testAppDependencies();
    _auth(deps).currentUser = _user;
    await _mount(tester, deps, '/login');
    expect(find.byType(SplashPage), findsOneWidget);

    deps.session.start();
    await _settle(tester);

    expect(find.byType(SplashPage), findsNothing);
    expect(_location(tester), '/dashboard');
  });

  testWidgets('a session change re-evaluates the current location', (
    tester,
  ) async {
    final deps = testAppDependencies();
    deps.session.start();
    _auth(deps).emit(AuthEvent.signedOut);
    await _mount(tester, deps, '/login');
    expect(_location(tester), '/login');

    _auth(deps)
      ..currentUser = _user
      ..emit(AuthEvent.signedIn);
    await _settle(tester);

    expect(_location(tester), '/dashboard');
  });

  group('register flag (auth.registerAccount)', () {
    AppDependencies depsWithRegister({required bool registerAccount}) =>
        fakeDependencies(
          preferences: FakePreferencesService(),
          flags: FeatureFlags(
            registerAccount: registerAccount,
            deleteLeague: true,
            lifecycle: true,
            detailPages: true,
          ),
          buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
        );

    testWidgets('flag off: signed-out /register goes to /', (tester) async {
      final deps = depsWithRegister(registerAccount: false);
      deps.session.start();
      _auth(deps).emit(AuthEvent.signedOut);
      await _mount(tester, deps, '/register');

      expect(find.byType(RegisterPage), findsNothing);
      expect(find.byType(LandingPage), findsOneWidget);
      expect(_location(tester), '/');
    });

    testWidgets('flag on: signed-out /register shows the register page', (
      tester,
    ) async {
      final deps = depsWithRegister(registerAccount: true);
      deps.session.start();
      _auth(deps).emit(AuthEvent.signedOut);
      await _mount(tester, deps, '/register');

      expect(find.byType(RegisterPage), findsOneWidget);
      expect(_location(tester), '/register');
    });
  });

  group('logout from a protected page (S17)', () {
    for (final location in ['/profile', '/dashboard']) {
      testWidgets('$location: Logout ends on / and never on /login', (
        tester,
      ) async {
        final deps = testAppDependencies();
        _auth(deps).currentUser = _user;
        deps.session.start();
        await _mount(tester, deps, location);
        expect(find.byType(UserMenu), findsOneWidget);

        await tester.tap(find.byType(UserMenu));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Logout'));
        await tester.pumpAndSettle();

        expect(_auth(deps).recorder.countOf('signOut'), 1);
        expect(_location(tester), '/');
        expect(find.byType(LandingPage), findsOneWidget);
        expect(find.byType(LoginPage), findsNothing);
      });
    }
  });
}
