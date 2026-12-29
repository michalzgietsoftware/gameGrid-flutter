import 'package:flutter/material.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/locale_controller.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/pages/admin/admin_page.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/pages/dev_gallery_page.dart';
import 'package:game_grid/pages/auth/auth_callback_page.dart';
import 'package:game_grid/pages/auth/login_page.dart';
import 'package:game_grid/pages/auth/register_page.dart';
import 'package:game_grid/pages/auth/reset_password_page.dart';
import 'package:game_grid/pages/auth/update_password_page.dart';
import 'package:game_grid/pages/landing_page.dart';
import 'package:game_grid/pages/league/league_detail_page.dart';
import 'package:game_grid/pages/match/match_page.dart';
import 'package:game_grid/pages/public/public_league_page.dart';
import 'package:game_grid/pages/league/standings_tab.dart';
import 'package:game_grid/pages/league/schedule_tab.dart';
import 'package:game_grid/pages/league/teams_tab.dart';
import 'package:game_grid/pages/not_found_page.dart';
import 'package:game_grid/pages/profile/profile_page.dart';
import 'package:game_grid/pages/placeholder_page.dart';
import 'package:game_grid/pages/policy/policy_redirect_page.dart';
import 'package:game_grid/router/app_router.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_preferences_service.dart';
import '../helpers/test_dependencies.dart';
import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_league_service.dart';

Future<GoRouter> pumpRouter(WidgetTester tester, String location) async {
  final router = createRouter();
  await tester.pumpWidget(
    Dependencies(
      dependencies: testAppDependencies(),
      child: MaterialApp.router(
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
  return router;
}

void main() {
  group('route table', () {
    // The policy pages are static files served before the app (S67). The Flutter routes only
    // redirect the dev web server (PolicyRedirectPage, web only); off the web they show the 404 page.
    for (final location in [
      '/policies/volleyref',
      '/policies/volleyref/',
      '/policies/volleyref/pl',
      '/policies/volleyref/pl/',
      '/policies/gamegrid',
      '/policies/gamegrid/',
      '/policies/gamegrid/pl',
      '/policies/gamegrid/pl/',
    ]) {
      testWidgets(
        '$location shows the policy redirect route, 404 off the web',
        (tester) async {
          await pumpRouter(tester, location);

          expect(find.byType(PolicyRedirectPage), findsOneWidget);
          expect(find.byType(NotFoundPage), findsOneWidget);
          expect(find.byType(PlaceholderPage), findsNothing);
        },
      );
    }

    testWidgets('/policies/other has no route (404 page)', (tester) async {
      await pumpRouter(tester, '/policies/other');

      expect(find.byType(PolicyRedirectPage), findsNothing);
      expect(find.byType(NotFoundPage), findsOneWidget);
    });

    testWidgets('/matches/:matchId shows MatchPage (unknown id: 404 page)', (
      tester,
    ) async {
      await pumpRouter(tester, Routes.matchPath('9f1c2d3e'));

      expect(find.byType(MatchPage), findsOneWidget);
      expect(find.byType(PlaceholderPage), findsNothing);
      expect(find.byType(NotFoundPage), findsOneWidget);
    });

    test('matchPath encodes the id for the match route', () {
      expect(Routes.matchPath('abc-123'), '/matches/abc-123');
      expect(Routes.matchPath('a b/c'), '/matches/a%20b%2Fc');
    });

    testWidgets('/public/leagues/:leagueId shows PublicLeaguePage (S45)', (
      tester,
    ) async {
      // The default fake has no league: the public page answers NotFound (the 404 page).
      await pumpRouter(tester, Routes.publicLeaguePath('9f1c2d3e'));

      expect(find.byType(PublicLeaguePage), findsOneWidget);
      expect(find.byType(PlaceholderPage), findsNothing);
      expect(find.byType(NotFoundPage), findsOneWidget);
    });

    test('publicLeaguePath encodes the id for the public league route', () {
      expect(Routes.publicLeaguePath('abc-123'), '/public/leagues/abc-123');
      expect(Routes.publicLeaguePath('a b/c'), '/public/leagues/a%20b%2Fc');
    });

    test('leaguePath encodes the id for the league route', () {
      expect(Routes.leaguePath('abc-123'), '/leagues/abc-123');
      expect(Routes.leaguePath('a b/c'), '/leagues/a%20b%2Fc');
    });

    testWidgets('login path shows the login page', (tester) async {
      await pumpRouter(tester, Routes.login);

      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(NotFoundPage), findsNothing);
    });

    testWidgets('dashboard path shows the dashboard page (S19)', (
      tester,
    ) async {
      await pumpRouter(tester, Routes.dashboard);

      expect(find.byType(DashboardPage), findsOneWidget);
      expect(find.byType(PlaceholderPage), findsNothing);
    });

    testWidgets('profile path shows the profile page', (tester) async {
      await pumpRouter(tester, Routes.profile);

      expect(find.byType(ProfilePage), findsOneWidget);
      expect(find.byType(PlaceholderPage), findsNothing);
      expect(find.byType(NotFoundPage), findsNothing);
    });

    testWidgets('register path shows the register page', (tester) async {
      await pumpRouter(tester, Routes.register);

      expect(find.byType(RegisterPage), findsOneWidget);
      expect(find.byType(PlaceholderPage), findsNothing);
      expect(find.byType(NotFoundPage), findsNothing);
    });

    testWidgets('reset-password path shows the reset password page', (
      tester,
    ) async {
      await pumpRouter(tester, Routes.resetPassword);

      expect(find.byType(ResetPasswordPage), findsOneWidget);
      expect(find.byType(PlaceholderPage), findsNothing);
      expect(find.byType(NotFoundPage), findsNothing);
    });

    testWidgets('update-password path shows the update password page', (
      tester,
    ) async {
      await pumpRouter(tester, Routes.updatePassword);

      expect(find.byType(UpdatePasswordPage), findsOneWidget);
      expect(find.byType(PlaceholderPage), findsNothing);
      expect(find.byType(NotFoundPage), findsNothing);
    });

    testWidgets('auth callback path shows the callback page', (tester) async {
      final router = createRouter();
      await tester.pumpWidget(
        Dependencies(
          dependencies: testAppDependencies(),
          child: MaterialApp.router(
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
      router.go('/auth/callback?type=recovery');
      await tester.pump();

      expect(find.byType(AuthCallbackPage), findsOneWidget);
      expect(find.byType(NotFoundPage), findsNothing);

      // Unmount before the 10 s timeout so no timer is left pending.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('landing path shows the landing page', (tester) async {
      await pumpRouter(tester, Routes.landing);

      expect(find.byType(LandingPage), findsOneWidget);
      expect(find.byType(NotFoundPage), findsNothing);
    });

    testWidgets('league path shows the league page (S21)', (tester) async {
      await pumpRouter(tester, '/leagues/abc-123');

      expect(find.byType(LeagueDetailPage), findsOneWidget);
      expect(find.byType(PlaceholderPage), findsNothing);
      expect(find.byType(NotFoundPage), findsNothing);
    });

    testWidgets('league page selects the tab from ?tab= (default teams)', (
      tester,
    ) async {
      final leagues = FakeLeagueService(
        leagues: [
          League(
            id: 'abc',
            userId: 'user-1',
            name: 'Cup',
            seasonName: '2027',
            status: LeagueStatus.planned,
            startDate: DateTime.utc(2027, 3, 1, 12),
            isPublic: false,
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
            version: 1,
          ),
        ],
      );
      Future<void> pumpLeague(String location) async {
        final router = createRouter();
        await tester.pumpWidget(
          Dependencies(
            dependencies: testAppDependencies(leagues: leagues),
            child: MaterialApp.router(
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

      Finder onStage<T extends Widget>() => find.byType(T, skipOffstage: true);

      await pumpLeague('/leagues/abc?tab=schedule');
      expect(onStage<ScheduleTab>(), findsOneWidget);

      await pumpLeague('/leagues/abc?tab=standings');
      expect(onStage<StandingsTab>(), findsOneWidget);

      await pumpLeague('/leagues/abc');
      expect(onStage<TeamsTab>(), findsOneWidget);

      await pumpLeague('/leagues/abc?tab=bogus');
      expect(onStage<TeamsTab>(), findsOneWidget);
    });
  });

  group('dev gallery (S79)', () {
    Future<void> pumpWith(
      WidgetTester tester,
      String location, {
      required bool enableDevGallery,
    }) async {
      final router = createRouter(
        enableDevGallery: enableDevGallery,
        localeController: LocaleController(FakePreferencesService()),
      );
      await tester.pumpWidget(
        Dependencies(
          dependencies: testAppDependencies(),
          child: MaterialApp.router(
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
      await tester.pump();
      await tester.pump();
    }

    testWidgets('is absent by default: /dev/gallery is a 404', (tester) async {
      await pumpWith(tester, Routes.devGallery, enableDevGallery: false);

      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(find.byType(DevGalleryPage), findsNothing);
    });

    testWidgets('is present when enableDevGallery is true', (tester) async {
      await pumpWith(tester, Routes.devGallery, enableDevGallery: true);

      expect(find.byType(DevGalleryPage), findsOneWidget);
      expect(find.byType(NotFoundPage), findsNothing);
    });

    test('enabling it without a LocaleController fails fast', () {
      expect(() => createRouter(enableDevGallery: true), throwsAssertionError);
    });
  });

  group('admin panel (S143)', () {
    Future<void> pumpAdmin(WidgetTester tester, Set<AccountRole> roles) async {
      final router = createRouter();
      await tester.pumpWidget(
        Dependencies(
          dependencies: testAppDependencies(
            accountRoles: FakeAccountRoleService(roles: roles),
          ),
          child: MaterialApp.router(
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
      router.go(Routes.admin);
      await tester.pumpAndSettle();
    }

    testWidgets('/admin without platform_admin shows the not-found view', (
      tester,
    ) async {
      await pumpAdmin(tester, {AccountRole.organizer, AccountRole.referee});

      expect(find.byType(AdminPage), findsOneWidget);
      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
    });

    testWidgets('/admin with platform_admin shows the panel', (tester) async {
      await pumpAdmin(tester, {AccountRole.platformAdmin});

      expect(find.byType(NotFoundPage), findsNothing);
      expect(find.byType(TabBar), findsOneWidget);
    });
  });

  group('not found', () {
    testWidgets('unknown path shows NotFoundPage', (tester) async {
      await pumpRouter(tester, '/no/such/page');

      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(find.byType(PlaceholderPage), findsNothing);
    });

    testWidgets('404 link goes back to the landing page', (tester) async {
      await pumpRouter(tester, '/no/such/page');
      await tester.tap(find.widgetWithText(TextButton, 'Go to home page'));
      await tester.pumpAndSettle();

      expect(find.byType(LandingPage), findsOneWidget);
    });
  });

  group('LeagueTab.fromQuery', () {
    test('maps known names and falls back to teams', () {
      expect(LeagueTab.fromQuery('teams'), LeagueTab.teams);
      expect(LeagueTab.fromQuery('schedule'), LeagueTab.schedule);
      expect(LeagueTab.fromQuery('standings'), LeagueTab.standings);
      expect(LeagueTab.fromQuery(null), LeagueTab.teams);
      expect(LeagueTab.fromQuery('Schedule'), LeagueTab.teams);
    });
  });
}
