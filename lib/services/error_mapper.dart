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
  switch (e.code) {
    // Unique violation. Placeholder kind: the schema has no team-name constraint yet, see agent_docs/error-codes.md.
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
  }
  if (e.message.contains('row-level security')) return const Forbidden();
  return Unknown(e);
}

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

/// The conflict kind of an `{error: key}` value of `accept_league_invitation` (S59), or null for a key
/// the app does not know.
ConflictKind? invitationConflictFor(String key) => switch (key) {
  'invalid_token' => ConflictKind.invitationInvalid,
  'revoked' => ConflictKind.invitationRevoked,
  'already_accepted' => ConflictKind.invitationAlreadyAccepted,
  'expired' => ConflictKind.invitationExpired,
  'email_mismatch' => ConflictKind.invitationEmailMismatch,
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
