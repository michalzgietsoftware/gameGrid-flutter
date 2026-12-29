import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/team_editor_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/roster_rules.dart';
import 'package:game_grid/models/team_person.dart';
import 'package:game_grid/models/team_profile.dart';
import 'package:game_grid/services/remote_config_service.dart';

import '../fakes/fake_remote_config_service.dart';
import '../fakes/fake_team_profile_service.dart';
import '../fakes/fake_team_roster_service.dart';

const _teamId = 'profile-1';
const _consentVersion = 'public-consent-2027-01';

TeamProfile _profile({TeamManagerRole role = TeamManagerRole.owner}) =>
    TeamProfile(
      id: _teamId,
      name: 'Aces',
      city: 'Kraków',
      description: 'Club team',
      isPublic: false,
      myRole: role,
    );

TeamPerson _person(
  String id,
  String first,
  String last, {
  List<TeamRole> roles = const [TeamRole.player],
  int? jersey,
  VolleyballPosition? position = VolleyballPosition.setter,
  DateTime? consentAt,
  String? consentVersion,
}) => TeamPerson(
  id: id,
  teamProfileId: _teamId,
  firstName: first,
  lastName: last,
  roles: roles,
  jerseyNumber: jersey,
  position: position,
  publicConsentAt: consentAt,
  consentTextVersion: consentVersion,
);

TeamPersonInput _input({
  String first = 'Ana',
  String last = 'Nowak',
  String? alias,
  List<TeamRole> roles = const [TeamRole.player],
  int? jersey = 7,
  VolleyballPosition? position = VolleyballPosition.setter,
  bool isMinor = false,
  int? birthYear,
  bool publicConsent = false,
  String? consentTextVersion,
}) => TeamPersonInput(
  firstName: first,
  lastName: last,
  alias: alias,
  roles: roles,
  jerseyNumber: jersey,
  position: position,
  isMinor: isMinor,
  birthYear: birthYear,
  publicConsent: publicConsent,
  consentTextVersion: consentTextVersion,
);

class _Fixture {
  _Fixture({
    TeamManagerRole role = TeamManagerRole.owner,
    List<TeamPerson>? people,
    int threshold = 15,
  }) : teams = FakeTeamProfileService(teams: [_profile(role: role)]),
       roster = FakeTeamRosterService(people: people),
       config = FakeRemoteConfigService()
         ..values[RemoteConfigKeys.minorAgeThreshold] = threshold;

  final FakeTeamProfileService teams;
  final FakeTeamRosterService roster;
  final FakeRemoteConfigService config;

  TeamEditorController controller() =>
      TeamEditorController(_teamId, teams, roster, config);
}

void main() {
  group('TeamEditorController', () {
    test('load reads the team, the roster and the minor threshold', () async {
      final fx = _Fixture(
        people: [
          _person('p1', 'Ana', 'Nowak', jersey: 7),
          _person(
            'h1',
            'Jan',
            'Kot',
            roles: const [TeamRole.headCoach],
            position: null,
          ),
        ],
        threshold: 12,
      );
      final controller = fx.controller();

      final states = <ViewState>[];
      controller.addListener(() => states.add(controller.state));
      await controller.load();

      expect(states, [ViewState.loading, ViewState.ready]);
      expect(controller.team?.name, 'Aces');
      expect(controller.players.map((p) => p.id), ['p1']);
      expect(controller.staff.map((p) => p.id), ['h1']);
      expect(controller.minorAgeThreshold, 12);
      expect(fx.config.recorder.calls.single.args, [
        RemoteConfigKeys.minorAgeThreshold,
        RemoteConfigKeys.minorAgeThresholdDefault,
      ]);
      controller.dispose();
    });

    test('a team the manager does not have is NotFound', () async {
      final fx = _Fixture(role: TeamManagerRole.manager);
      fx.teams.teams.clear();
      final controller = fx.controller();

      await controller.load();

      expect(controller.state, ViewState.error);
      expect(controller.error, isA<NotFound>());
      expect(controller.team, isNull);
      expect(fx.roster.recorder.countOf('list'), 0);
      controller.dispose();
    });

    test('players and staff lists are unmodifiable', () async {
      final fx = _Fixture(people: [_person('p1', 'Ana', 'Nowak', jersey: 7)]);
      final controller = fx.controller();
      await controller.load();
      expect(() => controller.players.clear(), throwsUnsupportedError);
      expect(() => controller.staff.clear(), throwsUnsupportedError);
      controller.dispose();
    });

    test(
      'S136: a person with a staff role is in staff, a player-only one is not',
      () async {
        final fx = _Fixture(
          people: [
            _person(
              'ps',
              'Ana',
              'Nowak',
              roles: const [TeamRole.player, TeamRole.statistician],
            ),
            _person(
              'pc',
              'Ewa',
              'Lis',
              roles: const [TeamRole.player, TeamRole.captain],
            ),
            _person(
              'h1',
              'Jan',
              'Kot',
              roles: const [TeamRole.headCoach],
              position: null,
            ),
          ],
        );
        final controller = fx.controller();
        await controller.load();

        // The service order is by last name (Kot, Lis, Nowak).
        expect(controller.players.map((p) => p.id), ['pc', 'ps']);
        expect(controller.staff.map((p) => p.id), ['h1', 'ps']);
        controller.dispose();
      },
    );

    test('saveDetails trims, and a blank city clears it', () async {
      final fx = _Fixture();
      final controller = fx.controller();
      await controller.load();

      final result = await controller.saveDetails(
        name: '  Aces Pro ',
        city: '   ',
        description: 'New text',
      );

      expect(result, isA<Ok<TeamProfile>>());
      final call = fx.teams.recorder.calls.lastWhere(
        (c) => c.method == 'update',
      );
      expect(call.method, 'update');
      expect(controller.team?.name, 'Aces Pro');
      expect(controller.team?.city, isNull);
      expect(controller.team?.description, 'New text');
      controller.dispose();
    });

    test('saveDetails with a null argument keeps the field', () async {
      final fx = _Fixture();
      final controller = fx.controller();
      await controller.load();

      await controller.saveDetails(description: 'Only this');

      expect(controller.team?.name, 'Aces');
      expect(controller.team?.city, 'Kraków');
      controller.dispose();
    });

    test(
      'saveDetails with a blank name is Validation and makes no call',
      () async {
        final fx = _Fixture();
        final controller = fx.controller();
        await controller.load();

        final result = await controller.saveDetails(name: '  ');

        final error = (result as Err<TeamProfile>).error as Validation;
        expect(error.fieldErrors, {'name': 'required'});
        expect(fx.teams.recorder.countOf('update'), 0);
        controller.dispose();
      },
    );

    test(
      'validate passes a valid player and flags a player without a number',
      () async {
        final fx = _Fixture();
        final controller = fx.controller();
        await controller.load();

        expect(controller.validate(_input()).isValid, isTrue);
        final missing = controller.validate(_input(jersey: null));
        expect(missing.violations, {RosterRule.playerFields});
        controller.dispose();
      },
    );

    test('validate reports a jersey taken by another person, not by the edited one', () async {
      final fx = _Fixture(people: [_person('p1', 'Ana', 'Nowak', jersey: 7)]);
      final controller = fx.controller();
      await controller.load();

      expect(controller.validate(_input(jersey: 7)).violations, {
        RosterRule.jerseyTaken,
      });
      expect(
        controller.validate(_input(jersey: 7), editingId: 'p1').isValid,
        isTrue,
      );
      controller.dispose();
    });

    test('validate reports a second captain', () async {
      final fx = _Fixture(
        people: [
          _person(
            'p1',
            'Ana',
            'Nowak',
            roles: const [TeamRole.player, TeamRole.captain],
            jersey: 7,
          ),
        ],
      );
      final controller = fx.controller();
      await controller.load();

      final violations = controller
          .validate(
            _input(
              first: 'Eva',
              jersey: 8,
              roles: const [TeamRole.player, TeamRole.captain],
            ),
          )
          .violations;
      expect(violations, {RosterRule.captainTaken});
      controller.dispose();
    });

    test('savePerson adds a valid person and refreshes the roster', () async {
      final fx = _Fixture();
      final controller = fx.controller();
      await controller.load();

      final result = await controller.savePerson(_input(first: '  Eva  '));

      expect(result, isA<Ok<TeamPerson>>());
      expect(fx.roster.recorder.countOf('add'), 1);
      expect(controller.players.map((p) => p.firstName), ['Eva']);
      controller.dispose();
    });

    test(
      'savePerson with a broken input is Validation and makes no call',
      () async {
        final fx = _Fixture();
        final controller = fx.controller();
        await controller.load();

        final result = await controller.savePerson(_input(roles: const []));

        final error = (result as Err<TeamPerson>).error as Validation;
        expect(error.fieldErrors.keys, contains(RosterRule.rolesRequired.name));
        expect(fx.roster.recorder.countOf('add'), 0);
        controller.dispose();
      },
    );

    test('savePerson on edit passes a freshly loaded row to update', () async {
      final consentAt = DateTime.utc(2026, 12, 1, 10);
      final stored = _person(
        'p1',
        'Ana',
        'Nowak',
        jersey: 7,
        consentAt: consentAt,
        consentVersion: _consentVersion,
      );
      final fx = _Fixture(people: [stored]);
      final controller = fx.controller();
      await controller.load();

      final result = await controller.savePerson(
        _input(
          first: 'Anna',
          publicConsent: true,
          consentTextVersion: _consentVersion,
        ),
        editingId: 'p1',
      );

      expect(result, isA<Ok<TeamPerson>>());
      final updateCall = fx.roster.recorder.calls.lastWhere(
        (c) => c.method == 'update',
      );
      expect(updateCall.args, ['p1']);
      // The unchanged consent keeps the stored attestation time.
      final stateAfter = fx.roster.people.single;
      expect(stateAfter.firstName, 'Anna');
      expect(stateAfter.publicConsentAt, consentAt);
      expect(controller.players.single.firstName, 'Anna');
      controller.dispose();
    });

    test('savePerson on edit of a person that is gone is NotFound', () async {
      final fx = _Fixture();
      final controller = fx.controller();
      await controller.load();

      final result = await controller.savePerson(_input(), editingId: 'gone');

      expect((result as Err<TeamPerson>).error, isA<NotFound>());
      expect(fx.roster.recorder.countOf('update'), 0);
      controller.dispose();
    });

    test('a minor never sends public consent', () async {
      final fx = _Fixture();
      final controller = fx.controller();
      await controller.load();

      await controller.savePerson(
        _input(
          isMinor: true,
          publicConsent: true,
          consentTextVersion: _consentVersion,
        ),
      );

      final saved = fx.roster.people.single;
      expect(saved.publicConsentAt, isNull);
      expect(saved.consentTextVersion, isNull);
      controller.dispose();
    });

    test('isMinorFor counts a person by age below the threshold', () async {
      final fx = _Fixture(threshold: 15);
      final controller = fx.controller();
      await controller.load();
      final now = DateTime.now().year;

      expect(
        controller.isMinorFor(_input(birthYear: now - 15), currentYear: now),
        isTrue,
      );
      expect(
        controller.isMinorFor(_input(birthYear: now - 16), currentYear: now),
        isFalse,
      );
      expect(
        controller.isMinorFor(_input(isMinor: true), currentYear: now),
        isTrue,
      );
      controller.dispose();
    });

    test('a server conflict is returned as its kind', () async {
      final fx = _Fixture();
      fx.roster.addError = const Conflict(ConflictKind.teamRosterFull);
      final controller = fx.controller();
      await controller.load();

      final result = await controller.savePerson(_input());

      expect(
        (result as Err<TeamPerson>).error,
        isA<Conflict>().having(
          (e) => e.kind,
          'kind',
          ConflictKind.teamRosterFull,
        ),
      );
      controller.dispose();
    });

    test(
      'a duplicate jersey from the server is returned as its kind',
      () async {
        final fx = _Fixture();
        fx.roster.updateError = const Conflict(
          ConflictKind.duplicateJerseyNumber,
        );
        fx.roster.people.add(_person('p1', 'Ana', 'Nowak', jersey: 7));
        final controller = fx.controller();
        await controller.load();

        final result = await controller.savePerson(
          _input(first: 'Eva', jersey: 8),
          editingId: 'p1',
        );

        expect(
          (result as Err<TeamPerson>).error,
          isA<Conflict>().having(
            (e) => e.kind,
            'kind',
            ConflictKind.duplicateJerseyNumber,
          ),
        );
        controller.dispose();
      },
    );

    test('deletePerson removes the person and refreshes the roster', () async {
      final fx = _Fixture(
        people: [
          _person('p1', 'Ana', 'Nowak', jersey: 7),
          _person('p2', 'Eva', 'Lis', jersey: 8),
        ],
      );
      final controller = fx.controller();
      await controller.load();

      final result = await controller.deletePerson('p1');

      expect(result, isA<Ok<void>>());
      expect(controller.players.map((p) => p.id), ['p2']);
      controller.dispose();
    });

    test('a failed roster refresh after a write keeps the list', () async {
      final fx = _Fixture(people: [_person('p1', 'Ana', 'Nowak', jersey: 7)]);
      final controller = fx.controller();
      await controller.load();
      fx.roster.listError = const Network();

      final result = await controller.deletePerson('p1');

      expect(result, isA<Ok<void>>());
      expect(controller.refreshError, isA<Network>());
      expect(controller.players, hasLength(1));
      controller.dispose();
    });
  });
}
