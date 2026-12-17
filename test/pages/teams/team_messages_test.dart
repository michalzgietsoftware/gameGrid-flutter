import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/app_error_message.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/roster_rules.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/pages/teams/team_messages.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();

void main() {
  testWidgets('teamErrorMessage gives each team conflict its own text', (
    tester,
  ) async {
    late BuildContext context;
    await pumpApp(
      tester,
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
      deps: testAppDependencies(),
    );

    expect(
      teamErrorMessage(context, const Conflict(ConflictKind.teamLimitReached)),
      _en.myTeamsLimitReached,
    );
    expect(
      teamErrorMessage(context, const Conflict(ConflictKind.teamRosterFull)),
      _en.rosterErrorFull,
    );
    expect(
      teamErrorMessage(
        context,
        const Conflict(ConflictKind.duplicateJerseyNumber),
        jerseyNumber: 8,
      ),
      _en.rosterErrorJerseyTaken(8),
    );
    expect(
      teamErrorMessage(
        context,
        const Conflict(ConflictKind.duplicateJerseyNumber),
      ),
      _en.rosterErrorJerseyTaken(0),
    );
    expect(
      teamErrorMessage(context, const Conflict(ConflictKind.duplicateCaptain)),
      _en.rosterErrorCaptainTaken,
    );
    expect(
      teamErrorMessage(context, const Conflict(ConflictKind.lastTeamOwner)),
      _en.myTeamsLastOwner,
    );
  });

  testWidgets('other errors keep the shared app error text', (tester) async {
    late BuildContext context;
    await pumpApp(
      tester,
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
      deps: testAppDependencies(),
    );

    const duplicateName = Conflict(ConflictKind.duplicateTeamName);
    expect(
      teamErrorMessage(context, duplicateName),
      appErrorMessage(context, duplicateName),
    );
    expect(
      teamErrorMessage(context, const NotFound()),
      appErrorMessage(context, const NotFound()),
    );
  });

  test('rosterRuleMessage has a text for every rule', () {
    final l10n = _en;
    expect(
      rosterRuleMessage(l10n, RosterRule.rolesRequired),
      l10n.rosterErrorRolesEmpty,
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.playerFields),
      l10n.rosterErrorPlayerFields,
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.captainNeedsPlayer),
      l10n.rosterErrorCaptainNeedsPlayer,
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.jerseyRange),
      l10n.rosterErrorJerseyRange,
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.jerseyTaken, jerseyNumber: 7),
      l10n.rosterErrorJerseyTaken(7),
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.captainTaken),
      l10n.rosterErrorCaptainTaken,
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.nameLength),
      l10n.rosterErrorNames,
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.aliasLength),
      l10n.rosterErrorAlias,
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.heightRange),
      l10n.rosterErrorHeight,
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.birthYearRange),
      l10n.rosterErrorBirthYear,
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.rolesDistinct),
      l10n.rosterErrorInvalid,
    );
    expect(
      rosterRuleMessage(l10n, RosterRule.consentFields),
      l10n.rosterErrorInvalid,
    );
    expect(RosterRule.values, hasLength(12));
  });
}
