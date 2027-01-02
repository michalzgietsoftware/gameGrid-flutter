import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/app_error.dart';

/// Translates anything thrown by Supabase or the network into an [AppError].
///
/// Called by the services only; controllers never see the raw exception.
AppError mapError(Object e, StackTrace st) {
  if (e is AppError) return e;
  if (e is PostgrestException) return _fromPostgrest(e);
  if (e is AuthException) return _fromAuth(e);
  // A request past its timeout is aborted by TimedHttpClient (S52).
  if (e is TimeoutException ||
      e is http.RequestAbortedException ||
      _isSocketOrHttpClientError(e)) {
    return const Network();
  }
  return Unknown(e);
}

AppError _fromPostgrest(PostgrestException e) {
  // A JWT the server rejects (expired or invalid) ends the session (S52).
  if (e.code == 'PGRST301' || e.message.contains('JWT expired')) {
    return const Unauthenticated();
  }
  // Named refusals first: some share a code with others (23505 for every unique index, 42501 for RLS
  // and for the team rules), so the constraint or raise message decides.
  final named = _namedConflict(e);
  if (named != null) return named;
  switch (e.code) {
    // Unique violation. Only the unique indexes of the roster are named; any other index is a team name.
    case '23505':
      return const Conflict(ConflictKind.duplicateTeamName);
    // insufficient_privilege, also used for RLS rejections.
    case '42501':
      return const Forbidden();
    // PostgREST: a single-row request matched no rows.
    case 'PGRST116':
      return const NotFound();
    // raise exception from a trigger or function (for example validate_set_scores). The server message is
    // deliberately dropped: pages show localized text for the ConflictKind only.
    case 'P0001':
      return const Conflict(ConflictKind.businessRuleViolation);
    // A missing row raised by an RPC (S94: team_not_found, link_request_not_found).
    case 'P0002':
      return const NotFound();
  }
  if (e.message.contains('row-level security')) return const Forbidden();
  return Unknown(e);
}

/// The conflict named by the raise message or the unique constraint in [e], or null. Covers the team
/// profile (S92), roster (S93) and link (S94) refusals; the codes stay as the caller sees them. The
/// 42501 refusals of the link RPCs (not_league_admin, not_team_manager, not_allowed) stay Forbidden.
AppError? _namedConflict(PostgrestException e) {
  final message = e.message;
  if (message == 'not_authenticated') return const Unauthenticated();
  if (message == 'team_limit_reached') {
    return const Conflict(ConflictKind.teamLimitReached);
  }
  if (message == 'team_roster_full') {
    return const Conflict(ConflictKind.teamRosterFull);
  }
  if (message == 'last_team_owner') {
    return const Conflict(ConflictKind.lastTeamOwner);
  }
  if (message == 'team_already_linked') {
    return const Conflict(ConflictKind.teamAlreadyLinked);
  }
  if (message == 'link_request_pending') {
    return const Conflict(ConflictKind.linkRequestPending);
  }
  if (message == 'link_request_not_pending') {
    return const Conflict(ConflictKind.linkRequestNotPending);
  }
  if (message == 'team_not_linked') {
    return const Conflict(ConflictKind.teamNotLinked);
  }
  if (message == 'team_profile_not_found') {
    return const Conflict(ConflictKind.teamProfileNotFound);
  }
  // S140: the invitation entry refusals of add_team_with_link_request, renew and the schedule.
  if (message == 'team_name_required') {
    return const Validation({'name': 'required'}, null);
  }
  if (message == 'team_name_too_long') {
    return const Validation({'name': 'tooLong'}, null);
  }
  if (message == 'duplicate_team_name') {
    return const Conflict(ConflictKind.duplicateTeamName);
  }
  if (message == 'league_not_planned') {
    return const Conflict(ConflictKind.leagueStateForbidsTeamChange);
  }
  if (message == 'team_declined' || message == 'team_profile_mismatch') {
    return const Conflict(ConflictKind.businessRuleViolation);
  }
  if (e.code == '23505') {
    if (message.contains('team_people_jersey_unique')) {
      return const Conflict(ConflictKind.duplicateJerseyNumber);
    }
    if (message.contains('team_people_one_captain')) {
      return const Conflict(ConflictKind.duplicateCaptain);
    }
  }
  return null;
}

/// True for an invalid uuid (22P02 whose message names the uuid type). Such an id cannot name a row, so
/// the team services report it as NotFound. Other 22P02 errors (an unknown enum label) are not this.
bool isInvalidUuid(Object e) =>
    e is PostgrestException && e.code == '22P02' && e.message.contains('uuid');

/// Maps an error of a referee RPC (S86, rows of `agent_docs/error-codes.md` "Referee RPCs").
///
/// The referee RPCs raise with a plain message (`raise exception 'match_finished'`), not a distinct
/// code, so the message is read first. Anything else goes to [mapError]. `invalid_or_expired_claim` is
/// a returned JSON value, not an exception, so it is mapped by the caller that reads the result.
AppError mapRefereeRpcError(Object e, StackTrace st) {
  if (e is PostgrestException) {
    switch (e.message) {
      case 'not_authenticated':
        return const Unauthenticated();
      case 'not_league_owner':
      case 'not_match_referee':
        return const Forbidden();
      case 'claim_rate_limited':
        return const Conflict(ConflictKind.claimRateLimited);
      case 'match_already_has_referee':
        return const Conflict(ConflictKind.matchAlreadyHasReferee);
      case 'match_already_started':
        return const Conflict(ConflictKind.matchAlreadyStarted);
      case 'match_not_started':
        return const Conflict(ConflictKind.matchNotStarted);
      case 'match_finished':
        return const Conflict(ConflictKind.matchFinished);
      case 'stats_status_window_closed':
        return const Conflict(ConflictKind.statsWindowClosed);
      case 'invalid_result':
        return const Validation({
          'homeScore': 'invalidResult',
          'awayScore': 'invalidResult',
          'setScores': 'invalidResult',
        }, null);
      case 'invalid_stats_status':
        return const Validation({'status': 'invalidStatsStatus'}, null);
      // A payload the app should never send: a bug report, not a user message.
      case 'invalid_live_payload':
        return Unknown(e);
    }
  }
  return mapError(e, st);
}

/// Maps an error of the result approval RPCs (S107, S65 functions). Refusals are raised with a plain message:
/// `result_not_pending` is a conflict, `invalid_reject_reason` a business refusal; anything else (42501
/// `not_league_admin`, `not_authenticated`) goes to [mapError].
AppError mapResultProposalRpcError(Object e, StackTrace st) {
  if (e is PostgrestException) {
    switch (e.message) {
      case 'result_not_pending':
        return const Conflict(ConflictKind.resultNotPending);
      case 'invalid_reject_reason':
        return const Conflict(ConflictKind.businessRuleViolation);
    }
  }
  return mapError(e, st);
}

/// Maps an error of `record_walkover` and `clear_walkover` (S160). They raise with a plain message: `match_started`,
/// `match_finished`, `next_match_has_referee`, `not_a_walkover` and the S151 locks are conflicts, `invalid_winner`,
/// `reason_required` and `reason_too_long` validation errors; anything else (42501 `not_league_admin`,
/// `not_league_owner`) goes to [mapError].
AppError mapWalkoverRpcError(Object e, StackTrace st) {
  if (e is PostgrestException) {
    switch (e.message) {
      case 'match_started':
        return const Conflict(ConflictKind.matchAlreadyStarted);
      case 'match_finished':
        return const Conflict(ConflictKind.matchFinished);
      case 'next_match_has_referee':
        return const Conflict(ConflictKind.walkoverNextMatchAssigned);
      case 'not_a_walkover':
      case 'group_stage_locked':
      case 'knockout_result_locked':
        return const Conflict(ConflictKind.businessRuleViolation);
      case 'invalid_winner':
        return const Validation({'winner': 'invalid'}, null);
      case 'reason_required':
        return const Validation({'reason': 'required'}, null);
      case 'reason_too_long':
        return const Validation({'reason': 'tooLong'}, null);
    }
  }
  return mapError(e, st);
}

/// Maps an error of the tournament RPCs that S157 added (`generate_playoff_bracket`; S152 extends the list). They raise with a
/// plain message: `playoff_tie_blocks` (a tie includes a place 1 to N), `stage_not_ready`, `league_state_forbids_stage`,
/// `group_stage_locked` and `bracket_invalid` are business refusals (S152 and S156 may give them kinds of their own); anything
/// else (42501 `not_league_admin`, `not_authenticated`) goes to [mapError].
AppError mapTournamentRpcError(Object e, StackTrace st) {
  if (e is PostgrestException) {
    switch (e.message) {
      case 'playoff_tie_blocks':
      case 'stage_not_ready':
      case 'league_state_forbids_stage':
      case 'group_stage_locked':
      case 'bracket_invalid':
        return const Conflict(ConflictKind.businessRuleViolation);
    }
  }
  return mapError(e, st);
}

/// Maps an error of the referee assignment RPCs (S64, the S63 functions). They raise with a plain message,
/// so the message is read first; anything else goes to [mapError] (42501 becomes Forbidden).
AppError mapMatchRefereeRpcError(Object e, StackTrace st) {
  if (e is PostgrestException) {
    switch (e.message) {
      case 'not_a_referee':
        return const Conflict(ConflictKind.notAReferee);
      case 'match_already_has_referee':
        return const Conflict(ConflictKind.matchAlreadyHasReferee);
      case 'match_is_live':
        return const Conflict(ConflictKind.matchIsLive);
      case 'match_already_started':
        return const Conflict(ConflictKind.matchAlreadyStarted);
      case 'match_finished':
        return const Conflict(ConflictKind.matchFinished);
      case 'role_granted_by_admin':
        return const Conflict(ConflictKind.accountRoleRequired);
    }
  }
  return mapError(e, st);
}

/// Maps an error of the league insert, which needs the `organizer` account role (S137 policy `leagues_insert`).
/// Its only RLS condition is the role, as the client always sends the caller's own id, so the RLS refusal
/// (42501) becomes accountRoleRequired. Anything else goes to [mapError]. The team profile insert is not
/// mapped here: its policy also needs a confirmed e-mail, so the controller decides from the roles (S138).
AppError mapAccountRoleInsertError(Object e, StackTrace st) {
  if (e is PostgrestException &&
      e.code == '42501' &&
      e.message.contains('row-level security')) {
    return const Conflict(ConflictKind.accountRoleRequired);
  }
  return mapError(e, st);
}

/// Maps an error of an admin panel RPC (S143, `admin_search_users`, `admin_set_user_role`,
/// `admin_audit_entries`). `not_admin` (42501) is Forbidden through [mapError]; `role_not_assignable`
/// (P0001) names its kind so the panel can say that the role is granted in the database only.
///
/// S144 adds `admin_update_full_name`: `full_name_required` and `full_name_too_long` (P0001) are field errors,
/// `no_user` (P0002) is NotFound through [mapError].
AppError mapAdminRpcError(Object e, StackTrace st) {
  if (e is PostgrestException) {
    switch (e.message) {
      case 'role_not_assignable':
        return const Conflict(ConflictKind.roleNotAssignable);
      case 'full_name_required':
        return const Validation({'fullName': 'required'}, null);
      case 'full_name_too_long':
        return const Validation({'fullName': 'tooLong'}, null);
    }
  }
  return mapError(e, st);
}

/// Maps a failed `admin-account` call (S144, `agent_docs/error-codes.md`) to an [AppError]. The error key of the
/// body decides first (409 and 400 carry named refusals); then the status: 401 Unauthenticated, 403 Forbidden
/// (`not_admin`), 404 NotFound (`no_user`), 429 the rate limit. Nothing from the body is shown to the user.
AppError mapAdminAccountFunctionError(FunctionException e, StackTrace st) {
  final details = e.details;
  final key = details is Map && details['error'] is String
      ? details['error'] as String
      : null;
  switch (key) {
    case 'email_taken':
      return const Conflict(ConflictKind.emailTaken);
    case 'same_email':
      return const Conflict(ConflictKind.sameEmail);
    case 'invalid_email':
      return const Validation({'email': 'invalid'}, null);
    case 'no_email':
      return const Conflict(ConflictKind.noEmail);
  }
  switch (e.status) {
    case 401:
      return const Unauthenticated();
    case 403:
      return const Forbidden();
    case 404:
      return const NotFound();
    case 429:
      return const Conflict(ConflictKind.rateLimited);
  }
  return Unknown(e);
}

/// Maps an error of a league member RPC (S122). The RPCs share the codes 42501 and P0001, so the
/// message decides first; anything else goes to [mapError] (42501 becomes Forbidden).
/// `member_not_found` (P0002) is a row that is not there: NotFound.
AppError mapLeagueMemberRpcError(Object e, StackTrace st) {
  if (e is PostgrestException) {
    switch (e.message) {
      case 'user_not_found':
        return const Conflict(ConflictKind.userNotFound);
      case 'member_not_found':
        return const NotFound();
      case 'already_member':
        return const Conflict(ConflictKind.alreadyMember);
      case 'owner_row_locked':
        return const Conflict(ConflictKind.ownerRowLocked);
      case 'rate_limited':
        return const Conflict(ConflictKind.rateLimited);
    }
  }
  return mapError(e, st);
}

/// Maps the error of `accept_league_invitation` (S62). The RPC returns its refusals as a value
/// ([invitationConflictFor]); only a call without a user raises (42501 `not_authenticated`), which is
/// Unauthenticated here. Anything else goes to [mapError].
AppError mapInvitationRpcError(Object e, StackTrace st) {
  if (e is PostgrestException && e.message == 'not_authenticated') {
    return const Unauthenticated();
  }
  return mapError(e, st);
}

/// The conflict kind of an `{error: key}` value of `accept_league_invitation` (S59) or
/// `respond_league_invitation` (S142), or null for a key the app does not know.
ConflictKind? invitationConflictFor(String key) => switch (key) {
  'invalid_token' => ConflictKind.invitationInvalid,
  'revoked' => ConflictKind.invitationRevoked,
  'already_accepted' => ConflictKind.invitationAlreadyAccepted,
  'expired' => ConflictKind.invitationExpired,
  'email_mismatch' => ConflictKind.invitationEmailMismatch,
  'declined' => ConflictKind.invitationDeclined,
  'email_not_confirmed' => ConflictKind.invitationEmailNotConfirmed,
  _ => null,
};

/// Maps an error of the statistician link RPCs (S108: `link_staff_self`, `create_staff_link`,
/// `claim_staff_link`, `unlink_staff`, `my_staff_links`). The refusals are raised with a plain message,
/// so the message is read first: `already_linked` and `not_linked` (P0001) and `not_a_statistician_entry`
/// (P0001) get their kinds. `not_authenticated`, `not_team_manager` and `not_allowed` (42501),
/// `person_not_found` (P0002) and the rest go to [mapError]. A `declaration_version_required` (22023) is a
/// client bug and stays Unknown. The claim's `invalid_or_expired_claim` and `rate_limited` are returned
/// values, not errors: the service maps them with [staffClaimConflictFor].
AppError mapStaffLinkRpcError(Object e, StackTrace st) {
  if (e is PostgrestException) {
    switch (e.message) {
      case 'not_a_statistician_entry':
        return const Conflict(ConflictKind.notAStatisticianEntry);
      case 'already_linked':
        return const Conflict(ConflictKind.staffAlreadyLinked);
      case 'not_linked':
        return const Conflict(ConflictKind.staffNotLinked);
    }
  }
  return mapError(e, st);
}

/// The conflict kind of the `{error: key}` value of `claim_staff_link` (S108): an invalid, used, revoked
/// or expired token (also a missing role) is `claimInvalid`; five failed attempts in ten minutes is
/// `claimRateLimited`. Any other key is null.
ConflictKind? staffClaimConflictFor(String key) => switch (key) {
  'invalid_or_expired_claim' => ConflictKind.claimInvalid,
  'rate_limited' => ConflictKind.claimRateLimited,
  _ => null,
};

AppError _fromAuth(AuthException e) {
  // Auth wraps every transport failure, including a timed-out request, in a retryable fetch error
  // (S52): no usable response, same as a lost connection.
  if (e is AuthRetryableFetchException) return const Network();
  final status = int.tryParse(e.statusCode ?? '');
  switch (status) {
    case 400:
    case 422:
      return Validation(const {}, e.message);
    case 401:
      return const Unauthenticated();
    case 403:
      return const Forbidden();
  }
  return Unknown(e);
}

/// dart:io (SocketException) cannot be imported on Flutter web, and package:http (ClientException)
/// is not a direct dependency. Both are matched by the prefix of their toString(), which is a
/// literal string in their source and is not changed by minification.
bool _isSocketOrHttpClientError(Object e) {
  final text = e.toString();
  return text.startsWith('SocketException') ||
      text.startsWith('ClientException');
}

/// Maps an error of the statistics access RPCs (S112 over S110: `grant_statistics_access`,
/// `revoke_statistics_access`, `list_statistics_access`, `my_statistics_grants`,
/// `list_team_statistics_matches`). The refusals are raised with a plain message (`not_allowed`,
/// `not_authenticated`, `team_profile_not_found`, `grant_not_found`, `match_not_for_team`); the 42501 and
/// P0001/P0002 codes go to [mapError], only `not_authenticated` needs its own kind (42501 would be Forbidden).
/// The two grant answers `user_not_found` and `already_has_access` are returned values, not errors: the
/// service maps them with [statsGrantConflictFor].
AppError mapStatsAccessRpcError(Object e, StackTrace st) {
  if (e is PostgrestException && e.message == 'not_authenticated') {
    return const Unauthenticated();
  }
  return mapError(e, st);
}

/// The conflict kind of the `{error: key}` value of `grant_statistics_access` (S112), or null for a key
/// the app does not know.
ConflictKind? statsGrantConflictFor(String key) => switch (key) {
  'user_not_found' => ConflictKind.statsUserNotFound,
  'already_has_access' => ConflictKind.statsAlreadyHasAccess,
  _ => null,
};
