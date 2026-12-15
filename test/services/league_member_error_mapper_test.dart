import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/services/error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// mapLeagueMemberRpcError (S122): the RPC messages decide, the rest goes to mapError.
void main() {
  AppError map(String code, String message) => mapLeagueMemberRpcError(
    PostgrestException(message: message, code: code),
    StackTrace.empty,
  );

  test('each named refusal maps to its kind', () {
    expect(
      map('P0002', 'user_not_found'),
      const Conflict(ConflictKind.userNotFound),
    );
    expect(
      map('P0001', 'already_member'),
      const Conflict(ConflictKind.alreadyMember),
    );
    expect(
      map('42501', 'owner_row_locked'),
      const Conflict(ConflictKind.ownerRowLocked),
    );
    expect(
      map('42501', 'rate_limited'),
      const Conflict(ConflictKind.rateLimited),
    );
  });

  test('a missing member row is NotFound', () {
    expect(map('P0002', 'member_not_found'), isA<NotFound>());
  });

  test('the owner-only and admin-only refusals are Forbidden', () {
    expect(map('42501', 'not_league_owner'), isA<Forbidden>());
    expect(map('42501', 'not_league_admin'), isA<Forbidden>());
    expect(map('42501', 'not_league_member'), isA<Forbidden>());
    expect(map('42501', 'owner_cannot_leave'), isA<Forbidden>());
    expect(map('42501', 'role_not_grantable'), isA<Forbidden>());
  });

  test('an unrelated P0001 is not already_member (business rule, the generic mapper)', () {
    expect(
      map('P0001', 'something_else'),
      const Conflict(ConflictKind.businessRuleViolation),
    );
  });
}
