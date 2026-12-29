import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/notifications_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/models/my_league_invitation.dart';
import 'package:game_grid/pages/dashboard/notifications_section.dart';

import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_invitation_accept_service.dart';
import '../../fakes/fake_match_referee_service.dart';
import '../../fakes/fake_team_link_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();

MyLeagueInvitation _invitation({String? inviter = 'Anna Owner'}) =>
    MyLeagueInvitation(
      id: 'i1',
      leagueId: 'league-1',
      leagueName: 'Autumn Cup',
      season: '2026',
      role: LeagueRole.viewer,
      invitedByName: inviter,
      createdAt: DateTime.utc(2027, 1, 10),
      expiresAt: DateTime.utc(2027, 1, 17),
    );

/// The Notifications section with one league invitation and fake services. [answered] collects the
/// answers that succeeded, with their decision.
class _Section {
  _Section({MyLeagueInvitation? invitation})
    : invites = FakeInvitationAcceptService()
        ..invitations = [invitation ?? _invitation()];

  final FakeInvitationAcceptService invites;
  final List<({PendingItem item, bool accept})> answered = [];

  Future<NotificationsController> pump(WidgetTester tester) async {
    final accountRoles = signedInAccountRoles(FakeAccountRoleService());
    await accountRoles.refresh();
    final c = NotificationsController(
      FakeTeamLinkService(),
      FakeMatchRefereeService(),
      accountRoles,
      invites,
    );
    await c.load();
    await pumpApp(
      tester,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListenableBuilder(
              listenable: c,
              builder: (context, _) => c.showSection
                  ? NotificationsSection(
                      controller: c,
                      onAnswered: (item, {required accept}) =>
                          answered.add((item: item, accept: accept)),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
      deps: testAppDependencies(),
    );
    await tester.pumpAndSettle();
    return c;
  }
}

void main() {
  setUpAll(loadBundledRoboto);

  final sentence = _en.notificationLeagueInvitation(
    'Anna Owner',
    'Autumn Cup',
    '2026',
    _en.roleViewer,
  );

  testWidgets('the card names the inviter, league, season and role', (
    tester,
  ) async {
    await _Section().pump(tester);

    expect(find.text(sentence), findsOneWidget);
    expect(find.text(_en.linkRequestAccept), findsOneWidget);
    expect(find.text(_en.linkRequestDecline), findsOneWidget);
  });

  testWidgets('an inviter without a name is shown as someone from the league', (
    tester,
  ) async {
    await _Section(invitation: _invitation(inviter: null)).pump(tester);

    expect(
      find.text(
        _en.notificationLeagueInvitation(
          _en.leagueInvitationUnknownInviter,
          'Autumn Cup',
          '2026',
          _en.roleViewer,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'Accept answers with accept true, the item leaves and the page is told',
    (tester) async {
      final section = _Section();
      await section.pump(tester);

      await tester.tap(find.text(_en.linkRequestAccept));
      await tester.pumpAndSettle();

      expect(section.invites.answers.single, (id: 'i1', accept: true));
      expect(find.text(sentence), findsNothing);
      expect(section.answered.single.accept, isTrue);
      expect(find.text(_en.leagueInvitationDeclined), findsNothing);
    },
  );

  testWidgets('Decline answers with accept false and shows the declined text', (
    tester,
  ) async {
    final section = _Section();
    await section.pump(tester);

    await tester.tap(find.text(_en.linkRequestDecline));
    await tester.pumpAndSettle();

    expect(section.invites.answers.single, (id: 'i1', accept: false));
    expect(find.text(sentence), findsNothing);
    expect(section.answered.single.accept, isFalse);
    expect(find.text(_en.leagueInvitationDeclined), findsOneWidget);
  });

  testWidgets('a refused answer shows its message and keeps the card', (
    tester,
  ) async {
    final section = _Section()
      ..invites.answerResult = const Err(
        Conflict(ConflictKind.invitationDeclined),
      );
    await section.pump(tester);

    await tester.tap(find.text(_en.linkRequestAccept));
    await tester.pumpAndSettle();

    expect(find.text(_en.invitationDeclined), findsOneWidget);
    expect(find.text(sentence), findsOneWidget);
    expect(section.answered, isEmpty);
  });

  testWidgets('an unconfirmed account gets the confirm-e-mail message', (
    tester,
  ) async {
    final section = _Section()
      ..invites.answerResult = const Err(
        Conflict(ConflictKind.invitationEmailNotConfirmed),
      );
    await section.pump(tester);

    await tester.tap(find.text(_en.linkRequestDecline));
    await tester.pumpAndSettle();

    expect(find.text(_en.invitationEmailNotConfirmed), findsOneWidget);
    expect(find.text(sentence), findsOneWidget);
  });
}
