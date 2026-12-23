import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_error_matchers.dart';

import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/services/error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

PostgrestException _pg(String? code, String message) =>
    PostgrestException(message: message, code: code);

final _stackTrace = StackTrace.current;

void main() {
  group(
    'mapStaffLinkRpcError (S108, error-codes.md statistician link rows)',
    () {
      test('not_a_statistician_entry is Conflict(notAStatisticianEntry)', () {
        expect(
          mapStaffLinkRpcError(
            _pg('P0001', 'not_a_statistician_entry'),
            _stackTrace,
          ),
          isConflict(ConflictKind.notAStatisticianEntry),
        );
      });

      test('already_linked is Conflict(staffAlreadyLinked)', () {
        expect(
          mapStaffLinkRpcError(_pg('P0001', 'already_linked'), _stackTrace),
          isConflict(ConflictKind.staffAlreadyLinked),
        );
      });

      test('not_linked is Conflict(staffNotLinked)', () {
        expect(
          mapStaffLinkRpcError(_pg('P0001', 'not_linked'), _stackTrace),
          isConflict(ConflictKind.staffNotLinked),
        );
      });

      test('not_team_manager and not_allowed (42501) are Forbidden', () {
        expect(
          mapStaffLinkRpcError(_pg('42501', 'not_team_manager'), _stackTrace),
          isA<Forbidden>(),
        );
        expect(
          mapStaffLinkRpcError(_pg('42501', 'not_allowed'), _stackTrace),
          isA<Forbidden>(),
        );
      });

      test('not_authenticated is Unauthenticated', () {
        expect(
          mapStaffLinkRpcError(_pg('42501', 'not_authenticated'), _stackTrace),
          isA<Unauthenticated>(),
        );
      });

      test('person_not_found (P0002) is NotFound', () {
        expect(
          mapStaffLinkRpcError(_pg('P0002', 'person_not_found'), _stackTrace),
          isA<NotFound>(),
        );
      });

      test('declaration_version_required (22023) is Unknown, a client bug', () {
        expect(
          mapStaffLinkRpcError(
            _pg('22023', 'declaration_version_required'),
            _stackTrace,
          ),
          isA<Unknown>(),
        );
      });
    },
  );

  group('staffClaimConflictFor (the returned claim answer)', () {
    test('invalid_or_expired_claim is claimInvalid', () {
      expect(
        staffClaimConflictFor('invalid_or_expired_claim'),
        ConflictKind.claimInvalid,
      );
    });

    test('rate_limited is claimRateLimited', () {
      expect(
        staffClaimConflictFor('rate_limited'),
        ConflictKind.claimRateLimited,
      );
    });

    test('an unknown key is null', () {
      expect(staffClaimConflictFor('something_else'), isNull);
    });
  });
}
