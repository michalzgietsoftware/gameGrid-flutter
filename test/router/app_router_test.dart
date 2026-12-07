import 'package:flutter/material.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/locale_controller.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/pages/dev_gallery_page.dart';
import 'package:game_grid/pages/auth/auth_callback_page.dart';
import 'package:game_grid/pages/auth/login_page.dart';
import 'package:game_grid/pages/auth/register_page.dart';
import 'package:game_grid/pages/auth/reset_password_page.dart';
import 'package:game_grid/pages/auth/update_password_page.dart';
import 'package:game_grid/pages/landing_page.dart';
import 'package:game_grid/pages/not_found_page.dart';
import 'package:game_grid/pages/profile/profile_page.dart';
import 'package:game_grid/pages/placeholder_page.dart';
import 'package:game_grid/router/app_router.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_preferences_service.dart';
import '../helpers/test_dependencies.dart';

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

PlaceholderPage placeholderOf(WidgetTester tester) =>
    tester.widget<PlaceholderPage>(find.byType(PlaceholderPage));

void main() {
  group('route table', () {
    final cases = <String, String>{
      '/leagues/abc-123': Routes.league,
      '/matches/9f1c2d3e': Routes.match,
      '/policies/volleyref': Routes.policyVolleyref,
      '/policies/volleyref/pl': Routes.policyVolleyrefPl,
    };

    for (final entry in cases.entries) {
      testWidgets('${entry.key} shows the placeholder for ${entry.value}', (
        tester,
      ) async {
        await pumpRouter(tester, entry.key);

        expect(find.byType(PlaceholderPage), findsOneWidget);
        expect(placeholderOf(tester).routeName, entry.value);
        expect(find.byType(NotFoundPage), findsNothing);
      });
    }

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

    testWidgets('league page parses ?tab= and defaults to teams', (
      tester,
    ) async {
      await pumpRouter(tester, '/leagues/abc?tab=schedule');
      expect(placeholderOf(tester).note, 'schedule');

      await pumpRouter(tester, '/leagues/abc?tab=standings');
      expect(placeholderOf(tester).note, 'standings');

      await pumpRouter(tester, '/leagues/abc');
      expect(placeholderOf(tester).note, 'teams');

      await pumpRouter(tester, '/leagues/abc?tab=bogus');
      expect(placeholderOf(tester).note, 'teams');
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

  group('not found', () {
    testWidgets('unknown path shows NotFoundPage', (tester) async {
      await pumpRouter(tester, '/no/such/page');

      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(find.byType(PlaceholderPage), findsNothing);
    });

    testWidgets('404 link goes back to the landing page', (tester) async {
      await pumpRouter(tester, '/no/such/page');
      await tester.tap(find.byType(TextButton));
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
