import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/services/error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stands in for package:http ClientException, whose toString() starts with its class name.
class _FakeHttpClientException implements Exception {
  @override
  String toString() => 'ClientException: connection reset';
}

PostgrestException _pg(String? code, [String message = 'boom']) =>
    PostgrestException(message: message, code: code);

final _stackTrace = StackTrace.current;

void main() {
  group('mapWalkoverRpcError (S160)', () {
    final table = <String, Matcher>{
      'match_started': isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.matchAlreadyStarted,
      ),
      'match_finished': isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.matchFinished,
      ),
      'next_match_has_referee': isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.walkoverNextMatchAssigned,
      ),
      'not_a_walkover': isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.businessRuleViolation,
      ),
      'group_stage_locked': isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.businessRuleViolation,
      ),
      'knockout_result_locked': isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.businessRuleViolation,
      ),
      'invalid_winner': isA<Validation>().having(
        (e) => e.fieldErrors,
        'fields',
        {'winner': 'invalid'},
      ),
      'reason_required': isA<Validation>().having(
        (e) => e.fieldErrors,
        'fields',
        {'reason': 'required'},
      ),
      'reason_too_long': isA<Validation>().having(
        (e) => e.fieldErrors,
        'fields',
        {'reason': 'tooLong'},
      ),
      'not_league_admin': isA<Forbidden>(),
    };
    table.forEach((message, matcher) {
      test('$message maps to its AppError', () {
        final code = message == 'not_league_admin' ? '42501' : 'P0001';
        expect(mapWalkoverRpcError(_pg(code, message), _stackTrace), matcher);
      });
    });

    test('an unknown error falls back to mapError', () {
      expect(
        mapWalkoverRpcError(_pg('PGRST116'), _stackTrace),
        isA<NotFound>(),
      );
    });
  });

  // Table-driven: each thrown value and the AppError it must map to.
  final cases = <String, (Object, Matcher)>{
    'postgres 23505 unique violation': (
      _pg('23505'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.duplicateTeamName,
      ),
    ),
    'postgres 42501 insufficient privilege': (_pg('42501'), isA<Forbidden>()),
    'postgres 42501 is also used for RLS rejections': (
      _pg(null, 'new row violates row-level security policy'),
      isA<Forbidden>(),
    ),
    'PostgREST PGRST116 no rows': (_pg('PGRST116'), isA<NotFound>()),
    'postgres P0001 trigger exception': (
      _pg('P0001', 'total sets must be between 3 and 5'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.businessRuleViolation,
      ),
    ),
    'unrecognised postgres code': (_pg('XX000'), isA<Unknown>()),
    'auth 400 bad request': (
      const AuthException('Invalid input', statusCode: '400'),
      isA<Validation>().having((e) => e.message, 'message', 'Invalid input'),
    ),
    'auth 422 unprocessable': (
      const AuthException('Weak password', statusCode: '422'),
      isA<Validation>(),
    ),
    'auth 401 unauthorized': (
      const AuthException('Bad token', statusCode: '401'),
      isA<Unauthenticated>(),
    ),
    'auth 403 forbidden': (
      const AuthException('Not allowed', statusCode: '403'),
      isA<Forbidden>(),
    ),
    'auth 500 server error': (
      const AuthException('Oops', statusCode: '500'),
      isA<Unknown>(),
    ),
    'auth without status code': (const AuthException('Oops'), isA<Unknown>()),
    'socket failure': (const SocketException('no route'), isA<Network>()),
    'http client failure': (_FakeHttpClientException(), isA<Network>()),
    'timeout': (TimeoutException('slow'), isA<Network>()),
    'anything else': (StateError('bad state'), isA<Unknown>()),
    'already an AppError passes through': (const NotFound(), isA<NotFound>()),
    // S96: team profiles (S92), roster (S93) and team links (S94)
    'P0001 team_limit_reached': (
      _pg('P0001', 'team_limit_reached'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.teamLimitReached,
      ),
    ),
    'P0001 team_roster_full': (
      _pg('P0001', 'team_roster_full'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.teamRosterFull,
      ),
    ),
    'last_team_owner (42501) is a conflict, not Forbidden': (
      _pg('42501', 'last_team_owner'),
      isA<Conflict>().having((e) => e.kind, 'kind', ConflictKind.lastTeamOwner),
    ),
    '23505 on team_people_jersey_unique': (
      _pg(
        '23505',
        'duplicate key value violates unique constraint "team_people_jersey_unique"',
      ),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.duplicateJerseyNumber,
      ),
    ),
    '23505 on team_people_one_captain': (
      _pg(
        '23505',
        'duplicate key value violates unique constraint "team_people_one_captain"',
      ),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.duplicateCaptain,
      ),
    ),
    'an unrelated 23505 is still duplicateTeamName': (
      _pg(
        '23505',
        'duplicate key value violates unique constraint "teams_league_name_key"',
      ),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.duplicateTeamName,
      ),
    ),
    'not_authenticated (42501) is Unauthenticated': (
      _pg('42501', 'not_authenticated'),
      isA<Unauthenticated>(),
    ),
    'P0002 missing row (team_not_found) is NotFound': (
      _pg('P0002', 'team_not_found'),
      isA<NotFound>(),
    ),
    'other link P0001 stays the generic business rule conflict': (
      _pg('P0001', 'link_request_unknown_refusal'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.businessRuleViolation,
      ),
    ),
    '42501 team_profile_immutable stays Forbidden': (
      _pg('42501', 'team_profile_immutable'),
      isA<Forbidden>(),
    ),
    'P0001 team_already_linked': (
      _pg('P0001', 'team_already_linked'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.teamAlreadyLinked,
      ),
    ),
    'P0001 link_request_pending': (
      _pg('P0001', 'link_request_pending'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.linkRequestPending,
      ),
    ),
    'P0001 link_request_not_pending': (
      _pg('P0001', 'link_request_not_pending'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.linkRequestNotPending,
      ),
    ),
    'P0001 team_not_linked': (
      _pg('P0001', 'team_not_linked'),
      isA<Conflict>().having((e) => e.kind, 'kind', ConflictKind.teamNotLinked),
    ),
    'S140 team_declined (P0001) is a business rule': (
      _pg('P0001', 'team_declined'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.businessRuleViolation,
      ),
    ),
    'S140 team_profile_mismatch (P0001) is a business rule': (
      _pg('P0001', 'team_profile_mismatch'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.businessRuleViolation,
      ),
    ),
    'S140 duplicate_team_name (P0001) is a duplicate name': (
      _pg('P0001', 'duplicate_team_name'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.duplicateTeamName,
      ),
    ),
    'S140 league_not_planned (42501) is a league state conflict': (
      _pg('42501', 'league_not_planned'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.leagueStateForbidsTeamChange,
      ),
    ),
    'S140 team_name_required (P0001) is a name validation': (
      _pg('P0001', 'team_name_required'),
      isA<Validation>().having((e) => e.fieldErrors, 'fieldErrors', {
        'name': 'required',
      }),
    ),
    'S140 team_name_too_long (P0001) is a name validation': (
      _pg('P0001', 'team_name_too_long'),
      isA<Validation>().having((e) => e.fieldErrors, 'fieldErrors', {
        'name': 'tooLong',
      }),
    ),
    'S140 league_not_found (P0002) is NotFound': (
      _pg('P0002', 'league_not_found'),
      isA<NotFound>(),
    ),
    'P0001 team_profile_not_found': (
      _pg('P0001', 'team_profile_not_found'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.teamProfileNotFound,
      ),
    ),
    'S98 not_league_admin (42501) stays Forbidden': (
      _pg('42501', 'not_league_admin'),
      isA<Forbidden>(),
    ),
    'S98 not_team_manager (42501) stays Forbidden': (
      _pg('42501', 'not_team_manager'),
      isA<Forbidden>(),
    ),
    'S98 team_not_found (P0002) is NotFound': (
      _pg('P0002', 'team_not_found'),
      isA<NotFound>(),
    ),
    'a 23514 check violation stays Unknown (no kind yet)': (
      _pg(
        '23514',
        'new row for relation "team_people" violates check constraint',
      ),
      isA<Unknown>(),
    ),
  };

  for (final entry in cases.entries) {
    test('maps ${entry.key}', () {
      final (input, expected) = entry.value;
      expect(mapError(input, _stackTrace), expected);
    });
  }

  test('Unknown keeps the original cause', () {
    final cause = StateError('bad state');

    final mapped = mapError(cause, _stackTrace);

    expect(mapped, isA<Unknown>().having((e) => e.cause, 'cause', cause));
  });

  group('account roles (S138)', () {
    test('an RLS refusal of a league insert is accountRoleRequired', () {
      final error = PostgrestException(
        code: '42501',
        message:
            'new row violates row-level security policy for table "leagues"',
      );
      expect(
        mapAccountRoleInsertError(error, _stackTrace),
        const Conflict(ConflictKind.accountRoleRequired),
      );
    });

    test('other insert refusals keep the generic mapping', () {
      expect(
        mapAccountRoleInsertError(_pg('42501', 'not_allowed'), _stackTrace),
        const Forbidden(),
      );
      expect(
        mapAccountRoleInsertError(_pg('23505', 'duplicate'), _stackTrace),
        const Conflict(ConflictKind.duplicateTeamName),
      );
    });

    test(
      'role_granted_by_admin of set_referee_capability is accountRoleRequired',
      () {
        expect(
          mapMatchRefereeRpcError(
            _pg('P0001', 'role_granted_by_admin'),
            _stackTrace,
          ),
          const Conflict(ConflictKind.accountRoleRequired),
        );
      },
    );
  });

  group('admin panel (S143)', () {
    test('not_admin (42501) is Forbidden', () {
      expect(
        mapAdminRpcError(_pg('42501', 'not_admin'), _stackTrace),
        const Forbidden(),
      );
    });

    test('role_not_assignable (P0001) is its own conflict kind', () {
      expect(
        mapAdminRpcError(_pg('P0001', 'role_not_assignable'), _stackTrace),
        const Conflict(ConflictKind.roleNotAssignable),
      );
    });

    test('other P0001 refusals stay a business rule violation', () {
      expect(
        mapAdminRpcError(_pg('P0001', 'something_else'), _stackTrace),
        const Conflict(ConflictKind.businessRuleViolation),
      );
    });

    test('an expired JWT is Unauthenticated', () {
      expect(
        mapAdminRpcError(_pg('PGRST301', 'JWT expired'), _stackTrace),
        const Unauthenticated(),
      );
    });
  });

  group('mapAdminRpcError, admin_update_full_name (S144)', () {
    test('full_name_required and full_name_too_long are field errors', () {
      expect(
        mapAdminRpcError(_pg('P0001', 'full_name_required'), _stackTrace),
        const Validation({'fullName': 'required'}, null),
      );
      expect(
        mapAdminRpcError(_pg('P0001', 'full_name_too_long'), _stackTrace),
        const Validation({'fullName': 'tooLong'}, null),
      );
    });

    test('no_user (P0002) is NotFound', () {
      expect(
        mapAdminRpcError(_pg('P0002', 'no_user'), _stackTrace),
        const NotFound(),
      );
    });
  });

  group('mapAdminAccountFunctionError (S144)', () {
    AppError mapped(int status, Object? details) =>
        mapAdminAccountFunctionError(
          FunctionException(status: status, details: details),
          _stackTrace,
        );

    test('the named refusals', () {
      expect(
        mapped(409, {'error': 'email_taken'}),
        const Conflict(ConflictKind.emailTaken),
      );
      expect(
        mapped(409, {'error': 'same_email'}),
        const Conflict(ConflictKind.sameEmail),
      );
      expect(
        mapped(409, {'error': 'no_email'}),
        const Conflict(ConflictKind.noEmail),
      );
      expect(
        mapped(400, {'error': 'invalid_email'}),
        const Validation({'email': 'invalid'}, null),
      );
    });

    test('the statuses', () {
      expect(mapped(401, {'error': 'invalid_token'}), const Unauthenticated());
      expect(mapped(403, {'error': 'not_admin'}), const Forbidden());
      expect(mapped(404, {'error': 'no_user'}), const NotFound());
      expect(
        mapped(429, {'error': 'rate_limited'}),
        const Conflict(ConflictKind.rateLimited),
      );
    });

    test('anything else is Unknown', () {
      expect(mapped(500, {'error': 'internal'}), isA<Unknown>());
      expect(mapped(400, null), isA<Unknown>());
    });
  });

  group('invitationConflictFor (S59, S62, S142)', () {
    test('the S142 keys declined and email_not_confirmed have their kinds', () {
      expect(
        invitationConflictFor('declined'),
        ConflictKind.invitationDeclined,
      );
      expect(
        invitationConflictFor('email_not_confirmed'),
        ConflictKind.invitationEmailNotConfirmed,
      );
    });

    test('an unknown key has no kind (the caller reports it as Unknown)', () {
      expect(invitationConflictFor('decision_required'), isNull);
    });
  });
}
