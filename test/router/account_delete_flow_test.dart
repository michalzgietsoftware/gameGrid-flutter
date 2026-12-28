import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/services/app_config.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_file_download_service.dart';
import '../fakes/fake_invitation_accept_service.dart';
import '../fakes/fake_league_service.dart';
import '../fakes/fake_match_live_service.dart';
import '../fakes/fake_match_service.dart';
import '../fakes/fake_preferences_service.dart';
import '../fakes/fake_schedule_service.dart';
import '../fakes/fake_team_service.dart';
import '../helpers/test_dependencies.dart';
import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_team_profile_service.dart';
import '../fakes/fake_team_roster_service.dart';
import '../fakes/fake_match_referee_service.dart';

const _config = AppConfig(
  supabaseUrl: 'http://127.0.0.1:54321',
  supabaseAnonKey: 'k',
  siteUrl: 'http://localhost:8080',
  envName: 'local',
);

const _user = AppUser(id: 'user-1', email: 'player@example.com');

/// A signed-in fake whose sign-out emits `signedOut` and clears the user, like the real service.
/// [signOutGate] holds the sign-out until the test releases it (the sign-out after navigation).
class _SigningOutAuth extends FakeAuthService {
  Completer<void>? signOutGate;

  @override
  Future<Result<void>> signOut() async {
    recorder.record('signOut');
    final gate = signOutGate;
    if (gate != null) await gate.future;
    currentUser = null;
    emit(AuthEvent.signedOut);
    return signOutResult;
  }
}

AppDependencies _dependencies(_SigningOutAuth auth) => AppDependencies(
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

/// Mounts the whole app on [location] with a signed-in session (a real SessionController).
Future<void> _mount(
  WidgetTester tester,
  AppDependencies deps,
  String location,
) async {
  tester.binding.platformDispatcher.defaultRouteNameTestValue = location;
  addTearDown(
    () => tester.binding.platformDispatcher.defaultRouteNameTestValue = '/',
  );
  deps.session.start();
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

String _location(WidgetTester tester) {
  final context = tester.element(find.byType(Navigator).first);
  return GoRouter.of(context).routeInformationProvider.value.uri.toString();
}

void main() {
  testWidgets(
    'deletion ends on /?deleted=1 when the sign-out comes after the navigation',
    (tester) async {
      final auth = _SigningOutAuth()..currentUser = _user;
      addTearDown(auth.close);
      final deps = _dependencies(auth);
      await _mount(tester, deps, '/account/delete');

      final gate = Completer<void>();
      auth.signOutGate = gate;
      await tester.enterText(find.byType(TextField), 'secret-pass');
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete account'));
      await tester.pumpAndSettle();

      // The page navigated while the local session still exists.
      expect(_location(tester), '/?deleted=1');
      expect(find.text('Your account was deleted.'), findsOneWidget);

      // The local sign-out completes later; the landing page stays.
      gate.complete();
      await tester.pumpAndSettle();
      expect(auth.recorder.countOf('signOut'), 1);
      expect(_location(tester), '/?deleted=1');
      expect(find.text('Your account was deleted.'), findsOneWidget);
    },
  );

  testWidgets(
    'deletion ends on /?deleted=1 when the sign-out comes straight after the deletion',
    (tester) async {
      final auth = _SigningOutAuth()..currentUser = _user;
      addTearDown(auth.close);
      final deps = _dependencies(auth);
      await _mount(tester, deps, '/account/delete?client=volleyref');

      await tester.enterText(find.byType(TextField), 'secret-pass');
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete account'));
      await tester.pumpAndSettle();

      expect(auth.currentUser, isNull);
      expect(deps.session.status, SessionStatus.signedOut);
      expect(_location(tester), '/?deleted=1&client=volleyref');
      expect(find.text('Your account was deleted.'), findsOneWidget);
      expect(
        find.text(
          'You can close this page; VolleyRef signs you out the next time you open it.',
        ),
        findsOneWidget,
      );
    },
  );
}
