import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/accept_invitation_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/invitation_acceptance.dart';
import 'package:game_grid/models/invitation_answer.dart';
import 'package:game_grid/models/my_league_invitation.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/pages/invitations/accept_invitation_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:game_grid/services/invitation_accept_service.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_invitation_accept_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';
import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_team_profile_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../fakes/fake_match_referee_service.dart';

const _token = 'raw-token-123';

final _en = lookupAppLocalizations(const Locale('en'));

/// Dependencies with [service] as the invitation service and the rest from fakes.
AppDependencies _deps(InvitationAcceptService service) {
  final base = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: BuildInfo(version: 'v1', envName: 'local'),
  );
  return AppDependencies(
    teamProfiles: FakeTeamProfileService(),
    teamRoster: FakeTeamRosterService(),
    matchReferees: FakeMatchRefereeService(),
    preferences: base.preferences,
    accountRoles: signedInAccountRoles(FakeAccountRoleService()),
    flags: base.flags,
    buildInfo: base.buildInfo,
    auth: base.auth,
    session: base.session,
    leagues: base.leagues,
    leagueMembers: base.leagueMembers,
    teams: base.teams,
    schedule: base.schedule,
    matches: base.matches,
    matchLive: base.matchLive,
    fileDownload: base.fileDownload,
    invitations: service,
  );
}

/// Mounts the invitation routes at the link of [_token] with [service]. With [settle] the test waits
/// for the navigation; a gated service keeps the spinner running, so it passes false.
Future<GoRouter> _pumpLink(
  WidgetTester tester,
  InvitationAcceptService service, {
  bool settle = true,
}) async {
  final router = await pumpTestRouter(
    tester,
    deps: _deps(service),
    location: Routes.invitationPath(_token),
    routes: [
      GoRoute(
        path: Routes.invitation,
        builder: (context, state) =>
            AcceptInvitationPage(token: state.pathParameters['token']),
      ),
      GoRoute(
        path: Routes.invitations,
        builder: (context, state) => AcceptInvitationPage(
          initialOutcome: state.extra is InvitationOutcome
              ? state.extra as InvitationOutcome
              : null,
        ),
      ),
      labelledRoute(Routes.leaguePath('league-9'), 'league page'),
    ],
  );
  if (settle) await tester.pumpAndSettle();
  return router;
}

/// Holds the call until the test completes it, so the waiting state can be checked.
class _GatedInvitationService implements InvitationAcceptService {
  final List<String> tokens = <String>[];
  final Completer<Result<InvitationAcceptance>> _completer =
      Completer<Result<InvitationAcceptance>>();

  @override
  Future<Result<InvitationAcceptance>> accept(String token) {
    tokens.add(token);
    return _completer.future;
  }

  void complete(Result<InvitationAcceptance> result) =>
      _completer.complete(result);

  @override
  Future<Result<List<MyLeagueInvitation>>> myInvitations() async =>
      const Ok(<MyLeagueInvitation>[]);

  @override
  Future<Result<InvitationAnswer>> respond(
    String invitationId, {
    required bool accept,
  }) async => throw UnimplementedError('the accept page does not answer by id');
}

void main() {
  setUpAll(loadBundledRoboto);

  group('result screens (no token: the result route)', () {
    final texts = <InvitationOutcome, String Function(AppLocalizations)>{
      InvitationOutcome.invalid: (l) => l.invitationInvalid,
      InvitationOutcome.revoked: (l) => l.invitationRevoked,
      InvitationOutcome.alreadyAccepted: (l) => l.invitationAlreadyAccepted,
      InvitationOutcome.expired: (l) => l.invitationExpired,
      InvitationOutcome.emailMismatch: (l) => l.invitationEmailMismatch,
    };
    for (final entry in texts.entries) {
      testWidgets('${entry.key.name} shows its text and a dashboard button', (
        tester,
      ) async {
        await pumpApp(
          tester,
          AcceptInvitationPage(initialOutcome: entry.key),
          deps: _deps(FakeInvitationAcceptService()),
        );
        await tester.pumpAndSettle();

        expect(find.text(entry.value(_en)), findsOneWidget);
        expect(find.text(_en.invitationGoToDashboard), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the longest text fits at 320 dp and text scale 2', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await pumpApp(
        tester,
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(2),
          ),
          child: const AcceptInvitationPage(
            initialOutcome: InvitationOutcome.emailMismatch,
          ),
        ),
        deps: _deps(FakeInvitationAcceptService()),
      );
      await tester.pumpAndSettle();

      expect(find.text(_en.invitationEmailMismatch), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the link (token route)', () {
    testWidgets('the token is sent once and a success opens the league', (
      tester,
    ) async {
      final service = FakeInvitationAcceptService(
        result: const Ok(
          InvitationAcceptance(leagueId: 'league-9', role: LeagueRole.viewer),
        ),
      );
      final router = await _pumpLink(tester, service);

      expect(service.tokens, [_token]);
      expect(currentLocation(router), Routes.leaguePath('league-9'));
    });

    testWidgets('a refusal replaces the link with the result route', (
      tester,
    ) async {
      final service = FakeInvitationAcceptService(
        result: const Err(Conflict(ConflictKind.invitationRevoked)),
      );
      final router = await _pumpLink(tester, service);

      expect(currentLocation(router), Routes.invitations);
      expect(currentLocation(router).contains(_token), isFalse);
      expect(find.text(_en.invitationRevoked), findsOneWidget);
    });

    testWidgets('a network failure stays on the link with a retry', (
      tester,
    ) async {
      final service = FakeInvitationAcceptService(result: const Err(Network()));
      final router = await _pumpLink(tester, service);

      expect(currentLocation(router), Routes.invitationPath(_token));
      expect(find.text(_en.errorNetwork), findsOneWidget);

      service.result = const Ok(
        InvitationAcceptance(leagueId: 'league-9', role: LeagueRole.admin),
      );
      await tester.tap(find.text(_en.commonRetry));
      await tester.pumpAndSettle();

      expect(service.tokens, [_token, _token]);
      expect(currentLocation(router), Routes.leaguePath('league-9'));
    });

    testWidgets('the waiting state shows the joining text', (tester) async {
      final service = _GatedInvitationService();
      await _pumpLink(tester, service, settle: false);
      await tester.pump();

      expect(find.text(_en.invitationAccepting), findsOneWidget);
      expect(service.tokens, [_token]);

      service.complete(
        const Ok(
          InvitationAcceptance(leagueId: 'league-9', role: LeagueRole.viewer),
        ),
      );
      await tester.pumpAndSettle();
    });
  });
}
