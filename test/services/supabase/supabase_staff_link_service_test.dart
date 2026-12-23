import 'package:flutter_test/flutter_test.dart';

import '../../helpers/app_error_matchers.dart';

import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/consent_texts.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/staff_link.dart';
import 'package:game_grid/models/team_person.dart';
import 'package:game_grid/services/supabase/supabase_team_roster_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:game_grid/services/team_roster_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/stub_http_server.dart';

/// The statistician link RPCs (S109 service methods over S108) on the loopback stub server.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late TeamRosterService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseTeamRosterService(
      provider: SupabaseProvider(client: client),
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('linkSelf', () {
    test('posts the person id and the declaration version', () async {
      server.reply = const StubReply(200, '');

      final result = await service.linkSelf('person-1', 'v1');

      expect(result, isA<Ok<void>>());
      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/link_staff_self');
      expect(request.body, {
        'p_person_id': 'person-1',
        'p_declaration_version': 'v1',
      });
    });

    test('already_linked is Conflict(staffAlreadyLinked)', () async {
      server.reply = StubReply(400, {
        'code': 'P0001',
        'message': 'already_linked',
        'details': null,
        'hint': null,
      });

      final result = await service.linkSelf('person-1', 'v1');

      expect(
        (result as Err<void>).error,
        isConflict(ConflictKind.staffAlreadyLinked),
      );
    });

    test('a malformed person id is NotFound', () async {
      server.reply = StubReply(400, {
        'code': '22P02',
        'message': 'invalid input syntax for type uuid: "x"',
        'details': null,
        'hint': null,
      });

      final result = await service.linkSelf('x', 'v1');

      expect((result as Err<void>).error, isA<NotFound>());
    });
  });

  group('createStaffLink', () {
    test('returns the token and expiry the RPC answers', () async {
      server.reply = const StubReply(200, {
        'token': 'abcdef0123456789abcdef0123456789',
        'expires_at': '2027-01-07T12:00:00+00:00',
      });

      final result = await service.createStaffLink('person-1');

      final link = (result as Ok<ClaimLink>).value;
      expect(link.token, 'abcdef0123456789abcdef0123456789');
      expect(link.expiresAt, DateTime.utc(2027, 1, 7, 12));
      expect(server.single().path, '/rest/v1/rpc/create_staff_link');
      expect(server.single().body, {'p_person_id': 'person-1'});
    });

    test('not_team_manager is Forbidden', () async {
      server.reply = StubReply(403, {
        'code': '42501',
        'message': 'not_team_manager',
        'details': null,
        'hint': null,
      });

      final result = await service.createStaffLink('person-1');

      expect((result as Err<ClaimLink>).error, isA<Forbidden>());
    });
  });

  group('claimStaffLink', () {
    test('returns the team name of the linked entry', () async {
      server.reply = const StubReply(200, {'team_name': 'Aces'});

      final result = await service.claimStaffLink('token-1', 'v1');

      expect((result as Ok<String>).value, 'Aces');
      final request = server.single();
      expect(request.path, '/rest/v1/rpc/claim_staff_link');
      expect(request.body, {
        'p_token': 'token-1',
        'p_declaration_version': 'v1',
      });
    });

    test('an invalid token answer is Conflict(claimInvalid)', () async {
      server.reply = const StubReply(200, {
        'error': 'invalid_or_expired_claim',
      });

      final result = await service.claimStaffLink('token-1', 'v1');

      expect(
        (result as Err<String>).error,
        isConflict(ConflictKind.claimInvalid),
      );
    });

    test('the rate limit answer is Conflict(claimRateLimited)', () async {
      server.reply = const StubReply(200, {'error': 'rate_limited'});

      final result = await service.claimStaffLink('token-1', 'v1');

      expect(
        (result as Err<String>).error,
        isConflict(ConflictKind.claimRateLimited),
      );
    });

    test(
      'an entry that already has an account raises already_linked',
      () async {
        server.reply = StubReply(400, {
          'code': 'P0001',
          'message': 'already_linked',
          'details': null,
          'hint': null,
        });

        final result = await service.claimStaffLink('token-1', 'v1');

        expect(
          (result as Err<String>).error,
          isConflict(ConflictKind.staffAlreadyLinked),
        );
      },
    );
  });

  group('unlinkStaff', () {
    test('posts the person id', () async {
      server.reply = const StubReply(200, '');

      final result = await service.unlinkStaff('person-1');

      expect(result, isA<Ok<void>>());
      expect(server.single().path, '/rest/v1/rpc/unlink_staff');
      expect(server.single().body, {'p_person_id': 'person-1'});
    });

    test('not_linked is Conflict(staffNotLinked)', () async {
      server.reply = StubReply(400, {
        'code': 'P0001',
        'message': 'not_linked',
        'details': null,
        'hint': null,
      });

      final result = await service.unlinkStaff('person-1');

      expect(
        (result as Err<void>).error,
        isConflict(ConflictKind.staffNotLinked),
      );
    });
  });

  group('myStaffLinks', () {
    test('maps the rows of the caller links', () async {
      server.reply = const StubReply(200, [
        {
          'person_id': 'person-1',
          'team_profile_id': 'team-1',
          'team_name': 'Aces',
          'user_linked_at': '2026-12-20T10:00:00+00:00',
          'is_active': false,
        },
      ]);

      final result = await service.myStaffLinks();

      final links = (result as Ok<List<StaffLink>>).value;
      expect(links.single.teamName, 'Aces');
      expect(links.single.isActive, isFalse);
      expect(server.single().path, '/rest/v1/rpc/my_staff_links');
    });
  });

  test(
    'the roster read selects user_id and keeps only the link flag',
    () async {
      server.reply = const StubReply(200, [
        {
          'id': 'person-1',
          'team_profile_id': 'team-1',
          'first_name': 'Ola',
          'last_name': 'Nowak',
          'alias': null,
          'height_cm': null,
          'gender': null,
          'birth_year': null,
          'is_minor': false,
          'roles': ['statistician'],
          'jersey_number': null,
          'position': null,
          'public_consent_at': null,
          'public_consent_by': null,
          'consent_text_version': null,
          'created_at': '2026-12-17T09:00:00+00:00',
          'updated_at': '2026-12-17T09:00:00+00:00',
          'user_id': 'a1b2c3d4-0000-0000-0000-000000000000',
        },
      ]);

      final result = await service.list('team-1');

      final people = (result as Ok<List<TeamPerson>>).value;
      expect(people.single.isAccountLinked, isTrue);
      expect(server.single().query['select'], contains('user_id'));
    },
  );

  test('the declaration version constant is the one the RPCs take', () {
    expect(
      StatisticianDeclaration.version,
      startsWith('statistician-declaration-'),
    );
  });

  group('peekStaffLink (S109 iteration 2)', () {
    test(
      'posts the token to peek_staff_link and returns the team name',
      () async {
        server.reply = const StubReply(200, {'team_name': 'Aces'});

        final result = await service.peekStaffLink('token-1');

        expect((result as Ok<String>).value, 'Aces');
        final request = server.single();
        expect(request.path, '/rest/v1/rpc/peek_staff_link');
        expect(request.body, {'p_token': 'token-1'});
      },
    );

    test('an invalid token answer is Conflict(claimInvalid)', () async {
      server.reply = const StubReply(200, {
        'error': 'invalid_or_expired_claim',
      });

      final result = await service.peekStaffLink('token-1');

      expect(
        (result as Err<String>).error,
        isConflict(ConflictKind.claimInvalid),
      );
    });

    test('the rate limit answer is Conflict(claimRateLimited)', () async {
      server.reply = const StubReply(200, {'error': 'rate_limited'});

      final result = await service.peekStaffLink('token-1');

      expect(
        (result as Err<String>).error,
        isConflict(ConflictKind.claimRateLimited),
      );
    });
  });
}
