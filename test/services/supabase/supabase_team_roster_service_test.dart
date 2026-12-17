import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team_person.dart';
import 'package:game_grid/services/supabase/supabase_team_roster_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:game_grid/services/team_roster_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/stub_http_server.dart';

/// The real PostgREST client on the loopback stub server: the tests assert the requests, including the
/// granted write columns (never id, public_consent_by, created_at or updated_at).
void main() {
  late StubHttpServer server;
  late SupabaseClient client;
  late TeamRosterService service;
  final now = DateTime.utc(2026, 12, 17, 9, 30);

  setUp(() async {
    server = StubHttpServer();
    await server.start();
    client = SupabaseClient(server.url, 'anon-key');
    service = SupabaseTeamRosterService(
      provider: SupabaseProvider(client: client),
      now: () => now,
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.stop();
  });

  const coach = TeamPersonInput(
    firstName: 'Anna',
    lastName: 'Kowalska',
    roles: [TeamRole.headCoach],
  );

  const player = TeamPersonInput(
    firstName: 'Ola',
    lastName: 'Nowak',
    alias: 'Ola',
    heightCm: 180,
    gender: PersonGender.female,
    birthYear: 2012,
    isMinor: true,
    roles: [TeamRole.player, TeamRole.captain],
    jerseyNumber: 7,
    position: VolleyballPosition.setter,
    publicConsent: true,
    consentTextVersion: 'consent-v1',
  );

  group('list', () {
    test('selects the explicit columns of the team, ordered by name', () async {
      server.reply = const StubReply(200, []);

      await service.list('profile-1');

      final request = server.single();
      expect(request.method, 'GET');
      expect(request.path, '/rest/v1/team_people');
      expect(request.query['select'], contains('public_consent_by'));
      expect(request.query['select'], isNot('*'));
      expect(request.query['team_profile_id'], 'eq.profile-1');
      expect(
        request.query['order'],
        'last_name.asc.nullslast,first_name.asc.nullslast',
      );
    });

    test('maps the rows to people', () async {
      server.reply = StubReply(200, [_personRow(id: 'person-1')]);

      final result = await service.list('profile-1');

      expect((result as Ok<List<TeamPerson>>).value.single.id, 'person-1');
    });

    test('malformed team id (22P02 uuid) is NotFound', () async {
      server.reply = const StubReply(400, {
        'code': '22P02',
        'message': 'invalid input syntax for type uuid: "abc"',
        'details': null,
        'hint': null,
      });

      expect(_errorOf(await service.list('abc')), isA<NotFound>());
    });
  });

  group('add', () {
    test('posts the team id and the granted columns, with null consent when not given', () async {
      server.reply = StubReply(201, _personRow(id: 'person-2'));

      await service.add('profile-1', coach);

      final request = server.single();
      expect(request.method, 'POST');
      expect(request.path, '/rest/v1/team_people');
      expect(request.body, {
        'team_profile_id': 'profile-1',
        'first_name': 'Anna',
        'last_name': 'Kowalska',
        'alias': null,
        'height_cm': null,
        'gender': null,
        'birth_year': null,
        'is_minor': false,
        'roles': ['head_coach'],
        'jersey_number': null,
        'position': null,
        'public_consent_at': null,
        'consent_text_version': null,
      });
    });

    test('a consent sends the server time and the text version, never the attester', () async {
      server.reply = StubReply(201, _personRow(id: 'person-3'));

      await service.add('profile-1', player);

      final body = server.single().body as Map<String, dynamic>;
      expect(body['public_consent_at'], now.toIso8601String());
      expect(body['consent_text_version'], 'consent-v1');
      expect(body['roles'], ['player', 'captain']);
      expect(body['position'], 'setter');
      expect(body['gender'], 'female');
      expect(body.containsKey('public_consent_by'), isFalse);
      expect(body.containsKey('id'), isFalse);
      expect(body.containsKey('created_at'), isFalse);
      expect(body.containsKey('updated_at'), isFalse);
    });

    test('the roster cap is Conflict(teamRosterFull)', () async {
      server.reply = const StubReply(400, {
        'code': 'P0001',
        'message': 'team_roster_full',
        'details': null,
        'hint': null,
      });

      final error = _errorOf(await service.add('profile-1', coach));

      expect((error as Conflict).kind, ConflictKind.teamRosterFull);
    });

    test('a second captain is Conflict(duplicateCaptain)', () async {
      server.reply = const StubReply(409, {
        'code': '23505',
        'message': 'duplicate key value violates unique constraint "team_people_one_captain"',
        'details': null,
        'hint': null,
      });

      final error = _errorOf(await service.add('profile-1', player));

      expect((error as Conflict).kind, ConflictKind.duplicateCaptain);
    });

    test(
      'a repeated jersey number is Conflict(duplicateJerseyNumber)',
      () async {
        server.reply = const StubReply(409, {
          'code': '23505',
          'message': 'duplicate key value violates unique constraint "team_people_jersey_unique"',
          'details': null,
          'hint': null,
        });

        final error = _errorOf(await service.add('profile-1', player));

        expect((error as Conflict).kind, ConflictKind.duplicateJerseyNumber);
      },
    );
  });

  group('update', () {
    test(
      'patches the granted columns by person id, without team_profile_id',
      () async {
        server.reply = StubReply(200, _personRow(id: 'person-2'));

        await service.update(_stored(id: 'person-2'), player);

        final request = server.single();
        expect(request.method, 'PATCH');
        expect(request.path, '/rest/v1/team_people');
        expect(request.query['id'], 'eq.person-2');
        final body = request.body as Map<String, dynamic>;
        expect(body.containsKey('team_profile_id'), isFalse);
        expect(body['jersey_number'], 7);
        expect(body['public_consent_at'], now.toIso8601String());
      },
    );

    test('withdrawal clears both consent fields', () async {
      server.reply = StubReply(200, _personRow(id: 'person-2'));

      await service.update(
        _stored(
          id: 'person-2',
          consentAt: DateTime.utc(2026, 12, 1),
          consentVersion: 'consent-v1',
        ),
        const TeamPersonInput(firstName: 'Ola', lastName: 'Nowak'),
      );

      final body = server.single().body as Map<String, dynamic>;
      expect(body['public_consent_at'], isNull);
      expect(body['consent_text_version'], isNull);
    });

    test('zero rows (hidden or missing) is NotFound', () async {
      server.reply = const StubReply(406, {
        'code': 'PGRST116',
        'message': 'JSON object requested, multiple (or no) rows returned',
        'details': 'The result contains 0 rows',
        'hint': null,
      });

      expect(
        _errorOf(await service.update(_stored(id: 'person-9'), coach)),
        isA<NotFound>(),
      );
    });
  });

  group('update consent', () {
    test('unchanged consent sends neither consent key, so the stamp and attester stay', () async {
      server.reply = StubReply(200, _personRow(id: 'person-2'));

      await service.update(
        _stored(
          id: 'person-2',
          consentAt: DateTime.utc(2026, 12, 1, 8, 15, 30, 123, 456),
          consentVersion: 'consent-v1',
        ),
        player,
      );

      final body = server.single().body as Map<String, dynamic>;
      expect(body.containsKey('public_consent_at'), isFalse);
      expect(body.containsKey('consent_text_version'), isFalse);
      expect(body['jersey_number'], 7);
    });

    test('a changed consent text version restamps the time and sends the new version', () async {
      server.reply = StubReply(200, _personRow(id: 'person-2'));

      await service.update(
        _stored(
          id: 'person-2',
          consentAt: DateTime.utc(2026, 12, 1),
          consentVersion: 'consent-v0',
        ),
        player,
      );

      final body = server.single().body as Map<String, dynamic>;
      expect(body['public_consent_at'], now.toIso8601String());
      expect(body['consent_text_version'], 'consent-v1');
    });
  });

  group('delete', () {
    test('sends a DELETE by id and returns Ok', () async {
      server.reply = const StubReply(200, [
        {'id': 'person-2'},
      ]);

      final result = await service.delete('person-2');

      final request = server.single();
      expect(request.method, 'DELETE');
      expect(request.path, '/rest/v1/team_people');
      expect(request.query['id'], 'eq.person-2');
      expect(result, isA<Ok<void>>());
    });

    test('zero rows deleted is NotFound', () async {
      server.reply = const StubReply(200, []);

      expect(_errorOf(await service.delete('person-2')), isA<NotFound>());
    });
  });

  test('a network failure is Network', () async {
    final offline = SupabaseClient('http://127.0.0.1:1', 'anon-key');
    addTearDown(offline.dispose);
    final offlineService = SupabaseTeamRosterService(
      provider: SupabaseProvider(client: offline),
    );

    expect(_errorOf(await offlineService.list('profile-1')), isA<Network>());
  });
}

Map<String, dynamic> _personRow({required String id}) => {
  'id': id,
  'team_profile_id': 'profile-1',
  'first_name': 'Anna',
  'last_name': 'Kowalska',
  'alias': null,
  'height_cm': null,
  'gender': null,
  'birth_year': null,
  'is_minor': false,
  'roles': ['head_coach'],
  'jersey_number': null,
  'position': null,
  'public_consent_at': null,
  'public_consent_by': null,
  'consent_text_version': null,
  'created_at': '2026-12-16T10:00:00+00:00',
  'updated_at': '2026-12-16T10:00:00+00:00',
};

TeamPerson _stored({
  required String id,
  DateTime? consentAt,
  String? consentVersion,
}) => TeamPerson(
  id: id,
  teamProfileId: 'profile-1',
  firstName: 'Ola',
  lastName: 'Nowak',
  publicConsentAt: consentAt,
  consentTextVersion: consentVersion,
);

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};
