import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/services/supabase/supabase_invitation_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The invite-member status codes (S60) to AppError (S61). The body's `error` key decides 400 and 409.
void main() {
  AppError mapped(int status, Object? details) => mapInviteFunctionError(
    FunctionException(status: status, details: details),
    StackTrace.empty,
  );

  test('409 already_member is the already-member conflict', () {
    expect(
      mapped(409, {'error': 'already_member'}),
      const Conflict(ConflictKind.alreadyMember),
    );
  });

  test('409 duplicate_pending is the duplicate-pending conflict', () {
    expect(
      mapped(409, {'error': 'duplicate_pending'}),
      const Conflict(ConflictKind.invitationDuplicatePending),
    );
  });

  test('429 is rate limited whatever the body says', () {
    expect(
      mapped(429, {'error': 'rate_limited'}),
      const Conflict(ConflictKind.rateLimited),
    );
    expect(mapped(429, null), const Conflict(ConflictKind.rateLimited));
  });

  test('403 is Forbidden and 401 is Unauthenticated', () {
    expect(mapped(403, {'error': 'not_league_admin'}), const Forbidden());
    expect(mapped(401, {'error': 'unauthorized'}), const Unauthenticated());
  });

  test('400 invalid_email is a validation error on the email field', () {
    final error = mapped(400, {'error': 'invalid_email'});
    expect(error, isA<Validation>());
    expect((error as Validation).fieldErrors.containsKey('email'), isTrue);
  });

  test('other 400 codes, a 409 without a known key and a 500 are Unknown', () {
    expect(mapped(400, {'error': 'role_not_grantable'}), isA<Unknown>());
    expect(mapped(409, {'error': 'something_new'}), isA<Unknown>());
    expect(mapped(409, 'plain text body'), isA<Unknown>());
    expect(mapped(500, {'error': 'internal'}), isA<Unknown>());
  });

  test('a body that is not a map is read as no key', () {
    expect(mapped(409, ['already_member']), isA<Unknown>());
  });
}
