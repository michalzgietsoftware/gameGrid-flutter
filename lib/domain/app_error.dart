/// Typed failure vocabulary shared by services, controllers and pages.
///
/// Services translate Supabase errors into these (see `lib/services/error_mapper.dart`).
/// Pages switch on the sealed hierarchy and show localized text; they never show raw server messages.
sealed class AppError {
  const AppError();
}

/// No valid session, or the auth server rejected the credentials.
final class Unauthenticated extends AppError {
  const Unauthenticated();
}

/// The session is valid but the action is not allowed (RLS rejection or insufficient privileges).
final class Forbidden extends AppError {
  const Forbidden();
}

/// The row does not exist or is not visible to the caller.
final class NotFound extends AppError {
  const NotFound();
}

/// The request clashes with the current state or data; [kind] says which rule was hit.
final class Conflict extends AppError {
  const Conflict(this.kind);

  final ConflictKind kind;
}

/// The input was rejected. [fieldErrors] maps a field name to a message; [message] is a general message, or null.
final class Validation extends AppError {
  const Validation(this.fieldErrors, this.message);

  final Map<String, String> fieldErrors;
  final String? message;
}

/// The request never got a usable response (no connection, timeout).
final class Network extends AppError {
  const Network();
}

/// Anything the mapper does not recognise. [cause] is kept for logging and debugging only.
final class Unknown extends AppError {
  const Unknown(this.cause);

  final Object cause;
}

/// Business-rule conflicts the app distinguishes. Mirrors the legacy `errors.ts` classes.
enum ConflictKind {
  /// A team with the same name already exists in the league.
  duplicateTeamName,

  /// The league state (for example STARTED) does not allow changing teams.
  leagueStateForbidsTeamChange,

  /// The league is no longer PLANNED, so its start date may not change (S132, database guard
  /// `league_start_date_locked`).
  leagueStateForbidsStartDateChange,

  /// The league state does not allow deleting it.
  leagueStateForbidsDelete,

  /// The league state does not allow archiving it.
  leagueStateForbidsArchive,

  /// Too few teams to generate a schedule (minimum 4).
  notEnoughTeams,

  /// Too many teams to generate a schedule (maximum 30).
  tooManyTeams,

  /// The schedule cannot be regenerated because matches have already started or finished.
  scheduleAlreadyStarted,

  /// The chosen schedule window (dates, playing days, first match, slot) cannot hold all matches (S84).
  scheduleWindowInvalid,

  /// The row changed since the client read it.
  versionMismatch,

  /// Sign-up with an email that already has an account (S13). Reported by the auth service only.
  emailAlreadyRegistered,

  /// The requested status change is not a valid transition.
  invalidStatusTransition,

  /// A rule enforced by a database trigger or function was violated; details are in the server message, which is never shown to users.
  businessRuleViolation,

  /// The match already has a final result and the policy forbids overwriting it (S35, decision 0002).
  resultAlreadySubmitted,

  /// The referee claim token is invalid, expired, revoked, used or for another match (S86). The app
  /// never shows the reason: every cause gives the same value. SMYLE makes no claim call today.
  claimInvalid,

  /// Too many failed claims by one user on one match (S86, 5 in 10 minutes).
  claimRateLimited,

  /// Another user is already the active referee of the match (S86, one referee per match).
  matchAlreadyHasReferee,

  /// The user has not turned on the referee role, so cannot be assigned (S64, database `not_a_referee`).
  notAReferee,

  /// The match is live, so its referee cannot be removed (S64, database `match_is_live`).
  matchIsLive,

  /// The match has already started (S86, S160): an invite, a start or a walkover was refused.
  matchAlreadyStarted,

  /// Clearing a walkover was refused because the next knockout match has a pending or confirmed referee (S160).
  walkoverNextMatchAssigned,

  /// The match is not live (S86): a live-only action (push, submit, abort) was refused.
  matchNotStarted,

  /// The match is FINISHED (S86): no live write is possible any more.
  matchFinished,

  /// The pending result was already approved or rejected (S107, database `result_not_pending`).
  resultNotPending,

  /// The statistics flag may only change while live or in the 24 hours after the finish (S86).
  statsWindowClosed,

  /// No confirmed account has the e-mail address the owner typed (S122). Also an ambiguous address.
  userNotFound,

  /// The user is already a member of the league (S122).
  alreadyMember,

  /// The owner row cannot be changed or removed (S122). Also the owner's refusal to leave is 42501 without a kind.
  ownerRowLocked,

  /// The owner added too many members in the last hour (S122, 20 per hour).
  rateLimited,

  /// The invitation link does not match any invitation, so it is not valid (S62). Also an empty token.
  invitationInvalid,

  /// The invitation was cancelled by an owner or admin (S62).
  invitationRevoked,

  /// The invitation was already accepted (S62). A second accept of the same link lands here.
  invitationAlreadyAccepted,

  /// The invitation passed its expiry date (S62).
  invitationExpired,

  /// The signed-in account has another e-mail address than the invitation (S62).
  invitationEmailMismatch,

  /// The invitation was declined by the invitee (S142). A later answer is refused the same way.
  invitationDeclined,

  /// The account's e-mail is not confirmed, so the invitation cannot be answered by id (S142).
  invitationEmailNotConfirmed,

  /// An invitation to this address is already pending for the league (S60, 409 duplicate_pending).
  invitationDuplicatePending,

  /// The user already manages the maximum number of team profiles (S92, app_config
  /// `max_teams_per_manager`, database message `team_limit_reached`).
  teamLimitReached,

  /// The team profile already has the maximum number of people in its roster (S93, 40, database
  /// message `team_roster_full`).
  teamRosterFull,

  /// The only owner of a team profile tried to leave it (S92, database message `last_team_owner`).
  lastTeamOwner,

  /// Another person of the same roster already has this jersey number (S93, `team_people_jersey_unique`).
  duplicateJerseyNumber,

  /// Another person of the same roster is already the captain (S93, `team_people_one_captain`).
  duplicateCaptain,

  /// The league entry is already linked to a team profile (S94, database message `team_already_linked`).
  teamAlreadyLinked,

  /// The league entry already has a pending link request (S94, `link_request_pending`).
  linkRequestPending,

  /// The link request is no longer pending, so it cannot be answered or revoked (S94,
  /// `link_request_not_pending`).
  linkRequestNotPending,

  /// The league entry is not linked, so there is nothing to unlink (S94, `team_not_linked`).
  teamNotLinked,

  /// The team profile to link does not exist any more (S94, `team_profile_not_found`).
  teamProfileNotFound,

  /// The team entry does not have the statistician role, so no statistician link can be made (S108,
  /// database message `not_a_statistician_entry`).
  notAStatisticianEntry,

  /// The entry or the account already has a statistician link in this team (S108, `already_linked`).
  staffAlreadyLinked,

  /// The statistician entry is not linked to an account, so there is nothing to leave (S108, `not_linked`).
  staffNotLinked,

  /// No confirmed, not banned account has the e-mail address given to a statistics grant (S112, the
  /// `user_not_found` result of `grant_statistics_access`). Also an ambiguous address.
  statsUserNotFound,

  /// The person already reads the statistics through a role, or already holds the grant (S112, the
  /// `already_has_access` result of `grant_statistics_access`).
  statsAlreadyHasAccess,

  /// The signed-in account lacks the account role the action needs (S138, decision 0023): creating a
  /// league needs `organizer`, creating a team needs `team_owner`, and `role_granted_by_admin` refuses
  /// the referee role the user may not declare. Pages show "ask the administrator".
  accountRoleRequired,

  /// The admin panel cannot grant or revoke this role, `platform_admin` (S143, decision 0024, database
  /// message `role_not_assignable`). It is granted in the SQL editor only.
  roleNotAssignable,

  /// The new e-mail of an admin account change belongs to another account (S144, `email_taken`).
  emailTaken,

  /// The new e-mail of an admin account change is the current one (S144, `same_email`).
  sameEmail,

  /// The account of an admin password reset has no e-mail address (S144, `no_email`).
  noEmail,
}
