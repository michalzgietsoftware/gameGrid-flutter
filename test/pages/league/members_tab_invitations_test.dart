import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/invitations_controller.dart';
import 'package:game_grid/controllers/members_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/pages/league/members_tab.dart';

import '../../fakes/fake_invitation_service.dart';
import '../../fakes/fake_league_member_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

const _league = 'l1';

FakeLeagueMemberService _service() => FakeLeagueMemberService(
  membersByLeague: {
    _league: const [
      LeagueMember(
        userId: 'owner',
        role: LeagueRole.owner,
        email: 'owner@example.test',
      ),
      LeagueMember(userId: 'ann', role: LeagueRole.admin, fullName: 'Ann'),
    ],
  },
);

Future<void> _pump(
  WidgetTester tester, {
  required LeagueRole role,
  required InvitationsController invitations,
}) async {
  final members = MembersController(_service(), _league, callerRole: role)
    ..load();
  await pumpApp(
    tester,
    MembersTab(
      controller: members,
      rules: const LeagueRules(FeatureFlags.allOn()),
      invitations: invitations,
    ),
    deps: fakeDependencies(
      preferences: FakePreferencesService(),
      flags: const FeatureFlags.allOn(),
      buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledRoboto);

  final en = lookupAppLocalizations(const Locale('en'));

  testWidgets('the owner sees Invite and the pending list', (tester) async {
    final invitations = InvitationsController(FakeInvitationService(), _league)
      ..load();
    await _pump(tester, role: LeagueRole.owner, invitations: invitations);

    expect(find.text(en.membersInvite), findsOneWidget);
    expect(find.text(en.membersAdd), findsOneWidget);
    expect(find.text(en.invitePendingTitle), findsOneWidget);
    expect(find.text(en.invitePendingEmpty), findsOneWidget);
  });

  testWidgets('an admin sees neither Invite nor the pending list', (
    tester,
  ) async {
    final invitations = InvitationsController(FakeInvitationService(), _league)
      ..load();
    await _pump(tester, role: LeagueRole.admin, invitations: invitations);

    expect(find.text(en.membersInvite), findsNothing);
    expect(find.text(en.invitePendingTitle), findsNothing);
    expect(find.text(en.membersAdd), findsNothing);
  });

  testWidgets('without invitations the owner gets no Invite button', (
    tester,
  ) async {
    final members = MembersController(
      _service(),
      _league,
      callerRole: LeagueRole.owner,
    )..load();
    await pumpApp(
      tester,
      MembersTab(
        controller: members,
        rules: const LeagueRules(FeatureFlags.allOn()),
      ),
      deps: fakeDependencies(
        preferences: FakePreferencesService(),
        flags: const FeatureFlags.allOn(),
        buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(en.membersInvite), findsNothing);
    expect(find.text(en.membersAdd), findsOneWidget);
  });
}
