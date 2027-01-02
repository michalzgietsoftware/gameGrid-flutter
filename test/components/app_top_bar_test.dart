import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/app_logo.dart';
import 'package:game_grid/components/app_scaffold.dart';
import 'package:game_grid/components/app_top_bar.dart';
import 'package:game_grid/components/user_menu.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/router/app_router.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_file_download_service.dart';
import '../fakes/fake_invitation_accept_service.dart';
import '../fakes/fake_auth_service.dart';
import '../fakes/fake_league_service.dart';
import '../fakes/fake_team_service.dart';
import '../fakes/fake_match_service.dart';
import '../fakes/fake_schedule_service.dart';
import '../fakes/fake_match_live_service.dart';
import '../fakes/fake_preferences_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_router.dart';
import '../helpers/test_dependencies.dart';
import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_team_link_service.dart';
import '../fakes/fake_team_profile_service.dart';
import '../fakes/fake_team_roster_service.dart';
import '../fakes/fake_match_referee_service.dart';

const _email = 'player@example.com';
const _longEmail =
    'a.very.long.player.address.for.layout.checks@example-league.org';

/// Dependencies with [registerAccount] set. [signedIn] puts a user on the fake auth service.
/// Without a user the status is unknown, which the top bar shows like signed out.
AppDependencies _deps({
  bool signedIn = false,
  bool registerAccount = true,
  String email = _email,
}) {
  final auth = FakeAuthService();
  if (signedIn) auth.currentUser = AppUser(id: 'user-1', email: email);
  final session = SessionController(auth);
  session.start();
  return AppDependencies(
    teamProfiles: FakeTeamProfileService(),
    teamRoster: FakeTeamRosterService(),
    teamLinks: FakeTeamLinkService(),
    matchReferees: FakeMatchRefereeService(),
    preferences: FakePreferencesService(),
    accountRoles: signedInAccountRoles(FakeAccountRoleService()),
    flags: FeatureFlags(
      registerAccount: registerAccount,
      deleteLeague: true,
      lifecycle: true,
      detailPages: true,
    ),
    buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
    auth: auth,
    session: session,
    leagues: FakeLeagueService(),
    teams: FakeTeamService(),
    schedule: FakeScheduleService(),
    matchLive: FakeMatchLiveService(),
    matches: FakeMatchService(),
    fileDownload: FakeFileDownloadService(),
    invitations: FakeInvitationAcceptService(),
  );
}

/// A scaffold page with the top bar at `/page`, plus stub routes for the destinations.
Future<GoRouter> _pumpBar(
  WidgetTester tester,
  AppDependencies deps, {
  String? title,
  List<Widget> actions = const [],
  String? backPath,
  Locale locale = const Locale('en'),
}) {
  return pumpTestRouter(
    tester,
    deps: deps,
    location: '/page',
    locale: locale,
    routes: [
      GoRoute(
        path: '/page',
        builder: (context, state) => AppScaffold(
          title: title,
          actions: actions,
          backPath: backPath,
          body: const SizedBox(),
        ),
      ),
      labelledRoute('/', 'landing page'),
      labelledRoute('/login', 'login page'),
      labelledRoute('/register', 'register page'),
    ],
  );
}

/// The whole app router (every real route, no auth redirect) at [location].
Future<void> _pumpAppRouter(WidgetTester tester, String location) async {
  final router = createRouter();
  await tester.pumpWidget(
    Dependencies(
      dependencies: _deps(signedIn: true),
      child: MaterialApp.router(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  router.go(location);
  await tester.pumpAndSettle();
}

void setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  setUpAll(loadBundledRoboto);

  group('signed out', () {
    testWidgets('shows the logo, app name, Sign In and Sign Up', (
      tester,
    ) async {
      await _pumpBar(tester, _deps());

      expect(find.byType(AppLogo), findsOneWidget);
      expect(find.text('SMYLE-volley'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Sign Up'), findsOneWidget);
      expect(find.byType(UserMenu), findsNothing);
    });

    testWidgets('Sign In goes to /login and Sign Up to /register', (
      tester,
    ) async {
      final router = await _pumpBar(tester, _deps());

      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();
      expect(currentLocation(router), '/register');

      router.go('/page');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(currentLocation(router), '/login');
    });

    testWidgets('Sign Up is hidden when registration is off', (tester) async {
      await _pumpBar(tester, _deps(registerAccount: false));

      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Sign Up'), findsNothing);
    });

    testWidgets('the logo and app name link to the landing page', (
      tester,
    ) async {
      final router = await _pumpBar(tester, _deps());

      await tester.tap(find.text('SMYLE-volley'));
      await tester.pumpAndSettle();

      expect(currentLocation(router), '/');
    });
  });

  group('signed in', () {
    testWidgets('shows the user menu and no Sign In or Sign Up', (
      tester,
    ) async {
      await _pumpBar(tester, _deps(signedIn: true));

      expect(find.byType(UserMenu), findsOneWidget);
      expect(find.text(_email), findsOneWidget);
      expect(find.text('Sign In'), findsNothing);
      expect(find.text('Sign Up'), findsNothing);
    });

    testWidgets('a session change swaps the menu for the buttons', (
      tester,
    ) async {
      final deps = _deps(signedIn: true);
      await _pumpBar(tester, deps);
      expect(find.byType(UserMenu), findsOneWidget);

      (deps.auth as FakeAuthService).emit(AuthEvent.signedOut);
      await tester.pumpAndSettle();

      expect(find.byType(UserMenu), findsNothing);
      expect(find.text('Sign In'), findsOneWidget);
    });

    testWidgets('page actions sit before the user menu', (tester) async {
      await _pumpBar(
        tester,
        _deps(signedIn: true),
        title: 'Account information',
        actions: [
          IconButton(
            key: const Key('extra-action'),
            icon: const Icon(Icons.search),
            onPressed: () {},
          ),
        ],
      );

      expect(find.text('Account information'), findsNothing);
      expect(
        tester.getCenter(find.byKey(const Key('extra-action'))).dx,
        lessThan(tester.getCenter(find.byType(UserMenu)).dx),
      );
    });
  });

  group('back button overlay (not in the top bar)', () {
    testWidgets('absent without backPath', (tester) async {
      await _pumpBar(tester, _deps(), title: 'Dashboard');

      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.byTooltip('Back'), findsNothing);
    });

    testWidgets('the top bar has no leading back button, even with backPath', (
      tester,
    ) async {
      await _pumpBar(tester, _deps(), title: 'Dashboard', backPath: '/login');

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.arrow_back),
        ),
        findsNothing,
      );
      expect(find.byTooltip('Back'), findsOneWidget);
    });

    testWidgets('shown with backPath and goes to that path on tap', (
      tester,
    ) async {
      final router = await _pumpBar(
        tester,
        _deps(),
        title: 'Dashboard',
        backPath: '/login',
      );

      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(currentLocation(router), '/login');
    });

    testWidgets('keeps the 48 dp minimum tap target', (tester) async {
      await _pumpBar(tester, _deps(), backPath: '/login');

      final size = tester.getSize(
        find.ancestor(
          of: find.byIcon(Icons.arrow_back),
          matching: find.byType(IconButton),
        ),
      );
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });

    testWidgets('works without a title', (tester) async {
      await _pumpBar(tester, _deps(), backPath: '/login');

      expect(find.byTooltip('Back'), findsOneWidget);
    });
  });

  group('no back button in the top bar (owner rule)', () {
    /// Pushes [page] from a root route, so the pushed route can pop (Navigator.canPop is true).
    Future<void> pumpPushed(WidgetTester tester, Widget Function() page) async {
      await tester.pumpWidget(
        Dependencies(
          dependencies: _deps(signedIn: true),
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
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => page())),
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
    }

    void expectNoLeadingBack(WidgetTester tester) {
      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(
        Navigator.of(tester.element(find.byType(AppBar))).canPop(),
        isTrue,
        reason: 'the route must be pushed for this test to mean anything',
      );
      expect(bar.automaticallyImplyLeading, isFalse);
      expect(bar.leading, isNull);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(BackButton),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(BackButtonIcon),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.arrow_back),
        ),
        findsNothing,
      );
    }

    testWidgets('AppTopBar on a pushed route has no leading back', (
      tester,
    ) async {
      await pumpPushed(
        tester,
        () => Scaffold(appBar: const AppTopBar(), body: const SizedBox()),
      );

      expectNoLeadingBack(tester);
    });

    testWidgets('AppScaffold top bar on a pushed route has no leading back', (
      tester,
    ) async {
      await pumpPushed(
        tester,
        () => const AppScaffold(title: 'Dashboard', body: SizedBox()),
      );

      expectNoLeadingBack(tester);
    });

    testWidgets('AppScaffold with backPath on a pushed route: overlay only', (
      tester,
    ) async {
      await pumpPushed(
        tester,
        () => const AppScaffold(
          title: 'Dashboard',
          backPath: '/login',
          body: SizedBox(),
        ),
      );

      expectNoLeadingBack(tester);
      expect(find.byTooltip('Back'), findsOneWidget);
    });
  });

  group('brand only (S113)', () {
    testWidgets('the page title is not in the bar and no separator is drawn', (
      tester,
    ) async {
      await _pumpBar(tester, _deps(), title: 'Dashboard');

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Dashboard'),
        ),
        findsNothing,
      );
      expect(find.byKey(const Key('topBarSeparator')), findsNothing);
    });

    testWidgets('the bar has the same texts with and without a title', (
      tester,
    ) async {
      List<String?> barTexts() => [
        for (final text in tester.widgetList<Text>(
          find.descendant(of: find.byType(AppBar), matching: find.byType(Text)),
        ))
          text.data,
      ];

      await _pumpBar(tester, _deps());
      final loading = barTexts();
      await _pumpBar(tester, _deps(), title: 'Dashboard');
      final loaded = barTexts();

      expect(loaded, loading);
      expect(loaded, ['SMYLE-volley', 'Sign In', 'Sign Up']);
    });
  });

  group('where the top bar is absent', () {
    testWidgets('landing and 404 pages have none, other pages have one', (
      tester,
    ) async {
      for (final entry in {
        '/': false,
        '/policies/volleyref': false,
        '/dashboard': true,
      }.entries) {
        await _pumpAppRouter(tester, entry.key);

        expect(
          find.byType(AppTopBar),
          entry.value ? findsOneWidget : findsNothing,
          reason: entry.key,
        );
      }
    });
  });

  group('narrow widths (320 dp, bundled Roboto)', () {
    for (final locale in ['en', 'pl']) {
      testWidgets('signed in with a long email fits and is cut ($locale)', (
        tester,
      ) async {
        setSize(tester, const Size(320, 640));
        await _pumpBar(
          tester,
          _deps(signedIn: true, email: _longEmail),
          title: 'Account information',
          locale: Locale(locale),
        );

        expect(tester.takeException(), isNull);
        final label = tester.widget<Text>(
          find.descendant(
            of: find.byType(UserMenu),
            matching: find.text(_longEmail),
          ),
        );
        expect(label.overflow, TextOverflow.ellipsis);
      });

      testWidgets('signed out with both buttons and a title fits ($locale)', (
        tester,
      ) async {
        setSize(tester, const Size(320, 640));
        await _pumpBar(
          tester,
          _deps(),
          title: 'Account information',
          locale: Locale(locale),
        );

        expect(tester.takeException(), isNull);
      });

      testWidgets('back button, long title and both buttons fit ($locale)', (
        tester,
      ) async {
        setSize(tester, const Size(320, 640));
        await _pumpBar(
          tester,
          _deps(),
          title: 'Bardzo długa nazwa ligi siatkówki amatorskiej',
          backPath: '/login',
          locale: Locale(locale),
        );

        expect(tester.takeException(), isNull);
        expect(
          find.byTooltip(locale == 'pl' ? 'Wstecz' : 'Back'),
          findsOneWidget,
        );
      });
    }
  });
}
