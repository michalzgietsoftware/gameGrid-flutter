import 'package:flutter/widgets.dart';

import '../domain/app_error.dart';
import '../l10n/generated/app_localizations.dart';

/// Localised, user-facing text for [error].
///
/// Never returns server text: `Validation.message` and `Unknown.cause` are for logging only.
/// The switch is exhaustive over the sealed hierarchy, so a new subtype fails to compile here.
/// Conflicts get a per-kind text for the lifecycle rules (S22, S24), the schedule rules (S31, S84) and the result rule (S35); the other kinds are
/// listed explicitly with the generic text, so a new [ConflictKind] also fails to compile here.
String appErrorMessage(BuildContext context, AppError error) {
  final l10n = AppLocalizations.of(context);
  return switch (error) {
    Unauthenticated() => l10n.errorUnauthenticated,
    Forbidden() => l10n.errorForbidden,
    NotFound() => l10n.errorNotFound,
    Network() => l10n.errorNetwork,
    Validation() => l10n.errorValidation,
    Conflict(:final kind) => _conflictMessage(l10n, kind),
    Unknown() => l10n.errorUnknown,
  };
}

String _conflictMessage(AppLocalizations l10n, ConflictKind kind) {
  return switch (kind) {
    ConflictKind.leagueStateForbidsArchive => l10n.conflictArchivePlanned,
    ConflictKind.versionMismatch => l10n.conflictVersionMismatch,
    ConflictKind.invalidStatusTransition =>
      l10n.conflictInvalidStatusTransition,
    ConflictKind.leagueStateForbidsDelete => l10n.conflictDeleteStarted,
    ConflictKind.leagueStateForbidsTeamChange => l10n.conflictTeamsFrozen,
    ConflictKind.leagueStateForbidsStartDateChange =>
      l10n.conflictStartDateLocked,
    ConflictKind.notEnoughTeams => l10n.conflictNotEnoughTeams,
    ConflictKind.tooManyTeams => l10n.conflictTooManyTeams,
    ConflictKind.scheduleAlreadyStarted => l10n.conflictScheduleStarted,
    ConflictKind.scheduleWindowInvalid => l10n.conflictScheduleWindowInvalid,
    ConflictKind.resultAlreadySubmitted => l10n.conflictResultAlreadySubmitted,
    ConflictKind.matchAlreadyStarted => l10n.conflictMatchAlreadyStarted,
    ConflictKind.walkoverNextMatchAssigned =>
      l10n.conflictWalkoverNextMatchAssigned,
    ConflictKind.matchNotStarted => l10n.conflictMatchNotStarted,
    ConflictKind.matchFinished => l10n.conflictMatchFinished,
    ConflictKind.resultNotPending => l10n.conflictResultNotPending,
    ConflictKind.notAReferee => l10n.refereeNotAReferee,
    ConflictKind.userNotFound => l10n.memberUserNotFound,
    ConflictKind.alreadyMember => l10n.memberAlreadyMember,
    ConflictKind.rateLimited => l10n.memberRateLimited,
    ConflictKind.invitationInvalid => l10n.invitationInvalid,
    ConflictKind.invitationRevoked => l10n.invitationRevoked,
    ConflictKind.invitationAlreadyAccepted => l10n.invitationAlreadyAccepted,
    ConflictKind.invitationExpired => l10n.invitationExpired,
    ConflictKind.invitationEmailMismatch => l10n.invitationEmailMismatch,
    ConflictKind.invitationDeclined => l10n.invitationDeclined,
    ConflictKind.invitationEmailNotConfirmed =>
      l10n.invitationEmailNotConfirmed,
    ConflictKind.invitationDuplicatePending => l10n.inviteDuplicatePending,
    ConflictKind.teamAlreadyLinked => l10n.appErrorTeamAlreadyLinked,
    ConflictKind.linkRequestPending => l10n.appErrorLinkRequestPending,
    ConflictKind.linkRequestNotPending => l10n.appErrorLinkRequestNotPending,
    ConflictKind.teamNotLinked => l10n.appErrorTeamNotLinked,
    ConflictKind.teamProfileNotFound => l10n.appErrorTeamProfileNotFound,
    ConflictKind.notAStatisticianEntry => l10n.appErrorStaffNotStatistician,
    ConflictKind.staffAlreadyLinked => l10n.appErrorStaffAlreadyLinked,
    ConflictKind.staffNotLinked => l10n.appErrorStaffNotLinked,
    ConflictKind.statsUserNotFound => l10n.statsAccessUserNotFound,
    ConflictKind.statsAlreadyHasAccess => l10n.statsAccessAlreadyHasAccess,
    ConflictKind.claimInvalid => l10n.staffLinkInvalid,
    ConflictKind.claimRateLimited => l10n.staffLinkRateLimited,
    ConflictKind.accountRoleRequired => l10n.accountRoleRequired,
    ConflictKind.roleNotAssignable => l10n.roleNotAssignable,
    ConflictKind.emailTaken => l10n.adminEmailTaken,
    ConflictKind.sameEmail => l10n.adminSameEmail,
    ConflictKind.noEmail => l10n.adminNoEmail,
    ConflictKind.duplicateTeamName ||
    ConflictKind.emailAlreadyRegistered ||
    ConflictKind.businessRuleViolation ||
    ConflictKind.matchAlreadyHasReferee ||
    ConflictKind.matchIsLive ||
    ConflictKind.statsWindowClosed ||
    ConflictKind.ownerRowLocked ||
    ConflictKind.teamLimitReached ||
    ConflictKind.teamRosterFull ||
    ConflictKind.lastTeamOwner ||
    ConflictKind.duplicateJerseyNumber ||
    ConflictKind.duplicateCaptain => l10n.errorConflict,
  };
}
