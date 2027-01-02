import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/pages/auth/login_page.dart';
import 'package:game_grid/pages/league/league_detail_page.dart';
import 'package:game_grid/services/app_config.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_schedule_service.dart';
import '../../fakes/fake_match_live_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_supabase_helpers.dart';
import '../../helpers/pump_app.dart';
import '../../fakes/fake_file_download_service.dart';
import '../../fakes/fake_invitation_accept_service.dart';
import '../../helpers/test_dependencies.dart';
import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_team_link_service.dart';
import '../../fakes/fake_team_profile_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../fakes/fake_match_referee_service.dart';

const _config = AppConfig(
  supabaseUrl: 'http://127.0.0.1:54321',
  supabaseAnonKey: 'k',
  siteUrl: 'http://localhost:8080',
  envName: 'local',
);

/// [FakeAuthService] that can hold a sign-in open until the test completes [gate], and that signs
/// in the way the real service does: on success it sets the current user and emits signedIn.
class _LoginAuth extends FakeAuthService {
  Completer<Result<AppUser>>? gate;

  /// False withholds the signedIn event, so the test can emit it later.
  bool emitSignedIn = true;

  @override
  Future<Result<AppUser>> signIn(String email, String password) async {
    recorder.record('signIn', [email, password]);
    final result = gate == null ? signInResult : await gate!.future;
    if (result case Ok<AppUser>(:final value)) {
      currentUser = value;
      if (emitSignedIn) emit(AuthEvent.signedIn);
    }
    return result;
  }
}

/// Dependencies around [auth] (the session controller is built on it, not started).
AppDependencies _deps(_LoginAuth auth) => AppDependencies(
  teamProfiles: FakeTeamProfileService(),
  teamRoster: FakeTeamRosterService(),
  teamLinks: FakeTeamLinkService(),
  matchReferees: FakeMatchRefereeService(),
  preferences: FakePreferencesService(),
  accountRoles: signedInAccountRoles(FakeAccountRoleService()),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
  auth: auth,
  session: SessionController(auth),
  leagues: FakeLeagueService(),
  teams: FakeTeamService(),
  schedule: FakeScheduleService(),
  matchLive: FakeMatchLiveService(),
  matches: FakeMatchService(),
  fileDownload: FakeFileDownloadService(),
  invitations: FakeInvitationAcceptService(),
);

/// Mounts the whole app on [location] with a signed-out session (the redirect target of the test).
Future<void> _mountApp(
  WidgetTester tester,
  AppDependencies deps,
  String location,
) async {
  tester.binding.platformDispatcher.defaultRouteNameTestValue = location;
  addTearDown(
    () => tester.binding.platformDispatcher.defaultRouteNameTestValue = '/',
  );
  deps.session.start();
  (deps.auth as _LoginAuth).emit(AuthEvent.signedOut);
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
  await tester.pump();
  await tester.pump();
}

/// The location the router currently shows, including the query string.
String _location(WidgetTester tester) {
  final context = tester.element(find.byType(Navigator).first);
  return GoRouter.of(context).routeInformationProvider.value.uri.toString();
}

Future<void> _fill(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.byType(TextFormField).at(0), email);
  await tester.enterText(find.byType(TextFormField).at(1), password);
}

/// Counts location changes of the router (a navigation or a guard redirect). Removed at teardown.
int Function() _countNavigations(WidgetTester tester) {
  final provider = GoRouter.of(tester.element(find.byType(Navigator).first))
      .routeInformationProvider;
  var count = 0;
  void onChange() => count++;
  provider.addListener(onChange);
  addTearDown(() => provider.removeListener(onChange));
  return () => count;
}

String _enc(String value) => Uri.encodeComponent(value);

Finder _submitButton() => find.widgetWithText(FilledButton, 'Sign in');

void main() {
  late _LoginAuth auth;

  setUp(() {
    auth = _LoginAuth();
  });

  tearDown(() async {
    await auth.close();
  });

  testWidgets('renders the labels in English', (tester) async {
    await pumpApp(tester, const LoginPage(), deps: _deps(auth));

    expect(find.text('Sign in'), findsNWidgets(2));
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.text('No account? Sign up'), findsOneWidget);
  });

  testWidgets('renders the labels in Polish', (tester) async {
    await pumpApp(
      tester,
      const LoginPage(),
      deps: _deps(auth),
      locale: const Locale('pl'),
    );

    expect(find.text('Zaloguj się'), findsOneWidget);
    // The submit button and the top bar's Sign In button (S17).
    expect(find.text('Zaloguj'), findsNWidgets(2));
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Hasło'), findsOneWidget);
    expect(find.text('Nie pamiętasz hasła?'), findsOneWidget);
    expect(find.text('Nie masz konta? Zarejestruj się'), findsOneWidget);
  });

  testWidgets('shows the ?error= value in the banner as plain text', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const LoginPage(error: '<b>Link expired</b>'),
      deps: _deps(auth),
    );

    expect(find.text('<b>Link expired</b>'), findsOneWidget);
  });

  testWidgets('empty fields show the required messages and no call is made', (
    tester,
  ) async {
    await pumpApp(tester, const LoginPage(), deps: _deps(auth));

    await tester.tap(_submitButton());
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(auth.recorder.countOf('signIn'), 0);
  });

  testWidgets('an invalid email shows the format message', (tester) async {
    await pumpApp(tester, const LoginPage(), deps: _deps(auth));

    await _fill(tester, 'not-an-email', 'secret');
    await tester.tap(_submitButton());
    await tester.pump();

    expect(find.text('Invalid email format'), findsOneWidget);
    expect(auth.recorder.countOf('signIn'), 0);
  });

  testWidgets('a rejected login shows the invalid credentials banner', (
    tester,
  ) async {
    auth.signInResult = err(const Validation({}, 'Invalid login credentials'));
    await pumpApp(tester, const LoginPage(), deps: _deps(auth));

    await _fill(tester, 'player@example.com', 'wrong');
    await tester.tap(_submitButton());
    await tester.pumpAndSettle();

    expect(find.text('Invalid email or password'), findsOneWidget);
    expect(find.text('Invalid login credentials'), findsNothing);
  });

  testWidgets('the button is disabled with a spinner while signing in', (
    tester,
  ) async {
    final gate = Completer<Result<AppUser>>();
    auth.gate = gate;
    await pumpApp(tester, const LoginPage(), deps: _deps(auth));

    await _fill(tester, 'player@example.com', 'secret');
    await tester.tap(_submitButton());
    await tester.pump();

    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    gate.complete(err(const Network()));
    await tester.pumpAndSettle();

    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('Connection error. Check your internet connection.'),
      findsOneWidget,
    );
  });

  testWidgets('Enter in the password field submits', (tester) async {
    auth.signInResult = err(const Validation({}, null));
    await pumpApp(tester, const LoginPage(), deps: _deps(auth));

    await _fill(tester, 'player@example.com', 'secret');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(auth.recorder.countOf('signIn'), 1);
    expect(find.text('Invalid email or password'), findsOneWidget);
  });

  testWidgets('fields expose email and password autofill hints', (
    tester,
  ) async {
    await pumpApp(tester, const LoginPage(), deps: _deps(auth));

    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields[0].autofillHints, [AutofillHints.email]);
    expect(fields[1].autofillHints, [AutofillHints.password]);
    expect(fields[1].obscureText, isTrue);
  });

  group('success redirects', () {
    Future<String> signInFrom(WidgetTester tester, String location) async {
      await _mountApp(tester, _deps(auth), location);
      expect(find.byType(LoginPage), findsOneWidget);

      await _fill(tester, 'player@example.com', 'secret');
      await tester.tap(_submitButton());
      await tester.pumpAndSettle();
      return _location(tester);
    }

    testWidgets('an absolute external redirect lands on /dashboard', (
      tester,
    ) async {
      final location = await signInFrom(
        tester,
        '/login?redirect=${Uri.encodeComponent('https://evil.com')}',
      );

      expect(location, '/dashboard');
    });

    testWidgets('a protocol-relative redirect lands on /dashboard', (
      tester,
    ) async {
      final location = await signInFrom(
        tester,
        '/login?redirect=${Uri.encodeComponent('//evil.com')}',
      );

      expect(location, '/dashboard');
    });

    testWidgets('an in-app redirect lands on that path', (tester) async {
      final location = await signInFrom(
        tester,
        '/login?redirect=${Uri.encodeComponent('/leagues/x')}',
      );

      expect(location, '/leagues/x');
      expect(find.byType(LeagueDetailPage), findsOneWidget);
    });

    testWidgets('without a redirect the user lands on /dashboard', (
      tester,
    ) async {
      final location = await signInFrom(tester, '/login');

      expect(location, '/dashboard');
    });
  });

  group('session event arrives after the sign-in', () {
    testWidgets('waits for the signedIn event, then navigates once', (
      tester,
    ) async {
      auth.emitSignedIn = false;
      await _mountApp(
        tester,
        _deps(auth),
        '/login?redirect=${_enc('/leagues/x')}',
      );
      final navigations = _countNavigations(tester);

      await _fill(tester, 'player@example.com', 'secret');
      await tester.tap(_submitButton());
      await tester.pump();
      await tester.pump();

      expect(auth.recorder.countOf('signIn'), 1);
      expect(navigations(), 0);
      expect(_location(tester), '/login?redirect=${_enc('/leagues/x')}');
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );

      auth.emit(AuthEvent.signedIn);
      await tester.pump();
      await tester.pump();

      expect(navigations(), greaterThan(0));
      expect(_location(tester), '/leagues/x');
    });

    testWidgets('two submits before the event still navigate to the target', (
      tester,
    ) async {
      auth.emitSignedIn = false;
      await _mountApp(
        tester,
        _deps(auth),
        '/login?redirect=${_enc('/leagues/x')}',
      );

      await _fill(tester, 'player@example.com', 'secret');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(auth.recorder.countOf('signIn'), 1);

      auth.emit(AuthEvent.signedIn);
      await tester.pump();
      await tester.pump();
      auth.emit(AuthEvent.tokenRefreshed);
      await tester.pump();

      expect(_location(tester), '/leagues/x');
      expect(find.byType(LoginPage), findsNothing);
    });

    testWidgets('navigates after the 3 s fallback when no event arrives', (
      tester,
    ) async {
      auth.emitSignedIn = false;
      await _mountApp(
        tester,
        _deps(auth),
        '/login?redirect=${_enc('/leagues/x')}',
      );
      final navigations = _countNavigations(tester);

      await _fill(tester, 'player@example.com', 'secret');
      await tester.tap(_submitButton());
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(navigations(), 0);

      await tester.pump(const Duration(seconds: 2));

      expect(navigations(), greaterThan(0));
    });
  });
}
