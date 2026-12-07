import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/app_error.dart';

/// Translates anything thrown by Supabase or the network into an [AppError].
///
/// Called by the services only; controllers never see the raw exception.
AppError mapError(Object e, StackTrace st) {
  if (e is AppError) return e;
  if (e is PostgrestException) return _fromPostgrest(e);
  if (e is AuthException) return _fromAuth(e);
  if (e is TimeoutException || _isSocketOrHttpClientError(e)) {
    return const Network();
  }
  return Unknown(e);
}

AppError _fromPostgrest(PostgrestException e) {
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

AppError _fromAuth(AuthException e) {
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
