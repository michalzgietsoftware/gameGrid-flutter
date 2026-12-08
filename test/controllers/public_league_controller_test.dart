import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/public_league_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';

import '../fakes/fake_league_service.dart';
import '../fakes/fake_match_service.dart';
import '../fakes/fake_team_service.dart';

League _league({
  String id = 'l1',
  bool isPublic = true,
  String userId = 'owner',
}) => League(
  id: id,
  userId: userId,
  name: 'Summer Cup',
  seasonName: 'Season 2027',
  status: LeagueStatus.started,
  startDate: DateTime.utc(2027, 3, 1, 12),
  isPublic: isPublic,
  createdAt: DateTime.utc(2026, 1, 1, 12),
  updatedAt: DateTime.utc(2026, 1, 1, 12),
  version: 1,
);

Match _match(String id) => Match(
  id: id,
  scheduledAt: DateTime.utc(2027, 3, 6, 17),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 't1', name: 'Red Hawks'),
  awayTeam: const MatchTeam(id: 't2', name: 'Blue Foxes'),
);

PublicLeagueController _controller({
  required FakeLeagueService leagues,
  FakeTeamService? teams,
  FakeMatchService? matches,
  String? viewer,
  String leagueId = 'l1',
}) => PublicLeagueController(
  leagues,
  teams ?? FakeTeamService(),
  matches ?? FakeMatchService(),
  leagueId,
  currentUserId: () => viewer,
);

void main() {
  group('PublicLeagueController load', () {
    test('a public league loads for a signed-out visitor', () async {
      final leagues = FakeLeagueService(leagues: [_league()]);
      final controller = _controller(leagues: leagues);

      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.league?.id, 'l1');
      expect(controller.isNotFound, isFalse);
      expect(leagues.recorder.countOf('getPublic'), 1);
      expect(leagues.recorder.countOf('getMine'), 0);
      controller.dispose();
    });

    test('a private league is NotFound and clears the league', () async {
      final leagues = FakeLeagueService(leagues: [_league(isPublic: false)]);
      final controller = _controller(leagues: leagues);

      await controller.load();

      expect(controller.state, ViewState.error);
      expect(controller.error, isA<NotFound>());
      expect(controller.isNotFound, isTrue);
      expect(controller.league, isNull);
      controller.dispose();
    });

    test('an unknown league is NotFound', () async {
      final controller = _controller(leagues: FakeLeagueService());

      await controller.load();

      expect(controller.isNotFound, isTrue);
      controller.dispose();
    });

    test('a network error is kept and is not NotFound', () async {
      final leagues = FakeLeagueService(leagues: [_league()])
        ..getPublicError = const Network();
      final controller = _controller(leagues: leagues);

      await controller.load();

      expect(controller.error, isA<Network>());
      expect(controller.isNotFound, isFalse);
      expect(controller.league, isNull);
      controller.dispose();
    });

    test('retry after an error loads the league', () async {
      final leagues = FakeLeagueService(leagues: [_league()])
        ..getPublicError = const Network();
      final controller = _controller(leagues: leagues);
      await controller.load();

      leagues.getPublicError = null;
      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.league?.id, 'l1');
      controller.dispose();
    });

    test('standings and schedule load with the league', () async {
      final teams = FakeTeamService(
        teams: [const Team(id: 't1', leagueId: 'l1', name: 'Red Hawks')],
      );
      final matches = FakeMatchService(matches: [_match('m1')]);
      final controller = _controller(
        leagues: FakeLeagueService(leagues: [_league()]),
        teams: teams,
        matches: matches,
      );

      await controller.load();
      // The children load in the background; let their futures finish.
      await Future<void>.delayed(Duration.zero);

      expect(controller.standings.state, ViewState.ready);
      expect(controller.standings.rows.length, 1);
      expect(controller.schedule.state, ViewState.ready);
      expect(controller.schedule.all.length, 1);
      controller.dispose();
    });

    test('a NotFound league does not load the tabs', () async {
      final matches = FakeMatchService(matches: [_match('m1')]);
      final controller = _controller(
        leagues: FakeLeagueService(),
        matches: matches,
      );

      await controller.load();
      await Future<void>.delayed(Duration.zero);

      expect(matches.recorder.countOf('listByLeague'), 0);
      controller.dispose();
    });
  });

  group('PublicLeagueController isOwner', () {
    test('true for the league owner', () async {
      final controller = _controller(
        leagues: FakeLeagueService(leagues: [_league(userId: 'owner')]),
        viewer: 'owner',
      );
      await controller.load();

      expect(controller.isOwner, isTrue);
      controller.dispose();
    });

    test('false for another signed-in user', () async {
      final controller = _controller(
        leagues: FakeLeagueService(leagues: [_league(userId: 'owner')]),
        viewer: 'someone-else',
      );
      await controller.load();

      expect(controller.isOwner, isFalse);
      controller.dispose();
    });

    test('false for a signed-out visitor', () async {
      final controller = _controller(
        leagues: FakeLeagueService(leagues: [_league(userId: 'owner')]),
      );
      await controller.load();

      expect(controller.isOwner, isFalse);
      controller.dispose();
    });

    test('false while nothing is loaded', () {
      final controller = _controller(
        leagues: FakeLeagueService(leagues: [_league(userId: 'owner')]),
        viewer: 'owner',
      );

      expect(controller.isOwner, isFalse);
      controller.dispose();
    });
  });

  test('no notify after dispose and the tabs are disposed too', () async {
    final controller = _controller(
      leagues: FakeLeagueService(leagues: [_league()]),
    );
    await controller.load();
    controller.dispose();

    expect(controller.standings.load, returnsNormally);
    expect(() => controller.load(), returnsNormally);
  });
}
