import 'package:flutter/widgets.dart';

import '../../components/app_error_message.dart';
import '../../domain/app_error.dart';
import '../../domain/roster_rules.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team_link_request.dart';
import '../../models/team_person.dart';

/// Localised text of a roster role (S97). Exhaustive, so a new role fails to compile here.
String teamRoleLabel(AppLocalizations l10n, TeamRole role) => switch (role) {
  TeamRole.player => l10n.teamRolePlayer,
  TeamRole.captain => l10n.teamRoleCaptain,
  TeamRole.headCoach => l10n.teamRoleHeadCoach,
  TeamRole.assistantCoach => l10n.teamRoleAssistantCoach,
  TeamRole.statistician => l10n.teamRoleStatistician,
  TeamRole.physiotherapist => l10n.teamRolePhysiotherapist,
  TeamRole.doctor => l10n.teamRoleDoctor,
  TeamRole.teamManager => l10n.teamRoleTeamManager,
  TeamRole.boardMember => l10n.teamRoleBoardMember,
  TeamRole.president => l10n.teamRolePresident,
};

/// Localised text of a playing position (S97).
String positionLabel(AppLocalizations l10n, VolleyballPosition position) =>
    switch (position) {
      VolleyballPosition.setter => l10n.positionSetter,
      VolleyballPosition.outsideHitter => l10n.positionOutsideHitter,
      VolleyballPosition.opposite => l10n.positionOpposite,
      VolleyballPosition.middleBlocker => l10n.positionMiddleBlocker,
      VolleyballPosition.libero => l10n.positionLibero,
      VolleyballPosition.defensiveSpecialist =>
        l10n.positionDefensiveSpecialist,
    };

/// Localised text of a gender option (S97).
String genderLabel(AppLocalizations l10n, PersonGender gender) =>
    switch (gender) {
      PersonGender.female => l10n.personGenderFemale,
      PersonGender.male => l10n.personGenderMale,
      PersonGender.other => l10n.personGenderOther,
    };

/// The message of one broken roster rule (S97). Rules without their own text share
/// `rosterErrorInvalid`. [jerseyNumber] fills the duplicate-number text.
String rosterRuleMessage(
  AppLocalizations l10n,
  RosterRule rule, {
  int? jerseyNumber,
}) => switch (rule) {
  RosterRule.rolesRequired => l10n.rosterErrorRolesEmpty,
  RosterRule.playerFields => l10n.rosterErrorPlayerFields,
  RosterRule.captainNeedsPlayer => l10n.rosterErrorCaptainNeedsPlayer,
  RosterRule.jerseyRange => l10n.rosterErrorJerseyRange,
  RosterRule.jerseyTaken => l10n.rosterErrorJerseyTaken(jerseyNumber ?? 0),
  RosterRule.captainTaken => l10n.rosterErrorCaptainTaken,
  RosterRule.nameLength => l10n.rosterErrorNames,
  RosterRule.aliasLength => l10n.rosterErrorAlias,
  RosterRule.heightRange => l10n.rosterErrorHeight,
  RosterRule.birthYearRange => l10n.rosterErrorBirthYear,
  RosterRule.rolesDistinct ||
  RosterRule.consentFields => l10n.rosterErrorInvalid,
};

/// The text of a service error for the team screens (S97). The server conflicts that the team
/// screens name get their own text (team limit, roster full, duplicate number and captain, last
/// owner); every other error goes to [appErrorMessage].
String teamErrorMessage(
  BuildContext context,
  AppError error, {
  int? jerseyNumber,
}) {
  final l10n = AppLocalizations.of(context);
  if (error case Conflict(:final kind)) {
    switch (kind) {
      case ConflictKind.teamLimitReached:
        return l10n.myTeamsLimitReached;
      case ConflictKind.teamRosterFull:
        return l10n.rosterErrorFull;
      case ConflictKind.duplicateJerseyNumber:
        return l10n.rosterErrorJerseyTaken(jerseyNumber ?? 0);
      case ConflictKind.duplicateCaptain:
        return l10n.rosterErrorCaptainTaken;
      case ConflictKind.lastTeamOwner:
        return l10n.myTeamsLastOwner;
      default:
        break;
    }
  }
  return appErrorMessage(context, error);
}

/// The text of a league link request (S98): the league and season, or the unknown-league text when either
/// is not readable (a private league hides its embed). The team is the manager's own profile. Shared by
/// My teams and the dashboard notifications (S141).
String requestSentence(AppLocalizations l10n, TeamLinkRequest request) {
  final team = request.profileName ?? request.teamName ?? '';
  final league = request.leagueName;
  final season = request.season;
  if (league == null || season == null) {
    return l10n.linkRequestTextUnknownLeague(team);
  }
  return l10n.linkRequestText(league, season, team);
}
