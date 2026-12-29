import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/team_form_controller.dart';
import 'package:game_grid/controllers/teams_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/models/team_profile_suggestion.dart';

import '../fakes/fake_supabase_helpers.dart';
import '../fakes/fake_team_link_service.dart';
import '../fakes/fake_team_service.dart';

/// The refresh after a suggestion pick (S98 fix): the list and the pending map are re-read after the
/// link request, so the badges show without a reload. Split from team_form_controller_test.dart.
void main() {
  group('refresh after the link request (S98 fix)', () {
    const profile = TeamProfileSuggestion(
      id: 'profile-1',
      name: 'Lions',
      hasManager: true,
    );

    /// One recorder for the team and the link service, so the call order is visible.
    (TeamsController, FakeTeamService, FakeTeamLinkService, CallRecorder)
    setUpShared({TeamLinkStatus status = TeamLinkStatus.pending}) {
      final recorder = CallRecorder();
      final fake = FakeTeamService(recorder: recorder);
      final links = FakeTeamLinkService(teams: fake, recorder: recorder)
        ..nextLinkStatus = status;
      final teams = TeamsController(fake, 'l1', links: links);
      return (teams, fake, links, recorder);
    }

    test(
      'a pending pick is re-read: the badge state is there, no reload',
      () async {
        final (teams, _, links, recorder) = setUpShared();
        await teams.load();
        final form = TeamFormController(teams, links: links);

        await form.submit(name: 'Lions', logoUrl: '', suggestion: profile);

        expect(teams.pendingByTeam.keys, ['team-1']);
        expect(teams.pendingByTeam['team-1']!.teamProfileId, 'profile-1');
        final methods = recorder.calls.map((c) => c.method).toList();
        final requestAt = methods.indexOf('addTeamWithLinkRequest');
        expect(methods.sublist(requestAt + 1), [
          'list',
          'pendingForLeague',
          'declinedForLeague',
        ]);
        teams.dispose();
      },
    );

    test(
      'a linked-at-once pick shows the team as linked after the refresh',
      () async {
        final (teams, _, links, recorder) = setUpShared(
          status: TeamLinkStatus.accepted,
        );
        await teams.load();
        final form = TeamFormController(teams, links: links);

        final outcome = await form.submit(
          name: 'Lions',
          logoUrl: '',
          suggestion: profile,
        );

        expect(outcome, TeamSubmitOutcome.saved);
        expect(form.linkOutcome, TeamLinkOutcome.linkedNow);
        expect(teams.teams.single.teamProfileId, 'profile-1');
        expect(teams.pendingByTeam, isEmpty);
        final methods = recorder.calls.map((c) => c.method).toList();
        expect(methods.sublist(methods.indexOf('addTeamWithLinkRequest') + 1), [
          'list',
          'pendingForLeague',
          'declinedForLeague',
        ]);
        teams.dispose();
      },
    );

    test('a refused add reads no list (nothing changed)', () async {
      final (teams, _, links, recorder) = setUpShared();
      links.addWithLinkError = const Conflict(ConflictKind.teamAlreadyLinked);
      await teams.load();
      final form = TeamFormController(teams, links: links);
      final callsBefore = recorder.calls.length;

      await form.submit(name: 'Lions', logoUrl: '', suggestion: profile);

      final methods = recorder.calls.skip(callsBefore).map((c) => c.method);
      expect(methods, ['addTeamWithLinkRequest']);
      teams.dispose();
    });

    test('cancelling right after the pick revokes the new request', () async {
      final (teams, _, links, _) = setUpShared();
      await teams.load();
      final form = TeamFormController(teams, links: links);
      await form.submit(name: 'Lions', logoUrl: '', suggestion: profile);

      final result = await teams.revokeRequest(teams.teams.single);

      expect(result, isA<Ok<void>>());
      expect(links.recorder.countOf('revoke'), 1);
      teams.dispose();
    });

    test('a plain add does not read the link state', () async {
      final (teams, _, links, recorder) = setUpShared();
      await teams.load();
      final form = TeamFormController(teams, links: links);
      final callsBefore = recorder.calls.length;

      await form.submit(name: 'Bears', logoUrl: '');

      final methods = recorder.calls.skip(callsBefore).map((c) => c.method);
      expect(methods, ['add', 'list', 'pendingForLeague', 'declinedForLeague']);
      expect(links.recorder.countOf('requestLink'), 0);
      teams.dispose();
    });
  });
}
