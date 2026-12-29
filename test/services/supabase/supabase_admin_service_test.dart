import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/admin_audit_entry.dart';
import 'package:game_grid/models/admin_user.dart';
import 'package:game_grid/services/admin_service.dart';
import 'package:game_grid/services/supabase/supabase_admin_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/app_error_matchers.dart';
import '../../helpers/stub_http_server.dart';

/// SupabaseAdminService (S143) on the loopback stub: the RPC paths, the parameters, the mapped rows and the
/// error mapping.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late SupabaseAdminService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseAdminService(provider: SupabaseProvider(client: client));
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  const notAdmin = StubReply(403, {
    'code': '42501',
    'message': 'not_admin',
    'details': null,
    'hint': null,
  });

  group('searchUsers', () {
    test('calls admin_search_users and maps the rows', () async {
      server.reply = const StubReply(200, [
        {
          'user_id': 'u1',
          'email': 'ann@example.com',
          'full_name': 'Ann Lee',
          'email_confirmed': true,
          'created_at': '2026-12-01T10:00:00+00:00',
          'last_sign_in_at': '2026-12-20T08:30:00+00:00',
          'roles': ['organizer', 'future_role', 'platform_admin'],
        },
        {
          'user_id': 'u2',
          'email': 'bob@example.com',
          'full_name': null,
          'email_confirmed': false,
          'created_at': '2026-12-02T10:00:00+00:00',
          'last_sign_in_at': null,
          'roles': <String>[],
        },
      ]);

      final result = await service.searchUsers('an', limit: 20, offset: 40);

      final request = server.single();
      expect(request.path, '/rest/v1/rpc/admin_search_users');
      expect(request.body, {'p_query': 'an', 'p_limit': 20, 'p_offset': 40});
      final users = (result as Ok<List<AdminUser>>).value;
      expect(users, hasLength(2));
      expect(users[0].userId, 'u1');
      expect(users[0].fullName, 'Ann Lee');
      expect(users[0].emailConfirmed, isTrue);
      expect(users[0].createdAt, DateTime.utc(2026, 12, 1, 10));
      expect(users[0].lastSignInAt, DateTime.utc(2026, 12, 20, 8, 30));
      // an unknown role is skipped, not an error
      expect(users[0].roles, {
        AccountRole.organizer,
        AccountRole.platformAdmin,
      });
      expect(users[1].fullName, isNull);
      expect(users[1].emailConfirmed, isFalse);
      expect(users[1].lastSignInAt, isNull);
      expect(users[1].roles, isEmpty);
    });

    test('not_admin maps to Forbidden', () async {
      server.reply = notAdmin;

      final result = await service.searchUsers('');

      expect((result as Err<List<AdminUser>>).error, isA<Forbidden>());
    });

    test('an expired JWT maps to Unauthenticated', () async {
      server.reply = const StubReply(401, {
        'code': 'PGRST301',
        'message': 'JWT expired',
        'details': null,
        'hint': null,
      });

      final result = await service.searchUsers('');

      expect((result as Err<List<AdminUser>>).error, isA<Unauthenticated>());
    });
  });

  group('setUserRole', () {
    for (final (answer, change) in [
      ('granted', RoleChange.granted),
      ('revoked', RoleChange.revoked),
      ('unchanged', RoleChange.unchanged),
    ]) {
      test('$answer maps to $change', () async {
        server.reply = StubReply(200, answer);

        final result = await service.setUserRole(
          'u1',
          AccountRole.teamOwner,
          on: true,
        );

        final request = server.single();
        expect(request.path, '/rest/v1/rpc/admin_set_user_role');
        expect(request.body, {
          'p_user_id': 'u1',
          'p_role': 'team_owner',
          'p_on': true,
        });
        expect(result, isOk<RoleChange>(change));
      });
    }

    test('no_user maps to NotFound', () async {
      server.reply = const StubReply(200, 'no_user');

      final result = await service.setUserRole(
        'u1',
        AccountRole.referee,
        on: false,
      );

      expect((result as Err<RoleChange>).error, isA<NotFound>());
    });

    test('role_not_assignable maps to its conflict kind', () async {
      server.reply = const StubReply(400, {
        'code': 'P0001',
        'message': 'role_not_assignable',
        'details': null,
        'hint': null,
      });

      final result = await service.setUserRole(
        'u1',
        AccountRole.platformAdmin,
        on: true,
      );

      expect(
        (result as Err<RoleChange>).error,
        isConflict(ConflictKind.roleNotAssignable),
      );
    });

    test('not_admin maps to Forbidden', () async {
      server.reply = notAdmin;

      final result = await service.setUserRole(
        'u1',
        AccountRole.organizer,
        on: true,
      );

      expect((result as Err<RoleChange>).error, isA<Forbidden>());
    });

    test('an unknown answer is Unknown', () async {
      server.reply = const StubReply(200, 'surprise');

      final result = await service.setUserRole(
        'u1',
        AccountRole.organizer,
        on: true,
      );

      expect((result as Err<RoleChange>).error, isA<Unknown>());
    });
  });

  group('auditEntries', () {
    test('calls admin_audit_entries and maps the rows', () async {
      server.reply = const StubReply(200, [
        {
          'id': 'a1',
          'created_at': '2026-12-29T09:00:00+00:00',
          'actor_email': 'admin@example.com',
          'action': 'role_granted',
          'target_email': 'ann@example.com',
          'details': {'role': 'referee'},
        },
        {
          'id': 'a2',
          'created_at': '2026-12-28T09:00:00+00:00',
          'actor_email': null,
          'action': 'role_revoked',
          'target_email': null,
          'details': {},
        },
      ]);

      final result = await service.auditEntries(limit: 10, offset: 10);

      final request = server.single();
      expect(request.path, '/rest/v1/rpc/admin_audit_entries');
      expect(request.body, {'p_limit': 10, 'p_offset': 10});
      final entries = (result as Ok<List<AdminAuditEntry>>).value;
      expect(entries, hasLength(2));
      expect(entries[0].actorEmail, 'admin@example.com');
      expect(entries[0].targetEmail, 'ann@example.com');
      expect(entries[0].action, 'role_granted');
      expect(entries[0].role, 'referee');
      expect(entries[0].createdAt, DateTime.utc(2026, 12, 29, 9));
      expect(entries[1].actorEmail, isNull);
      expect(entries[1].targetEmail, isNull);
      expect(entries[1].role, isNull);
    });

    test('not_admin maps to Forbidden', () async {
      server.reply = notAdmin;

      final result = await service.auditEntries();

      expect((result as Err<List<AdminAuditEntry>>).error, isA<Forbidden>());
    });
  });

  group('updateFullName (S144)', () {
    test('calls admin_update_full_name with the user and the name', () async {
      server.reply = const StubReply(200, <String, dynamic>{});

      final result = await service.updateFullName('u1', 'Ann Lee');

      final request = server.single();
      expect(request.path, '/rest/v1/rpc/admin_update_full_name');
      expect(request.body, {'p_user_id': 'u1', 'p_full_name': 'Ann Lee'});
      expect(result, isA<Ok<void>>());
    });

    for (final (message, field) in [
      ('full_name_required', 'required'),
      ('full_name_too_long', 'tooLong'),
    ]) {
      test('$message maps to the field error $field', () async {
        server.reply = StubReply(400, {
          'code': 'P0001',
          'message': message,
          'details': null,
          'hint': null,
        });

        final result = await service.updateFullName('u1', 'x');

        final error = (result as Err<void>).error;
        expect(error, isA<Validation>());
        expect((error as Validation).fieldErrors, {'fullName': field});
      });
    }

    test('not_admin maps to Forbidden and no_user to NotFound', () async {
      server.reply = notAdmin;
      expect(
        ((await service.updateFullName('u1', 'x')) as Err<void>).error,
        isA<Forbidden>(),
      );
      server.reply = const StubReply(404, {
        'code': 'P0002',
        'message': 'no_user',
        'details': null,
        'hint': null,
      });
      expect(
        ((await service.updateFullName('u1', 'x')) as Err<void>).error,
        isA<NotFound>(),
      );
    });
  });

  group('sendPasswordReset and changeEmail (S144)', () {
    test('sendPasswordReset invokes admin-account with the action', () async {
      server.reply = const StubReply(200, {});

      final result = await service.sendPasswordReset('u1');

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/functions/v1/admin-account');
      expect(request.body, {'action': 'send_password_reset', 'user_id': 'u1'});
      expect(result, isA<Ok<void>>());
    });

    test('changeEmail sends the new address', () async {
      server.reply = const StubReply(200, {});

      final result = await service.changeEmail('u1', 'new@example.com');

      expect(server.single().body, {
        'action': 'change_email',
        'user_id': 'u1',
        'email': 'new@example.com',
      });
      expect(result, isA<Ok<void>>());
    });

    for (final (status, key, matcher) in <(int, String, Matcher)>[
      (409, 'email_taken', isConflict(ConflictKind.emailTaken)),
      (409, 'same_email', isConflict(ConflictKind.sameEmail)),
      (409, 'no_email', isConflict(ConflictKind.noEmail)),
      (400, 'invalid_email', isA<Validation>()),
      (403, 'not_admin', isA<Forbidden>()),
      (404, 'no_user', isA<NotFound>()),
      (429, 'rate_limited', isConflict(ConflictKind.rateLimited)),
      (401, 'invalid_token', isA<Unauthenticated>()),
      (500, 'internal', isA<Unknown>()),
    ]) {
      test('$status $key maps to its AppError', () async {
        server.reply = StubReply(status, {'error': key});

        final reset = await service.sendPasswordReset('u1');
        final change = await service.changeEmail('u1', 'new@example.com');

        expect((reset as Err<void>).error, matcher);
        expect((change as Err<void>).error, matcher);
      });
    }
  });
}
