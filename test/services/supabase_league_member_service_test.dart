import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/services/league_member_service.dart';
import 'package:game_grid/services/supabase/supabase_league_member_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// SupabaseLeagueMemberService (S58, S122) on the loopback stub: the real PostgREST client, so the
/// tests assert the actual RPC request (path, body) and the mapped result.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  String? currentUser = 'user-1';
  late LeagueMemberService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    currentUser = 'user-1';
    service = SupabaseLeagueMemberService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => currentUser,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('list', () {
    test('calls list_league_members with the league id', () async {
      server.reply = const StubReply(200, []);

      await service.list('league-1');

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/list_league_members');
      expect(request.body, {'p_league_id': 'league-1'});
    });

    test(
      'maps the rows to LeagueMember with name, joined time and email',
      () async {
        server.reply = StubReply(200, [
          {
            'user_id': 'user-1',
            'role': 'owner',
            'full_name': 'Olga',
            'email': 'owner@example.test',
            'joined_at': '2026-12-01T10:00:00.000Z',
          },
          {
            'user_id': 'user-2',
            'role': 'viewer',
            'full_name': null,
            'email': null,
            'joined_at': '2026-12-02T10:00:00.000Z',
          },
        ]);

        final members =
            (await service.list('league-1') as Ok<List<LeagueMember>>).value;

        expect(members, [
          LeagueMember(
            userId: 'user-1',
            role: LeagueRole.owner,
            fullName: 'Olga',
            email: 'owner@example.test',
            joinedAt: DateTime.utc(2026, 12, 1, 10),
          ),
          LeagueMember(
            userId: 'user-2',
            role: LeagueRole.viewer,
            joinedAt: DateTime.utc(2026, 12, 2, 10),
          ),
        ]);
        expect(members.last.email, isNull);
      },
    );

    test('an admin row without an email is accepted', () async {
      server.reply = StubReply(200, [
        {
          'user_id': 'user-2',
          'role': 'admin',
          'full_name': 'Adam',
          'email': null,
          'joined_at': null,
        },
      ]);

      final members =
          (await service.list('league-1') as Ok<List<LeagueMember>>).value;

      expect(members.single.email, isNull);
      expect(members.single.joinedAt, isNull);
    });

    test('an unknown role in a row is Unknown, not a fallback', () async {
      server.reply = StubReply(200, [
        {
          'user_id': 'user-1',
          'role': 'referee',
          'full_name': null,
          'email': null,
          'joined_at': null,
        },
      ]);

      final error = _errorOf(await service.list('league-1'));

      expect(error, isA<Unknown>());
      expect((error as Unknown).cause, isA<FormatException>());
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(_errorOf(await service.list('league-1')), isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });

    test('malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.list('abc')), isA<NotFound>());
    });

    test('a refused call (42501) is Forbidden', () async {
      server.reply = const StubReply(403, _pgrst42501);

      expect(_errorOf(await service.list('league-1')), isA<Forbidden>());
    });

    test('offline is Network', () async {
      final offlineClient = SupabaseClient('http://127.0.0.1:1', 'anon-key');
      addTearDown(offlineClient.dispose);
      final offline = SupabaseLeagueMemberService(
        provider: SupabaseProvider(client: offlineClient),
        currentUserId: () => 'user-1',
      );

      expect(_errorOf(await offline.list('league-1')), isA<Network>());
    });
  });

  group('addByEmail', () {
    test(
      'calls add_league_member_by_email with the email and the role',
      () async {
        server.reply = const StubReply(200, [
          {'result': 'added', 'user_id': 'user-2'},
        ]);

        final result = await service.addByEmail(
          'league-1',
          'viewer@example.test',
          LeagueRole.viewer,
        );

        final request = server.single();
        expect(request.method, 'POST');
        expect(request.path, '/rest/v1/rpc/add_league_member_by_email');
        expect(request.body, {
          'p_league_id': 'league-1',
          'p_email': 'viewer@example.test',
          'p_role': 'viewer',
        });
        expect(result, isA<Ok<void>>());
      },
    );

    test('result user_not_found is Conflict(userNotFound)', () async {
      server.reply = const StubReply(200, [
        {'result': 'user_not_found', 'user_id': null},
      ]);

      expect(
        _errorOf(
          await service.addByEmail(
            'league-1',
            'x@example.test',
            LeagueRole.admin,
          ),
        ),
        const Conflict(ConflictKind.userNotFound),
      );
    });

    test('result already_member is Conflict(alreadyMember)', () async {
      server.reply = const StubReply(200, [
        {'result': 'already_member', 'user_id': null},
      ]);

      expect(
        _errorOf(
          await service.addByEmail(
            'league-1',
            'a@example.test',
            LeagueRole.admin,
          ),
        ),
        const Conflict(ConflictKind.alreadyMember),
      );
    });

    test('rate_limited is Conflict(rateLimited)', () async {
      server.reply = const StubReply(403, _pgrstRateLimited);

      expect(
        _errorOf(
          await service.addByEmail(
            'league-1',
            'a@example.test',
            LeagueRole.admin,
          ),
        ),
        const Conflict(ConflictKind.rateLimited),
      );
    });

    test('not the owner (42501) is Forbidden', () async {
      server.reply = const StubReply(403, _pgrstNotOwner);

      expect(
        _errorOf(
          await service.addByEmail(
            'league-1',
            'a@example.test',
            LeagueRole.admin,
          ),
        ),
        isA<Forbidden>(),
      );
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(
        _errorOf(
          await service.addByEmail(
            'league-1',
            'a@example.test',
            LeagueRole.admin,
          ),
        ),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('changeRole', () {
    test(
      'calls change_league_member_role with league, user and role',
      () async {
        server.reply = const StubReply(200, []);

        final result = await service.changeRole(
          'league-1',
          'user-2',
          LeagueRole.admin,
        );

        final request = server.single();
        expect(request.method, 'POST');
        expect(request.path, '/rest/v1/rpc/change_league_member_role');
        expect(request.body, {
          'p_league_id': 'league-1',
          'p_user_id': 'user-2',
          'p_role': 'admin',
        });
        expect(result, isA<Ok<void>>());
      },
    );

    test('a non-member is NotFound (member_not_found)', () async {
      server.reply = const StubReply(400, _pgrstMemberNotFound);

      expect(
        _errorOf(
          await service.changeRole('league-1', 'nobody', LeagueRole.viewer),
        ),
        isA<NotFound>(),
      );
    });

    test('the owner row is Conflict(ownerRowLocked)', () async {
      server.reply = const StubReply(403, _pgrstOwnerRowLocked);

      expect(
        _errorOf(
          await service.changeRole('league-1', 'user-1', LeagueRole.viewer),
        ),
        const Conflict(ConflictKind.ownerRowLocked),
      );
    });

    test('a refused call (42501 not owner) is Forbidden', () async {
      server.reply = const StubReply(403, _pgrstNotOwner);

      expect(
        _errorOf(
          await service.changeRole('league-1', 'user-2', LeagueRole.admin),
        ),
        isA<Forbidden>(),
      );
    });

    test('malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(
        _errorOf(await service.changeRole('abc', 'user-2', LeagueRole.admin)),
        isA<NotFound>(),
      );
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(
        _errorOf(
          await service.changeRole('league-1', 'user-2', LeagueRole.admin),
        ),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('remove', () {
    test('calls remove_league_member with league and user', () async {
      server.reply = const StubReply(200, []);

      final result = await service.remove('league-1', 'user-2');

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/remove_league_member');
      expect(request.body, {'p_league_id': 'league-1', 'p_user_id': 'user-2'});
      expect(result, isA<Ok<void>>());
    });

    test('the owner row is Conflict(ownerRowLocked)', () async {
      server.reply = const StubReply(403, _pgrstOwnerRowLocked);

      expect(
        _errorOf(await service.remove('league-1', 'user-1')),
        const Conflict(ConflictKind.ownerRowLocked),
      );
    });

    test('a non-member is NotFound', () async {
      server.reply = const StubReply(400, _pgrstMemberNotFound);

      expect(
        _errorOf(await service.remove('league-1', 'nobody')),
        isA<NotFound>(),
      );
    });

    test('a refused call (42501) is Forbidden', () async {
      server.reply = const StubReply(403, _pgrstNotOwner);

      expect(
        _errorOf(await service.remove('league-1', 'user-2')),
        isA<Forbidden>(),
      );
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(
        _errorOf(await service.remove('league-1', 'user-2')),
        isA<Unauthenticated>(),
      );
      expect(server.requests, isEmpty);
    });
  });

  group('leave', () {
    test('calls leave_league with the league only (the caller is the database auth user)', () async {
      server.reply = const StubReply(200, []);

      final result = await service.leave('league-1');

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/leave_league');
      expect(request.body, {'p_league_id': 'league-1'});
      expect(result, isA<Ok<void>>());
    });

    test('the owner cannot leave (42501) is Forbidden', () async {
      server.reply = const StubReply(403, _pgrstOwnerCannotLeave);

      expect(_errorOf(await service.leave('league-1')), isA<Forbidden>());
    });

    test('not a member (42501) is Forbidden', () async {
      server.reply = const StubReply(403, _pgrstNotMember);

      expect(_errorOf(await service.leave('league-9')), isA<Forbidden>());
    });

    test('malformed league id (22P02) is NotFound', () async {
      server.reply = const StubReply(400, _pgrstBadUuid);

      expect(_errorOf(await service.leave('abc')), isA<NotFound>());
    });

    test('no user gives Unauthenticated and sends no request', () async {
      currentUser = null;

      expect(_errorOf(await service.leave('league-1')), isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });
  });
}

const Map<String, dynamic> _pgrstBadUuid = {
  'code': '22P02',
  'message': 'invalid input syntax for type uuid: "abc"',
  'details': null,
  'hint': null,
};

const Map<String, dynamic> _pgrst42501 = {
  'code': '42501',
  'message': 'permission denied for table league_members',
  'details': null,
  'hint': null,
};

const Map<String, dynamic> _pgrstMemberNotFound = {
  'code': 'P0002',
  'message': 'member_not_found',
  'details': null,
  'hint': null,
};
const Map<String, dynamic> _pgrstRateLimited = {
  'code': '42501',
  'message': 'rate_limited',
  'details': null,
  'hint': null,
};
const Map<String, dynamic> _pgrstOwnerRowLocked = {
  'code': '42501',
  'message': 'owner_row_locked',
  'details': null,
  'hint': null,
};
const Map<String, dynamic> _pgrstNotOwner = {
  'code': '42501',
  'message': 'not_league_owner',
  'details': null,
  'hint': null,
};
const Map<String, dynamic> _pgrstNotMember = {
  'code': '42501',
  'message': 'not_league_member',
  'details': null,
  'hint': null,
};
const Map<String, dynamic> _pgrstOwnerCannotLeave = {
  'code': '42501',
  'message': 'owner_cannot_leave',
  'details': null,
  'hint': null,
};

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
