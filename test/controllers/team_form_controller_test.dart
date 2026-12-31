import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/team_form_controller.dart';
import 'package:game_grid/controllers/teams_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/validators/team_validators.dart';
import 'package:game_grid/models/team.dart';

import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/models/team_profile_suggestion.dart';

import '../fakes/fake_team_link_service.dart';
import '../fakes/fake_team_service.dart';

/// The arguments of the last recorded call to [method].
List<Object?> _argsOf(FakeTeamService fake, String method) =>
    fake.recorder.calls.lastWhere((c) => c.method == method).args;

Team _team(String id, String name, {String? logo}) =>
    Team(id: id, leagueId: 'l1', name: name, logoUrl: logo);

/// Holds the add or update until the test completes [gate].
class _GatedTeamService extends FakeTeamService {
  Completer<void>? gate;

  @override
  Future<Result<Team>> add(
    String leagueId, {
    required String name,
    String? logoUrl,
  }) async {
    await gate?.future;
    return super.add(leagueId, name: name, logoUrl: logoUrl);
  }
}

/// Builds the controller on [fake], loaded like the Teams tab does.
Future<TeamsController> _teamsOn(FakeTeamService fake) async {
  final teams = TeamsController(fake, 'l1');
  await teams.load();
  return teams;
}

void main() {
  group('create mode', () {
    test('trims the name and sends a null logo when it is empty', () async {
      final fake = FakeTeamService();
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams);

      final outcome = await form.submit(name: '  Lions  ', logoUrl: '   ');

      expect(outcome, TeamSubmitOutcome.saved);
      expect(_argsOf(fake, 'add'), ['l1', 'Lions', null]);
      expect(form.isEdit, isFalse);
    });

    test('sends the trimmed logo and refreshes the list', () async {
      final fake = FakeTeamService();
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams);

      await form.submit(
        name: 'Lions',
        logoUrl: ' https://example.com/lions.png ',
      );

      expect(_argsOf(fake, 'add'), [
        'l1',
        'Lions',
        'https://example.com/lions.png',
      ]);
      expect(teams.teams.map((t) => t.name), ['Lions']);
      expect(form.fieldErrors.isValid, isTrue);
      expect(form.bannerError, isNull);
    });

    test('invalid input is not sent and sets the field errors', () async {
      final fake = FakeTeamService();
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams);

      final outcome = await form.submit(name: '  ', logoUrl: 'not a url');

      expect(outcome, TeamSubmitOutcome.notSent);
      expect(fake.recorder.countOf('add'), 0);
      expect(form.fieldErrors.name, TeamFieldCode.required);
      expect(form.fieldErrors.logoUrl, TeamFieldCode.invalidUrl);
    });

    test('a name over 100 characters is too long, no call', () async {
      final fake = FakeTeamService();
      final form = TeamFormController(await _teamsOn(fake));

      await form.submit(name: 'a' * 101, logoUrl: '');

      expect(fake.recorder.countOf('add'), 0);
      expect(form.fieldErrors.name, TeamFieldCode.tooLong);
    });

    test(
      'a duplicate name is a field error, the list is not refreshed',
      () async {
        final fake = FakeTeamService(teams: [_team('t1', 'Lions')]);
        final teams = await _teamsOn(fake);
        final form = TeamFormController(teams);
        final listCallsBefore = fake.recorder.countOf('list');

        final outcome = await form.submit(name: 'Lions', logoUrl: '');

        expect(outcome, TeamSubmitOutcome.failed);
        expect(form.fieldErrors.name, TeamFieldCode.duplicate);
        expect(form.bannerError, isNull);
        expect(fake.recorder.countOf('list'), listCallsBefore);
      },
    );

    test(
      'another error is the banner and keeps the field errors clear',
      () async {
        final fake = FakeTeamService()..addError = const Network();
        final form = TeamFormController(await _teamsOn(fake));

        final outcome = await form.submit(name: 'Lions', logoUrl: '');

        expect(outcome, TeamSubmitOutcome.failed);
        expect(form.bannerError, isA<Network>());
        expect(form.fieldErrors.name, isNull);
      },
    );

    test('the banner is cleared by the next submit', () async {
      final fake = FakeTeamService()..addError = const Network();
      final form = TeamFormController(await _teamsOn(fake));
      await form.submit(name: 'Lions', logoUrl: '');

      fake.addError = null;
      await form.submit(name: 'Lions', logoUrl: '');

      expect(form.bannerError, isNull);
      expect(fake.recorder.countOf('add'), 2);
    });

    test('a second submit while the first is in flight is not sent', () async {
      final fake = _GatedTeamService()..gate = Completer<void>();
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams);

      final first = form.submit(name: 'Lions', logoUrl: '');
      expect(form.isSubmitting, isTrue);
      final second = await form.submit(name: 'Lions', logoUrl: '');
      expect(second, TeamSubmitOutcome.notSent);

      fake.gate!.complete();
      expect(await first, TeamSubmitOutcome.saved);
      expect(fake.recorder.countOf('add'), 1);
      expect(form.isSubmitting, isFalse);
    });
  });

  group('edit mode', () {
    test('a name change sends only the name', () async {
      final fake = FakeTeamService(
        teams: [_team('t1', 'Lions', logo: 'https://a.io/x.png')],
      );
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams, team: teams.teams.single);

      final outcome = await form.submit(
        name: 'Tigers',
        logoUrl: 'https://a.io/x.png',
      );

      expect(outcome, TeamSubmitOutcome.saved);
      expect(form.isEdit, isTrue);
      expect(_argsOf(fake, 'update'), ['t1', 'Tigers', null, false]);
      expect(teams.teams.single.name, 'Tigers');
    });

    test('a logo change sends only the logo', () async {
      final fake = FakeTeamService(teams: [_team('t1', 'Lions')]);
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams, team: teams.teams.single);

      await form.submit(name: 'Lions', logoUrl: 'https://a.io/new.png');

      expect(_argsOf(fake, 'update'), [
        't1',
        null,
        'https://a.io/new.png',
        false,
      ]);
    });

    test('an emptied logo clears it, and only when the team had one', () async {
      final fake = FakeTeamService(
        teams: [_team('t1', 'Lions', logo: 'https://a.io/x.png')],
      );
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams, team: teams.teams.single);

      await form.submit(name: 'Lions', logoUrl: '  ');

      expect(_argsOf(fake, 'update'), ['t1', null, null, true]);
      expect(teams.teams.single.logoUrl, isNull);
    });

    test('nothing changed closes without a request', () async {
      final fake = FakeTeamService(
        teams: [_team('t1', 'Lions', logo: 'https://a.io/x.png')],
      );
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams, team: teams.teams.single);
      final callsBefore = fake.recorder.calls.length;

      final outcome = await form.submit(
        name: '  Lions  ',
        logoUrl: ' https://a.io/x.png ',
      );

      expect(outcome, TeamSubmitOutcome.unchanged);
      expect(fake.recorder.calls.length, callsBefore);
    });

    test('a duplicate name when renaming is a field error', () async {
      final fake = FakeTeamService(
        teams: [_team('t1', 'Lions'), _team('t2', 'Tigers')],
      );
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams, team: teams.teams.first);

      final outcome = await form.submit(name: 'Tigers', logoUrl: '');

      expect(outcome, TeamSubmitOutcome.failed);
      expect(form.fieldErrors.name, TeamFieldCode.duplicate);
      expect(form.bannerError, isNull);
      expect(teams.teams.map((t) => t.name), ['Lions', 'Tigers']);
    });

    test('an update error other than a duplicate is the banner', () async {
      final fake = FakeTeamService(teams: [_team('t1', 'Lions')])
        ..updateError = const Network();
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams, team: teams.teams.single);

      final outcome = await form.submit(name: 'Tigers', logoUrl: '');

      expect(outcome, TeamSubmitOutcome.failed);
      expect(form.bannerError, isA<Network>());
      expect(form.fieldErrors.name, isNull);
    });

    test('an invalid logo in edit mode is not sent', () async {
      final fake = FakeTeamService(teams: [_team('t1', 'Lions')]);
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams, team: teams.teams.single);

      final outcome = await form.submit(name: 'Tigers', logoUrl: 'nope');

      expect(outcome, TeamSubmitOutcome.notSent);
      expect(form.fieldErrors.logoUrl, TeamFieldCode.invalidUrl);
      expect(fake.recorder.countOf('update'), 0);
    });
  });

  test('no notify after dispose', () async {
    final fake = _GatedTeamService()..gate = Completer<void>();
    final form = TeamFormController(await _teamsOn(fake));
    final pending = form.submit(name: 'Lions', logoUrl: '');
    form.dispose();
    fake.gate!.complete();

    expect(await pending, TeamSubmitOutcome.saved);
  });

  group('suggestion (S98)', () {
    const profile = TeamProfileSuggestion(
      id: 'profile-1',
      name: 'Lions',
      hasManager: true,
    );

    Future<(TeamFormController, FakeTeamService, FakeTeamLinkService)>
    setUpForm({FakeTeamLinkService? links}) async {
      final fake = FakeTeamService();
      final linkService = links ?? FakeTeamLinkService(teams: fake);
      final teams = await _teamsOn(fake);
      final form = TeamFormController(teams, links: linkService);
      return (form, fake, linkService);
    }

    test(
      'a suggestion pick adds the entry and its request in one call',
      () async {
        final (form, fake, links) = await setUpForm();

        final outcome = await form.submit(
          name: 'Lions',
          logoUrl: '',
          suggestion: profile,
        );

        expect(outcome, TeamSubmitOutcome.saved);
        expect(fake.recorder.countOf('add'), 0);
        expect(links.recorder.calls.single.method, 'addTeamWithLinkRequest');
        expect(links.recorder.calls.single.args, ['l1', 'Lions', 'profile-1']);
        expect(fake.teams.map((t) => t.name), ['Lions']);
      },
    );

    test('a team with a manager gives the pending outcome', () async {
      final links = FakeTeamLinkService()
        ..nextLinkStatus = TeamLinkStatus.pending;
      final (form, _, _) = await setUpForm(links: links);

      await form.submit(name: 'Lions', logoUrl: '', suggestion: profile);

      expect(form.linkOutcome, TeamLinkOutcome.pending);
    });

    test('a team without a manager is linked at once', () async {
      final links = FakeTeamLinkService()
        ..nextLinkStatus = TeamLinkStatus.accepted;
      final (form, _, _) = await setUpForm(links: links);

      final outcome = await form.submit(
        name: 'Lions',
        logoUrl: '',
        suggestion: profile,
      );

      expect(outcome, TeamSubmitOutcome.saved);
      expect(form.linkOutcome, TeamLinkOutcome.linkedNow);
    });

    test('a refused request saves nothing and sets the banner error', () async {
      final links = FakeTeamLinkService()
        ..addWithLinkError = const Conflict(ConflictKind.teamProfileNotFound);
      final (form, fake, _) = await setUpForm(links: links);

      final outcome = await form.submit(
        name: 'Lions',
        logoUrl: '',
        suggestion: profile,
      );

      expect(outcome, TeamSubmitOutcome.failed);
      expect(fake.teams, isEmpty);
      expect(form.linkOutcome, isNull);
      expect(form.bannerError, isA<Conflict>());
      expect(form.isSubmitting, isFalse);
    });

    test('a duplicate name is the name error and saves nothing', () async {
      final fake = FakeTeamService(
        teams: [Team(id: 't0', leagueId: 'l1', name: 'Lions')],
      );
      final links = FakeTeamLinkService(teams: fake);
      final form = TeamFormController(await _teamsOn(fake), links: links);

      final outcome = await form.submit(
        name: 'Lions',
        logoUrl: '',
        suggestion: profile,
      );

      expect(outcome, TeamSubmitOutcome.failed);
      expect(form.fieldErrors.name, TeamFieldCode.duplicate);
      expect(fake.teams.map((t) => t.id), ['t0']);
      expect(form.linkOutcome, isNull);
    });

    test('without a suggestion no link call is made', () async {
      final (form, _, links) = await setUpForm();

      await form.submit(name: 'Lions', logoUrl: '');

      expect(links.recorder.countOf('addTeamWithLinkRequest'), 0);
      expect(links.recorder.countOf('requestLink'), 0);
      expect(form.linkOutcome, isNull);
    });

    test('the suggestion name can differ from the typed name', () async {
      final (form, _, links) = await setUpForm();

      await form.submit(name: 'Lwy', logoUrl: '', suggestion: profile);

      expect(links.recorder.calls.single.args, ['l1', 'Lwy', 'profile-1']);
    });

    test('a new submit clears the previous link outcome', () async {
      final links = FakeTeamLinkService()
        ..nextLinkStatus = TeamLinkStatus.pending;
      final (form, _, _) = await setUpForm(links: links);
      await form.submit(name: 'Lions', logoUrl: '', suggestion: profile);
      expect(form.linkOutcome, TeamLinkOutcome.pending);

      await form.submit(name: 'Tigers', logoUrl: '');

      expect(form.linkOutcome, isNull);
    });

    test('edit mode ignores the suggestion', () async {
      final fake = FakeTeamService(
        teams: [Team(id: 't1', leagueId: 'l1', name: 'Lions')],
      );
      final links = FakeTeamLinkService();
      final teams = await _teamsOn(fake);
      final form = TeamFormController(
        teams,
        team: teams.teams.single,
        links: links,
      );

      final outcome = await form.submit(
        name: 'Tigers',
        logoUrl: '',
        suggestion: profile,
      );

      expect(outcome, TeamSubmitOutcome.saved);
      expect(links.recorder.countOf('requestLink'), 0);
      expect(form.linkOutcome, isNull);
    });
  });

  group('managesSuggestion (S165)', () {
    const managed = TeamProfileSuggestion(
      id: 'p1',
      name: 'Tigers',
      hasManager: true,
    );
    const unmanaged = TeamProfileSuggestion(
      id: 'p2',
      name: 'Lions',
      hasManager: true,
    );
    const noManager = TeamProfileSuggestion(
      id: 'p1',
      name: 'Tigers',
      hasManager: false,
    );

    Future<(TeamFormController, FakeTeamLinkService)> build() async {
      final links = FakeTeamLinkService()..managedProfileIds.add('p1');
      final form = TeamFormController(
        await _teamsOn(FakeTeamService()),
        links: links,
      );
      return (form, links);
    }

    test('true for a managed profile, false for an unmanaged one', () async {
      final (form, _) = await build();

      expect(await form.managesSuggestion(managed), isTrue);
      expect(await form.managesSuggestion(unmanaged), isFalse);
    });

    test('false without a link service', () async {
      final form = TeamFormController(await _teamsOn(FakeTeamService()));

      expect(await form.managesSuggestion(managed), isFalse);
    });

    test('false without a manager, and no read is made', () async {
      final (form, links) = await build();

      expect(await form.managesSuggestion(noManager), isFalse);
      expect(links.recorder.countOf('managesTeam'), 0);
    });

    test('false when the read fails', () async {
      final (form, links) = await build();
      links.managesError = const Network();

      expect(await form.managesSuggestion(managed), isFalse);
    });
  });
}
