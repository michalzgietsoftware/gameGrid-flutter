import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/components/loading_view.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/pages/auth/auth_callback_page.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_auth_service.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

const _user = AppUser(id: 'user-1', email: 'player@example.com');

/// Routes the callback page can navigate to. Each shows its path as text.
List<RouteBase> _routes() => [
  GoRoute(
    path: '/auth/callback',
    builder: (context, state) => AuthCallbackPage(uri: state.uri),
  ),
  labelledRoute('/login', 'login page'),
  labelledRoute('/dashboard', 'dashboard page'),
  labelledRoute('/update-password', 'update password page'),
];

void main() {
  late AppDependencies deps;
  late FakeAuthService auth;

  setUp(() {
    deps = testAppDependencies();
    auth = deps.auth as FakeAuthService;
  });

  tearDown(() async {
    await auth.close();
  });

  /// Pumps the callback at [location] until the first frame after the post-frame start.
  Future<GoRouter> mount(
    WidgetTester tester,
    String location, {
    Locale? locale,
  }) async {
    final router = await pumpTestRouter(
      tester,
      deps: deps,
      location: location,
      routes: _routes(),
      locale: locale ?? const Locale('en'),
    );
    await tester.pump();
    await tester.pump();
    // Lets the zero-length settle timer of a plain signedIn run.
    await tester.pump(const Duration(milliseconds: 1));
    return router;
  }

  /// Unmounts the page so a pending timeout is cancelled before the test ends.
  Future<void> unmount(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  testWidgets('shows the loading view while waiting for the session', (
    tester,
  ) async {
    await mount(tester, '/auth/callback?type=recovery');

    expect(find.byType(LoadingView), findsOneWidget);
    await unmount(tester);
  });

  testWidgets(
    'client=volleyref verification shows the return message and stays',
    (tester) async {
      auth.currentUser = _user;
      deps.session.start();

      final router = await mount(
        tester,
        '/auth/callback?client=volleyref&type=signup',
      );
      await tester.pump();

      expect(find.text('Your account is ready'), findsOneWidget);
      expect(find.text('Return to VolleyRef and sign in.'), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.path, '/auth/callback');
      expect(find.text('dashboard page'), findsNothing);
      expect(deps.session.status, SessionStatus.signedIn);
      await unmount(tester);
    },
  );

  testWidgets('client=volleyref return message is Polish in Polish', (
    tester,
  ) async {
    auth.currentUser = _user;
    deps.session.start();

    await mount(
      tester,
      '/auth/callback?client=volleyref&type=signup',
      locale: const Locale('pl'),
    );
    await tester.pump();

    expect(find.text('Konto jest gotowe'), findsOneWidget);
    expect(
      find.text('Wróć do aplikacji VolleyRef i zaloguj się.'),
      findsOneWidget,
    );
    await unmount(tester);
  });

  testWidgets(
    'an unknown client is ignored: verification goes to the dashboard',
    (tester) async {
      auth.currentUser = _user;
      deps.session.start();

      final router = await mount(
        tester,
        '/auth/callback?client=unknown&type=signup',
      );
      await tester.pump();

      expect(router.routeInformationProvider.value.uri.path, '/dashboard');
      expect(find.text('Return to VolleyRef and sign in.'), findsNothing);
    },
  );

  testWidgets(
    'client=volleyref recovery goes to update password with the client',
    (tester) async {
      auth.currentUser = _user;
      deps.session.start();

      final router = await mount(
        tester,
        '/auth/callback?client=volleyref&type=recovery',
      );
      await tester.pump();

      expect(
        router.routeInformationProvider.value.uri.path,
        '/update-password',
      );
      expect(
        router.routeInformationProvider.value.uri.queryParameters['client'],
        'volleyref',
      );
    },
  );

  testWidgets('error parameter goes to /login with the provider text', (
    tester,
  ) async {
    final router = await mount(
      tester,
      '/auth/callback?error=access_denied&error_description=Link+is+invalid',
    );
    await tester.pump();

    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(
      router.routeInformationProvider.value.uri.queryParameters['error'],
      'Link is invalid',
    );
    expect(find.text('login page'), findsOneWidget);
  });

  testWidgets('error in the fragment is handled the same way', (tester) async {
    final router = await mount(
      tester,
      '/auth/callback#error=access_denied&error_description=Expired',
    );
    await tester.pump();

    expect(
      router.routeInformationProvider.value.uri.queryParameters['error'],
      'Expired',
    );
  });

  testWidgets('type=recovery with a session goes to the update password page', (
    tester,
  ) async {
    auth.currentUser = _user;
    deps.session.start();

    final router = await mount(tester, '/auth/callback?type=recovery');
    await tester.pump();

    expect(currentLocation(router), '/update-password');
    expect(find.text('update password page'), findsOneWidget);
  });

  testWidgets(
    'type=recovery waits for the recovery event, then goes to update password',
    (tester) async {
      deps.session.start();
      final router = await mount(tester, '/auth/callback?type=recovery');
      expect(find.byType(LoadingView), findsOneWidget);

      auth
        ..currentUser = _user
        ..emit(AuthEvent.passwordRecovery);
      await tester.pump();
      await tester.pump();

      expect(currentLocation(router), '/update-password');
    },
  );

  testWidgets('signup with a session goes to the dashboard', (tester) async {
    deps.session.start();
    final router = await mount(tester, '/auth/callback?type=signup');

    auth
      ..currentUser = _user
      ..emit(AuthEvent.signedIn);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));

    expect(currentLocation(router), '/dashboard');
    expect(find.text('dashboard page'), findsOneWidget);
  });

  testWidgets(
    'no type but recoveryPending (stripped web URL) goes to update password',
    (tester) async {
      deps.session.start();
      final router = await mount(tester, '/auth/callback');

      auth
        ..currentUser = _user
        ..emit(AuthEvent.passwordRecovery);
      await tester.pump();
      await tester.pump();

      expect(currentLocation(router), '/update-password');
    },
  );

  testWidgets('stripped URL with a plain signedIn goes to the dashboard', (
    tester,
  ) async {
    auth.currentUser = _user;
    deps.session.start();
    final router = await mount(tester, '/auth/callback');

    expect(currentLocation(router), '/dashboard');
  });

  testWidgets(
    'replayed signedIn then passwordRecovery goes to update password',
    (tester) async {
      deps.session.start();
      final router = await mount(tester, '/auth/callback');

      auth
        ..currentUser = _user
        ..emit(AuthEvent.signedIn)
        ..emit(AuthEvent.passwordRecovery);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));

      expect(currentLocation(router), '/update-password');
    },
  );

  testWidgets('no session (signed out) goes to /login with the generic text', (
    tester,
  ) async {
    deps.session.start();
    final router = await mount(tester, '/auth/callback?type=recovery');

    auth.emit(AuthEvent.signedOut);
    await tester.pump();
    await tester.pump();

    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(
      router.routeInformationProvider.value.uri.queryParameters['error'],
      "This link is invalid or has expired. Try signing in, or request a new link.",
    );
  });

  testWidgets(
    'no session before the timeout goes to /login (Polish text in PL)',
    (tester) async {
      deps.session.start();
      final router = await mount(
        tester,
        '/auth/callback?type=recovery',
        locale: const Locale('pl'),
      );

      await tester.pump(const Duration(seconds: 10));
      await tester.pump();

      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(
        router.routeInformationProvider.value.uri.queryParameters['error'],
        'Ten link jest nieprawidłowy lub wygasł. Spróbuj się zalogować albo poproś o nowy link.',
      );
    },
  );

  testWidgets(
    'navigates once: a later session event does not move the user again',
    (tester) async {
      auth.currentUser = _user;
      deps.session.start();
      final router = await mount(tester, '/auth/callback?type=signup');
      expect(currentLocation(router), '/dashboard');

      auth.emit(AuthEvent.signedOut);
      await tester.pump();
      await tester.pump();

      expect(currentLocation(router), '/dashboard');
    },
  );

  testWidgets('unmounting before the timeout does not navigate or throw', (
    tester,
  ) async {
    deps.session.start();
    final router = await mount(tester, '/auth/callback?type=recovery');

    await unmount(tester);
    await tester.pump(const Duration(seconds: 15));

    expect(currentLocation(router), '/auth/callback?type=recovery');
  });
}
