import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/pages/account/delete_account_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_file_download_service.dart';
import '../../fakes/fake_invitation_accept_service.dart';
import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_match_live_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_schedule_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';
import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_team_profile_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../fakes/fake_match_referee_service.dart';

const _user = AppUser(id: 'user-1', email: 'player@example.com');

AppDependencies _dependencies(FakeAuthService auth) => AppDependencies(
  teamProfiles: FakeTeamProfileService(),
  teamRoster: FakeTeamRosterService(),
  matchReferees: FakeMatchRefereeService(),
  preferences: FakePreferencesService(),
  accountRoles: signedInAccountRoles(FakeAccountRoleService()),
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
  setUpAll(loadBundledRoboto);

  late FakeAuthService auth;

  setUp(() {
    auth = FakeAuthService()..currentUser = _user;
  });

  tearDown(() async {
    await auth.close();
  });

  Future<GoRouter> pumpPage(
    WidgetTester tester, {
    ClientOrigin? client,
    Locale locale = const Locale('en'),
  }) {
    return pumpTestRouter(
      tester,
      deps: _dependencies(auth),
      location: Routes.accountDelete,
      locale: locale,
      routes: [
        GoRoute(
          path: Routes.accountDelete,
          builder: (context, state) => DeleteAccountPage(client: client),
        ),
        GoRoute(
          path: Routes.landing,
          builder: (context, state) => const Scaffold(body: Text('landing')),
        ),
      ],
    );
  }

  Finder submit() => find.widgetWithText(FilledButton, 'Delete account');

  FilledButton submitWidget(WidgetTester tester) =>
      tester.widget<FilledButton>(submit());

  Future<void> fill(
    WidgetTester tester, {
    String password = 'secret-pass',
  }) async {
    await tester.enterText(find.byType(TextField), password);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
  }

  testWidgets('shows the explanation, the password field and the checkbox', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(
      find.textContaining('Results and audit records stay'),
      findsOneWidget,
    );
    expect(find.text('Current password'), findsOneWidget);
    expect(
      find.text('I understand that deleting the account cannot be undone.'),
      findsOneWidget,
    );
    expect(submitWidget(tester).onPressed, isNull);
  });

  testWidgets('the password field is obscured', (tester) async {
    await pumpPage(tester);

    expect(
      tester.widget<TextField>(find.byType(TextField)).obscureText,
      isTrue,
    );
  });

  testWidgets('the button stays disabled until a password and the checkbox', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.enterText(find.byType(TextField), 'secret-pass');
    await tester.pump();
    expect(submitWidget(tester).onPressed, isNull);

    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    expect(submitWidget(tester).onPressed, isNotNull);
  });

  testWidgets('a wrong password shows the field error and deletes nothing', (
    tester,
  ) async {
    auth.deleteAccountResult = const Err(
      Validation({'password': 'invalid'}, null),
    );
    await pumpPage(tester);
    await fill(tester);

    await tester.tap(submit());
    await tester.pumpAndSettle();

    expect(
      find.text('The password is incorrect. Nothing was deleted.'),
      findsOneWidget,
    );
    expect(auth.recorder.countOf('deleteAccount'), 1);
  });

  testWidgets('too many attempts shows the rate limit banner', (tester) async {
    auth.deleteAccountResult = const Err(Conflict(ConflictKind.rateLimited));
    await pumpPage(tester);
    await fill(tester);

    await tester.tap(submit());
    await tester.pumpAndSettle();

    expect(
      find.text('Too many attempts. Try again in a few minutes.'),
      findsOneWidget,
    );
  });

  testWidgets('a network failure shows the network text', (tester) async {
    auth.deleteAccountResult = const Err(Network());
    await pumpPage(tester);
    await fill(tester);

    await tester.tap(submit());
    await tester.pumpAndSettle();

    expect(
      find.text('Connection error. Check your internet connection.'),
      findsOneWidget,
    );
  });

  testWidgets('any other failure shows the generic text', (tester) async {
    auth.deleteAccountResult = const Err(Forbidden());
    await pumpPage(tester);
    await fill(tester);

    await tester.tap(submit());
    await tester.pumpAndSettle();

    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('success goes to the landing page with ?deleted=1', (
    tester,
  ) async {
    final router = await pumpPage(tester);
    await fill(tester);

    await tester.tap(submit());
    await tester.pumpAndSettle();

    expect(currentLocation(router), '/?deleted=1');
  });

  testWidgets('success from VolleyRef keeps client on the landing location', (
    tester,
  ) async {
    final router = await pumpPage(tester, client: ClientOrigin.volleyref);
    await fill(tester);

    await tester.tap(submit());
    await tester.pumpAndSettle();

    expect(currentLocation(router), '/?deleted=1&client=volleyref');
  });

  testWidgets('the Polish page is localised', (tester) async {
    await pumpPage(tester, locale: const Locale('pl'));

    expect(find.text('Usuń konto'), findsWidgets);
    expect(find.text('Obecne hasło'), findsOneWidget);
    expect(
      find.text('Rozumiem, że usunięcia konta nie da się cofnąć.'),
      findsOneWidget,
    );
  });
}
