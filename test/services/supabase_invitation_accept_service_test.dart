import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/invitation_acceptance.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/services/error_mapper.dart';
import 'package:game_grid/services/invitation_accept_service.dart';
import 'package:game_grid/services/supabase/supabase_invitation_accept_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/stub_http_server.dart';

/// SupabaseInvitationAcceptService (S62) on the loopback stub: the real PostgREST client, so the tests
/// assert the RPC request (path, body) and the mapped result.
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  String? currentUser = 'user-1';
  late InvitationAcceptService service;

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    currentUser = 'user-1';
    service = SupabaseInvitationAcceptService(
      provider: SupabaseProvider(client: client),
      currentUserId: () => currentUser,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  group('accept', () {
    test('calls accept_league_invitation with the token in the body', () async {
      server.reply = const StubReply(200, {
        'result': 'accepted',
        'league_id': 'league-1',
        'role': 'viewer',
      });

      await service.accept('raw-token');

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/rpc/accept_league_invitation');
      expect(request.body, {'p_token': 'raw-token'});
    });

    test('maps the accepted result to the league and the role', () async {
      server.reply = const StubReply(200, {
        'result': 'accepted',
        'league_id': 'league-1',
        'role': 'admin',
      });

      final result = await service.accept('raw-token');

      final value = (result as Ok).value;
      expect(value.leagueId, 'league-1');
      expect(value.role, LeagueRole.admin);
    });

    for (final entry in {
      'invalid_token': ConflictKind.invitationInvalid,
      'revoked': ConflictKind.invitationRevoked,
      'already_accepted': ConflictKind.invitationAlreadyAccepted,
      'expired': ConflictKind.invitationExpired,
      'email_mismatch': ConflictKind.invitationEmailMismatch,
    }.entries) {
      test('the ${entry.key} value is Conflict(${entry.value.name})', () async {
        server.reply = StubReply(200, {'error': entry.key});

        final result = await service.accept('raw-token');

        expect(result, isA<Err<InvitationAcceptance>>());
        expect(
          (result as Err).error,
          isA<Conflict>().having((c) => c.kind, 'kind', entry.value),
        );
      });
    }

    test('an unknown error value is Unknown and is not the token', () async {
      server.reply = const StubReply(200, {'error': 'something_new'});

      final result = await service.accept('raw-token');

      final error = (result as Err).error;
      expect(error, isA<Unknown>());
      expect(error.toString(), isNot(contains('raw-token')));
    });

    test('an empty token is refused with no request', () async {
      final result = await service.accept('');

      expect(
        (result as Err).error,
        isA<Conflict>().having(
          (c) => c.kind,
          'kind',
          ConflictKind.invitationInvalid,
        ),
      );
      expect(server.requests, isEmpty);
    });

    test('no user is Unauthenticated with no request', () async {
      currentUser = null;

      final result = await service.accept('raw-token');

      expect((result as Err).error, isA<Unauthenticated>());
      expect(server.requests, isEmpty);
    });

    test('the not_authenticated raise is Unauthenticated', () async {
      server.reply = const StubReply(400, {
        'code': '42501',
        'message': 'not_authenticated',
        'details': null,
        'hint': null,
      });

      final result = await service.accept('raw-token');

      expect((result as Err).error, isA<Unauthenticated>());
    });
  });

  group('mapInvitationRpcError', () {
    test('a not_authenticated PostgrestException is Unauthenticated', () {
      final error = mapInvitationRpcError(
        const PostgrestException(message: 'not_authenticated', code: '42501'),
        StackTrace.empty,
      );
      expect(error, isA<Unauthenticated>());
    });

    test('other errors go to the generic mapper', () {
      final error = mapInvitationRpcError(
        const PostgrestException(message: 'boom', code: '42501'),
        StackTrace.empty,
      );
      expect(error, isA<Forbidden>());
    });
  });

  group('invitationConflictFor', () {
    test('known keys map to their kinds', () {
      expect(
        invitationConflictFor('invalid_token'),
        ConflictKind.invitationInvalid,
      );
      expect(invitationConflictFor('revoked'), ConflictKind.invitationRevoked);
      expect(invitationConflictFor('nope'), isNull);
    });
  });
}
