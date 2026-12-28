import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/pages/auth/update_password_page.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_schedule_service.dart';
import '../../fakes/fake_match_live_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_supabase_helpers.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';
import '../../fakes/fake_file_download_service.dart';
import '../../fakes/fake_invitation_accept_service.dart';
import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_team_profile_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../fakes/fake_match_referee_service.dart';

/// [FakeAuthService] that holds the password change open until [gate] completes.
class _GatedAuth extends FakeAuthService {
  final Completer<Result<void>> gate = Completer<Result<void>>();

  @override
  Future<Result<void>> setNewPassword(String newPassword) async {
    recorder.record('setNewPassword', [newPassword]);
    return gate.future;
  }
}

void main() {
  late AppDependencies deps;
  late FakeAuthService auth;
  late GoRouter router;

  setUp(() {
    deps = testAppDependencies();
    auth = deps.auth as FakeAuthService;
  });

  tearDown(() async {
    await auth.close();
  });

  Future<void> pump(
    WidgetTester tester, {
    Locale? locale,
    ClientOrigin? client,
  }) async {
    router = await pumpTestRouter(
      tester,
      deps: deps,
      location: client == null
          ? '/update-password'
          : '/update-password?client=${client.name}',
      routes: [
        GoRoute(
          path: '/update-password',
          builder: (context, state) => UpdatePasswordPage(client: client),
        ),
        labelledRoute('/dashboard', 'dashboard page'),
        labelledRoute('/reset-password', 'reset password page'),
      ],
      locale: locale ?? const Locale('en'),
    );
    await tester.pump();
  }

  Finder submitButton(String label) => find.widgetWithText(FilledButton, label);

  Future<void> fill(
    WidgetTester tester,
    String password,
    String confirm,
  ) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), password);
    await tester.enterText(fields.at(1), confirm);
  }

  testWidgets('renders the labels in English', (tester) async {
    await pump(tester);

    expect(find.text('Set a new password'), findsOneWidget);
    expect(find.text('New password'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);
    expect(submitButton('Update password'), findsOneWidget);
  });

  testWidgets('renders the labels in Polish', (tester) async {
    await pump(tester, locale: const Locale('pl'));

    expect(find.text('Ustaw nowe hasło'), findsOneWidget);
    expect(find.text('Nowe hasło'), findsOneWidget);
    expect(find.text('Powtórz hasło'), findsOneWidget);
    expect(submitButton('Zmień hasło'), findsOneWidget);
  });

  testWidgets('both fields carry the new-password autofill hint', (
    tester,
  ) async {
    await pump(tester);

    for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(field.autofillHints, [AutofillHints.newPassword]);
    }
  });

  testWidgets('a short password shows the minimum message and makes no call', (
    tester,
  ) async {
    await pump(tester);

    await fill(tester, 'short', 'short');
    await tester.tap(submitButton('Update password'));
    await tester.pump();

    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
    expect(auth.recorder.countOf('setNewPassword'), 0);
  });

  testWidgets('a mismatch shows the mismatch message', (tester) async {
    await pump(tester);

    await fill(tester, 'new-secret-1', 'new-secret-2');
    await tester.tap(submitButton('Update password'));
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(auth.recorder.countOf('setNewPassword'), 0);
  });

  testWidgets('an empty form shows the required messages', (tester) async {
    await pump(tester);

    await tester.tap(submitButton('Update password'));
    await tester.pump();

    expect(find.text('New password is required'), findsOneWidget);
    expect(find.text('Confirm password is required'), findsOneWidget);
  });

  testWidgets(
    'an expired link replaces the form with the text and a link to reset',
    (tester) async {
      auth.setNewPasswordResult = err(const Unauthenticated());
      await pump(tester);

      await fill(tester, 'new-secret-1', 'new-secret-1');
      await tester.tap(submitButton('Update password'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Reset link has expired or is invalid. Please request a new password reset.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TextFormField), findsNothing);

      await tester.tap(find.widgetWithText(TextButton, 'Send reset link'));
      await tester.pumpAndSettle();
      expect(find.text('reset password page'), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.path, '/reset-password');
    },
  );

  testWidgets('a network failure shows the banner and re-enables the button', (
    tester,
  ) async {
    auth.setNewPasswordResult = err(const Network());
    await pump(tester);

    await fill(tester, 'new-secret-1', 'new-secret-1');
    await tester.tap(submitButton('Update password'));
    await tester.pumpAndSettle();

    expect(
      find.text('Connection error. Check your internet connection.'),
      findsOneWidget,
    );
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(
      tester.widget<FilledButton>(submitButton('Update password')).onPressed,
      isNotNull,
    );
  });

  testWidgets('while saving the button shows a spinner and is disabled', (
    tester,
  ) async {
    final gated = _GatedAuth();
    final session = SessionController(gated);
    deps = AppDependencies(
      teamProfiles: FakeTeamProfileService(),
      teamRoster: FakeTeamRosterService(),
      matchReferees: FakeMatchRefereeService(),
      preferences: FakePreferencesService(),
      accountRoles: signedInAccountRoles(FakeAccountRoleService()),
      flags: const FeatureFlags.allOn(),
      buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
      auth: gated,
      session: session,
      leagues: FakeLeagueService(),
      teams: FakeTeamService(),
      schedule: FakeScheduleService(),
      matchLive: FakeMatchLiveService(),
      matches: FakeMatchService(),
      fileDownload: FakeFileDownloadService(),
      invitations: FakeInvitationAcceptService(),
    );
    auth = gated;
    await pump(tester);
    await fill(tester, 'new-secret-1', 'new-secret-1');

    await tester.tap(submitButton('Update password'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    gated.gate.complete(okVoid());
    await tester.pump();
    await tester.pump();
    expect(find.text('Password successfully updated'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    session.dispose();
  });

  testWidgets('client=volleyref: success shows the return message and stays', (
    tester,
  ) async {
    await pump(tester, client: ClientOrigin.volleyref);

    await fill(tester, 'new-secret-1', 'new-secret-1');
    await tester.tap(submitButton('Update password'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Password successfully updated'), findsOneWidget);
    expect(find.text('Your account is ready'), findsOneWidget);
    expect(find.text('Return to VolleyRef and sign in.'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump();

    expect(router.routeInformationProvider.value.uri.path, '/update-password');
    expect(find.text('dashboard page'), findsNothing);
  });

  testWidgets('no client: success has no return message', (tester) async {
    await pump(tester);

    await fill(tester, 'new-secret-1', 'new-secret-1');
    await tester.tap(submitButton('Update password'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Password successfully updated'), findsOneWidget);
    expect(find.text('Return to VolleyRef and sign in.'), findsNothing);
  });

  testWidgets('success shows the confirmation, then goes to the dashboard', (
    tester,
  ) async {
    await pump(tester);

    await fill(tester, 'new-secret-1', 'new-secret-1');
    await tester.tap(submitButton('Update password'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Password successfully updated'), findsOneWidget);
    expect(auth.recorder.calls.single.args, ['new-secret-1']);
    expect(router.routeInformationProvider.value.uri.path, '/update-password');

    await tester.pump(const Duration(seconds: 3));
    await tester.pump();

    expect(router.routeInformationProvider.value.uri.path, '/dashboard');
    expect(find.text('dashboard page'), findsOneWidget);
  });

  testWidgets('Enter in the confirmation field submits', (tester) async {
    await pump(tester);

    await fill(tester, 'new-secret-1', 'new-secret-1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(auth.recorder.countOf('setNewPassword'), 1);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
  });
}
