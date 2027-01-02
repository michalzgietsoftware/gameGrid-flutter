import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/locale_controller.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/pages/auth/login_page.dart';
import 'package:game_grid/pages/profile/account_section.dart';
import 'package:game_grid/pages/profile/profile_page.dart';
import 'package:game_grid/router/app_router.dart';
import 'package:game_grid/router/auth_guard.dart';
import 'package:game_grid/router/routes.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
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

const _user = AppUser(id: 'user-1', email: 'player@example.com');

/// Like the real service: a successful change signs the user out.
class _SigningOutAuth extends FakeAuthService {
  @override
  Future<Result<void>> changePassword(
    String oldPassword,
    String newPassword,
  ) async {
    recorder.record('changePassword', [oldPassword, newPassword]);
    if (changePasswordResult is Err) return changePasswordResult;
    currentUser = null;
    emit(AuthEvent.signedOut);
    return changePasswordResult;
  }
}

AppDependencies _dependencies(
  FakeAuthService auth, {
  FakeAccountRoleService? roles,
}) => AppDependencies(
  teamProfiles: FakeTeamProfileService(),
  teamRoster: FakeTeamRosterService(),
  teamLinks: FakeTeamLinkService(),
  matchReferees: FakeMatchRefereeService(),
  preferences: FakePreferencesService(),
  accountRoles: signedInAccountRoles(roles ?? FakeAccountRoleService()),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.2.0', envName: 'local'),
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

void main() {
  late FakeAuthService auth;
  late AppDependencies deps;

  setUp(() {
    auth = FakeAuthService()..currentUser = _user;
    deps = _dependencies(auth);
    deps.session.start();
  });

  tearDown(() async {
    await auth.close();
  });

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  /// Pumps the page with a language choice wired, unless [withLanguage] is false.
  Future<void> pumpPage(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    LocaleController? localeController,
    bool withLanguage = true,
  }) => pumpApp(
    tester,
    ProfilePage(
      localeController: withLanguage
          ? localeController ?? LocaleController(FakePreferencesService())
          : null,
    ),
    deps: deps,
    locale: locale,
  );

  Finder submitButton(String label) => find.widgetWithText(FilledButton, label);

  Finder fieldAt(int index) => find.byType(TextFormField).at(index);

  String fieldText(WidgetTester tester, int index) => tester
      .widget<TextField>(find.byType(TextField).at(index))
      .controller!
      .text;

  Future<void> fill(
    WidgetTester tester, {
    required String current,
    String password = 'new-secret-1',
    String? confirm,
  }) async {
    await tester.enterText(fieldAt(0), current);
    await tester.enterText(fieldAt(1), password);
    await tester.enterText(fieldAt(2), confirm ?? password);
  }

  testWidgets('renders both sections in English', (tester) async {
    await pumpPage(tester);

    expect(find.text('Account information'), findsOneWidget);
    expect(find.text('Change password'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('User ID'), findsNothing);
    expect(submitButton('Update password'), findsOneWidget);
  });

  testWidgets('renders both sections in Polish', (tester) async {
    await pumpPage(tester, locale: const Locale('pl'));

    expect(find.text('Informacje o koncie'), findsOneWidget);
    expect(find.text('ID użytkownika'), findsNothing);
    expect(find.text('Zmień hasło'), findsWidgets);
    expect(find.text('Obecne hasło'), findsOneWidget);
    expect(submitButton('Zmień hasło'), findsOneWidget);
  });

  testWidgets('shows the email, no user id, and a red Delete account under '
      'Danger zone at the end (S168)', (tester) async {
    await pumpPage(tester);

    expect(
      find.descendant(
        of: find.byType(AccountSection),
        matching: find.text('player@example.com'),
      ),
      findsOneWidget,
    );
    expect(find.text('user-1'), findsNothing);
    expect(find.text('User ID'), findsNothing);

    final heading = find.text('Danger zone');
    final button = find.widgetWithText(TextButton, 'Delete account');
    expect(heading, findsOneWidget);
    expect(button, findsOneWidget);
    expect(
      tester.getTopLeft(button).dy,
      greaterThan(tester.getBottomLeft(heading).dy),
    );
    final style = tester.widget<TextButton>(button).style!;
    final context = tester.element(button);
    expect(
      style.foregroundColor!.resolve({}),
      Theme.of(context).colorScheme.error,
    );
  });

  testWidgets('with a held referee role Delete account is the lowest widget '
      'of the account section, below the email (S168)', (tester) async {
    setSize(tester, const Size(800, 1200));
    deps = _dependencies(
      auth,
      roles: FakeAccountRoleService(roles: {AccountRole.referee}),
    );
    deps.session.start();
    await pumpPage(tester);
    await tester.pumpAndSettle();

    final withdraw = find.widgetWithText(
      OutlinedButton,
      'Withdraw referee role',
    );
    final heading = find.text('Danger zone');
    final button = find.widgetWithText(TextButton, 'Delete account');
    expect(withdraw, findsOneWidget);
    expect(
      tester.getTopLeft(heading).dy,
      greaterThan(
        tester
            .getBottomLeft(
              find.descendant(
                of: find.byType(AccountSection),
                matching: find.text('player@example.com'),
              ),
            )
            .dy,
      ),
    );
    expect(
      tester.getTopLeft(heading).dy,
      greaterThan(tester.getBottomLeft(withdraw).dy),
    );
    expect(
      tester.getBottomLeft(button).dy,
      greaterThan(tester.getBottomLeft(withdraw).dy),
    );
  });

  testWidgets('Danger zone is Polish in Polish (S168)', (tester) async {
    await pumpPage(tester, locale: const Locale('pl'));

    expect(find.text('Strefa zagrożenia'), findsOneWidget);
  });

  testWidgets('both sections render without overflow on a phone', (
    tester,
  ) async {
    setSize(tester, const Size(320, 640));
    await pumpPage(tester, locale: const Locale('pl'));

    expect(tester.takeException(), isNull);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(TextFormField), findsNWidgets(3));
  });

  testWidgets('wide screens show a side navigation rail', (tester) async {
    setSize(tester, const Size(1000, 800));
    await pumpPage(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AccountSection),
        matching: find.text('player@example.com'),
      ),
      findsOneWidget,
    );
  });

  for (final locale in const [Locale('en'), Locale('pl')]) {
    testWidgets(
      'wide rail keeps one width for every section in ${locale.languageCode}',
      (tester) async {
        setSize(tester, const Size(1000, 800));
        await pumpPage(tester, locale: locale);
        final l10n = lookupAppLocalizations(locale);
        final rail = find.byType(NavigationRail);
        final labels = [
          l10n.profileAccountInfo,
          l10n.profileChangePassword,
          l10n.commonLanguage,
        ];

        final widths = <double>[];
        for (final label in labels) {
          await tester.tap(
            find.descendant(of: rail, matching: find.text(label)),
          );
          await tester.pumpAndSettle();
          widths.add(tester.getSize(rail).width);
        }

        expect(tester.takeException(), isNull);
        expect(widths.toSet(), hasLength(1));
        expect(widths.first, greaterThan(0));
      },
    );
  }

  for (final locale in const [Locale('en'), Locale('pl')]) {
    testWidgets(
      'wide rail keeps its width at text scale 2 (${locale.languageCode})',
      (tester) async {
        setSize(tester, const Size(1000, 800));
        final l10n = lookupAppLocalizations(locale);
        final labels = [
          l10n.profileAccountInfo,
          l10n.profileChangePassword,
          l10n.commonLanguage,
        ];

        // Measures the rail width in every section at the current text scale.
        Future<List<double>> railWidths() async {
          await pumpPage(tester, locale: locale);
          final rail = find.byType(NavigationRail);
          final widths = <double>[];
          for (final label in labels) {
            await tester.tap(
              find.descendant(of: rail, matching: find.text(label)),
            );
            await tester.pumpAndSettle();
            widths.add(tester.getSize(rail).width);
          }
          return widths;
        }

        final normal = await railWidths();
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final scaled = await railWidths();

        expect(tester.takeException(), isNull);
        expect(scaled.toSet(), hasLength(1));
        expect(scaled, normal);
      },
    );
  }

  testWidgets('wide rail is a surface card without outline or divider (S168)', (
    tester,
  ) async {
    setSize(tester, const Size(1000, 800));
    await pumpPage(tester);

    expect(find.byType(VerticalDivider), findsNothing);
    final rail = find.byType(NavigationRail);
    final card = find.ancestor(
      of: rail,
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color != null,
      ),
    );
    expect(card, findsOneWidget);
    final decoration =
        tester.widget<DecoratedBox>(card).decoration as BoxDecoration;
    expect(decoration.border, isNull);
    expect(decoration.borderRadius, BorderRadius.circular(AppRadius.md));
    final context = tester.element(rail);
    expect(decoration.color, AppColors.surface(context));

    // The card ends after its last destination: shorter than the page.
    // The viewport is 800 dp high; the Row below the heading is about 650 dp.
    expect(tester.getSize(card).height, lessThan(500));
    final lastLabel = tester
        .getBottomLeft(
          find.descendant(of: rail, matching: find.text('Language')),
        )
        .dy;
    expect(tester.getBottomLeft(card).dy - lastLabel, lessThan(40));
    expect(tester.getSize(card).height, greaterThan(0));

    // The content starts AppSpacing.lg to the right of the card.
    final content = tester.getTopLeft(find.text('Account information').last).dx;
    expect(
      content,
      greaterThanOrEqualTo(tester.getTopRight(card).dx + AppSpacing.lg),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide rail switches the visible section', (tester) async {
    setSize(tester, const Size(1000, 800));
    await pumpPage(tester);

    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.text('Change password').first);
    await tester.pumpAndSettle();

    expect(find.byType(TextFormField), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('wrong current password flags the field and clears it', (
    tester,
  ) async {
    auth.changePasswordResult = err(
      const Validation({'oldPassword': 'invalid'}, null),
    );
    await pumpPage(tester);

    await fill(tester, current: 'wrong-secret');
    await tester.ensureVisible(submitButton('Update password'));
    await tester.tap(submitButton('Update password'));
    await tester.pumpAndSettle();

    expect(find.text('Current password is incorrect'), findsOneWidget);
    expect(fieldText(tester, 0), isEmpty);
    expect(fieldText(tester, 1), 'new-secret-1');
  });

  testWidgets('empty fields show the required messages and make no call', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.ensureVisible(submitButton('Update password'));
    await tester.tap(submitButton('Update password'));
    await tester.pump();

    expect(find.text('Current password is required'), findsOneWidget);
    expect(find.text('New password is required'), findsOneWidget);
    expect(find.text('Confirm password is required'), findsOneWidget);
    expect(auth.recorder.countOf('changePassword'), 0);
  });

  testWidgets('Enter in the confirm field submits', (tester) async {
    await pumpPage(tester);

    await fill(tester, current: 'old-secret', confirm: 'other-secret');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(auth.recorder.countOf('changePassword'), 0);
  });

  testWidgets('a network failure shows the network banner', (tester) async {
    auth.changePasswordResult = err(const Network());
    await pumpPage(tester);

    await fill(tester, current: 'old-secret');
    await tester.ensureVisible(submitButton('Update password'));
    await tester.tap(submitButton('Update password'));
    await tester.pumpAndSettle();

    expect(
      find.text('Connection error. Check your internet connection.'),
      findsOneWidget,
    );
  });

  testWidgets('language selector changes the LocaleController', (tester) async {
    final prefs = FakePreferencesService();
    final locale = LocaleController(prefs);
    await pumpPage(tester, localeController: locale);

    await tester.ensureVisible(find.text('Polski'));
    await tester.tap(find.text('Polski'));
    await tester.pumpAndSettle();
    expect(locale.locale?.languageCode, 'pl');
    expect(prefs.values[LocaleController.prefKey], 'pl');

    await tester.ensureVisible(find.text('System'));
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    expect(locale.locale, isNull);
    expect(prefs.values.containsKey(LocaleController.prefKey), isFalse);
  });

  testWidgets('without a LocaleController the language section is left out', (
    tester,
  ) async {
    await pumpPage(tester, withLanguage: false);

    expect(find.text('Polski'), findsNothing);
    expect(find.text('Language'), findsNothing);
  });

  testWidgets(
    'success shows the snackbar and the signed-out user lands on login',
    (tester) async {
      final signingOut = _SigningOutAuth()..currentUser = _user;
      final router = await _pumpWithRouter(tester, signingOut, Routes.profile);
      expect(find.byType(ProfilePage), findsOneWidget);

      await fill(tester, current: 'old-secret');
      await tester.ensureVisible(submitButton('Update password'));
      await tester.tap(submitButton('Update password'));
      await tester.pumpAndSettle();

      expect(signingOut.recorder.countOf('changePassword'), 1);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(router.state.uri.path, Routes.login);
      expect(find.text('Password changed successfully!'), findsOneWidget);
      // Let the snackbar's own timer finish so the test ends cleanly.
      await tester.pump(const Duration(seconds: 5));
      await signingOut.close();
    },
  );
}

/// Whole router with the auth guard, as the app builds it, on [location].
Future<GoRouter> _pumpWithRouter(
  WidgetTester tester,
  FakeAuthService auth,
  String location,
) async {
  final deps = _dependencies(auth);
  deps.session.start();
  final session = deps.session;
  final router = createRouter(
    refresh: session,
    redirect: (context, state) => authRedirect(
      session.status,
      state.uri,
      deps.flags,
      recoveryPending: session.recoveryPending,
    ),
    localeController: LocaleController(FakePreferencesService()),
  );
  await tester.pumpWidget(
    Dependencies(
      dependencies: deps,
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
