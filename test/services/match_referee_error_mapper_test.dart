import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/services/error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// mapMatchRefereeRpcError (S64): the S63 assignment messages to their kinds, the rest through mapError.
void main() {
  AppError map(String message, {String code = 'P0001'}) =>
      mapMatchRefereeRpcError(
        PostgrestException(message: message, code: code),
        StackTrace.empty,
      );

  test('the named refusals map to their conflict kinds', () {
    expect(map('not_a_referee'), const Conflict(ConflictKind.notAReferee));
    expect(
      map('match_already_has_referee'),
      const Conflict(ConflictKind.matchAlreadyHasReferee),
    );
    expect(map('match_is_live'), const Conflict(ConflictKind.matchIsLive));
    expect(
      map('match_already_started'),
      const Conflict(ConflictKind.matchAlreadyStarted),
    );
    expect(map('match_finished'), const Conflict(ConflictKind.matchFinished));
  });

  test('the owner-only refusal is Forbidden through mapError', () {
    expect(map('not_league_admin', code: '42501'), isA<Forbidden>());
  });

  test(
    'no active referee falls through to the generic business rule conflict',
    () {
      expect(
        map('no_active_referee'),
        const Conflict(ConflictKind.businessRuleViolation),
      );
    },
  );

  test('no session is Unauthenticated', () {
    expect(map('not_authenticated', code: '42501'), isA<Unauthenticated>());
  });
}
