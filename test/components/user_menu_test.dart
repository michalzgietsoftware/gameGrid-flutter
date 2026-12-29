import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/user_menu.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_league_service.dart';
import '../fakes/fake_team_service.dart';
import '../fakes/fake_match_service.dart';
import '../fakes/fake_schedule_service.dart';
import '../fakes/fake_match_live_service.dart';
import '../fakes/fake_preferences_service.dart';
import '../fakes/fake_supabase_helpers.dart';
import '../helpers/pump_router.dart';
import '../fakes/fake_file_download_service.dart';
import '../fakes/fake_invitation_accept_service.dart';
import '../fakes/fake_account_role_service.dart';
import '../helpers/test_dependencies.dart' show signedInAccountRoles;
import '../fakes/fake_team_profile_service.dart';
import '../fakes/fake_team_roster_service.dart';
import '../fakes/fake_match_referee_service.dart';

const _email = 'player@example.com';

/// Sign-out that stays pending until the test completes [gate].
class _GatedAuth extends FakeAuthService {
  final Completer<Result<void>> gate = Completer<Result<void>>();

  @override
  Future<Result<void>> signOut() {
    recorder.record('signOut');
    return gate.future;
  }
}

/// Dependencies for a signed-in user on [auth], with the session started.
AppDependencies _signedIn(
  FakeAuthService auth, {
  FakeAccountRoleService? accountRoles,
}) {
  auth.currentUser = const AppUser(id: 'user-1', email: _email);
  final session = SessionController(auth);
  session.start();
  return AppDependencies(
    teamProfiles: FakeTeamProfileService(),
    teamRoster: FakeTeamRosterService(),
    matchReferees: FakeMatchRefereeService(),
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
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
    accountRoles: signedInAccountRoles(
      accountRoles ?? FakeAccountRoleService(),
    ),
  );
}

/// A page whose app bar holds the user menu, with routes for the destinations.
Future<GoRouter> _pump(WidgetTester tester, AppDependencies deps) {
  return pumpTestRouter(
    tester,
    deps: deps,
    location: '/page',
    routes: [
      GoRoute(
        path: '/page',
        builder: (context, state) => Scaffold(
          appBar: AppBar(actions: const [UserMenu(email: _email)]),
          body: const Text('page'),
        ),
      ),
      labelledRoute('/', 'landing page'),
      labelledRoute('/profile', 'profile page'),
      labelledRoute('/referee-assignments', 'referee page'),
      labelledRoute('/admin', 'admin page'),
    ],
  );
}

/// The popup item whose text is [text] (the header, Profile or Logout).
Finder _item(String text) => find.ancestor(
  of: find.text(text),
  matching: find.byWidgetPredicate((w) => w is PopupMenuItem),
);

bool _menuEnabled(WidgetTester tester) => tester
    .widget<PopupMenuButton<dynamic>>(
      find.byWidgetPredicate((w) => w is PopupMenuButton),
    )
    .enabled;

void main() {
  testWidgets('shows the email as the label and opens Profile and Logout', (
    tester,
  ) async {
    final auth = FakeAuthService();
    await _pump(tester, _signedIn(auth));

    expect(find.text(_email), findsOneWidget);
    await tester.tap(find.byType(UserMenu));
    await tester.pumpAndSettle();

    expect(find.text(_email), findsNWidgets(2));
    expect(_item('Profile'), findsOneWidget);
    expect(_item('Logout'), findsOneWidget);
    final header = tester.widget<PopupMenuItem<dynamic>>(_item(_email));
    expect(header.enabled, isFalse);
  });

  testWidgets('Profile goes to /profile', (tester) async {
    final auth = FakeAuthService();
    final router = await _pump(tester, _signedIn(auth));

    await tester.tap(find.byType(UserMenu));
    await tester.pumpAndSettle();
    await tester.tap(_item('Profile'));
    await tester.pumpAndSettle();

    expect(currentLocation(router), '/profile');
    expect(find.text('profile page'), findsOneWidget);
  });

  testWidgets('Logout disables the menu while signing out, then ends on /', (
    tester,
  ) async {
    final auth = _GatedAuth();
    final router = await _pump(tester, _signedIn(auth));

    await tester.tap(find.byType(UserMenu));
    await tester.pumpAndSettle();
    await tester.tap(_item('Logout'));
    // The spinner animates for as long as the sign-out is pending, so no pumpAndSettle here.
    await tester.pump(const Duration(seconds: 1));

    expect(auth.recorder.countOf('signOut'), 1);
    expect(find.text('Logging out...'), findsOneWidget);
    expect(_menuEnabled(tester), isFalse);
    expect(currentLocation(router), '/page');

    auth.gate.complete(okVoid());
    await tester.pumpAndSettle();

    expect(currentLocation(router), '/');
    expect(find.text('landing page'), findsOneWidget);
  });

  testWidgets('a failed sign-out shows the error and re-enables the menu', (
    tester,
  ) async {
    final auth = _GatedAuth();
    final router = await _pump(tester, _signedIn(auth));

    await tester.tap(find.byType(UserMenu));
    await tester.pumpAndSettle();
    await tester.tap(_item('Logout'));
    await tester.pump(const Duration(seconds: 1));

    auth.gate.complete(err<void>(const Network()));
    await tester.pumpAndSettle();

    expect(
      find.text('Connection error. Check your internet connection.'),
      findsOneWidget,
    );
    expect(find.text(_email), findsOneWidget);
    expect(_menuEnabled(tester), isTrue);
    expect(currentLocation(router), '/page');
  });

  testWidgets('a user without the referee role has no My refereeing entry', (
    tester,
  ) async {
    final auth = FakeAuthService();
    await _pump(tester, _signedIn(auth));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(UserMenu));
    await tester.pumpAndSettle();
    expect(_item('My refereeing'), findsNothing);
  });

  testWidgets('a referee sees My refereeing and it opens the page', (
    tester,
  ) async {
    final auth = FakeAuthService();
    final router = await _pump(
      tester,
      _signedIn(
        auth,
        accountRoles: FakeAccountRoleService(roles: {AccountRole.referee}),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(UserMenu));
    await tester.pumpAndSettle();
    await tester.tap(_item('My refereeing'));
    await tester.pumpAndSettle();

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/referee-assignments',
    );
  });

  testWidgets('a user without platform_admin has no Admin panel entry', (
    tester,
  ) async {
    final auth = FakeAuthService();
    await _pump(
      tester,
      _signedIn(
        auth,
        accountRoles: FakeAccountRoleService(
          roles: {
            AccountRole.organizer,
            AccountRole.teamOwner,
            AccountRole.referee,
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(UserMenu));
    await tester.pumpAndSettle();

    expect(_item('Admin panel'), findsNothing);
    expect(_item('Profile'), findsOneWidget);
  });

  testWidgets('an admin sees Admin panel and it opens /admin', (tester) async {
    final auth = FakeAuthService();
    final router = await _pump(
      tester,
      _signedIn(
        auth,
        accountRoles: FakeAccountRoleService(
          roles: {AccountRole.platformAdmin},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(UserMenu));
    await tester.pumpAndSettle();
    await tester.tap(_item('Admin panel'));
    await tester.pumpAndSettle();

    expect(router.routerDelegate.currentConfiguration.uri.path, '/admin');
  });
}
