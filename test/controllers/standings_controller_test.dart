import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/standings_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';

import '../fakes/fake_match_service.dart';
import '../fakes/fake_team_service.dart';

void main() {
  late FakeTeamService teams;
  late FakeMatchService matches;

  setUp(() {
    teams = FakeTeamService(
      teams: [
        _team('a', 'Aces'),
        _team('b', 'blue'),
        _team('c', 'Cats'),
        _team('d', 'dogs'),
      ],
    );
    matches = FakeMatchService(
      matches: [_match('m1', 'a', 'b', 3, 0), _match('m2', 'c', 'd', 3, 0)],
    );
  });

  StandingsController build() =>
      StandingsController(teams, matches, 'league-1');

  group('load', () {
    test('fetches teams and FINISHED matches and ends in ready', () async {
      final controller = build();
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.error, isNull);
      expect(controller.isEmpty, isFalse);
      expect(controller.rows.map((r) => r.row.teamId), ['a', 'c', 'b', 'd']);
      expect(teams.recorder.countOf('list'), 1);
      final listCall = matches.recorder.calls.single;
      expect(listCall.method, 'listByLeague');
      expect(listCall.args[0], 'league-1');
      expect(listCall.args[1], MatchStatus.finished);
    });

    Match stageMatch() => Match(
      id: 'p1',
      scheduledAt: DateTime.utc(2026, 12, 20, 10),
      status: MatchStatus.finished,
      homeTeam: _matchTeam('b', 'blue'),
      awayTeam: _matchTeam('a', 'Aces'),
      homeScore: 3,
      awayScore: 0,
      stageId: 'stage-1',
    );

    test('league: playoff matches (with a stage) do not count', () async {
      matches.matches.add(stageMatch());
      final controller = build();
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.rows.map((r) => r.row.teamId), ['a', 'c', 'b', 'd']);
      final blue = controller.rows.firstWhere((r) => r.row.teamId == 'b').row;
      expect(blue.played, 1);
    });

    test('tournament league: every match counts, stage or not', () async {
      matches.matches.add(stageMatch());
      final controller = StandingsController(
        teams,
        matches,
        'league-1',
        isTournament: true,
      );
      addTearDown(controller.dispose);

      await controller.load();

      final blue = controller.rows.firstWhere((r) => r.row.teamId == 'b').row;
      expect(blue.played, 2);
      final aces = controller.rows.firstWhere((r) => r.row.teamId == 'a').row;
      expect(aces.played, 2);
    });

    test('shows the loading state while the fetch is in flight', () async {
      matches.gate = Completer<void>();
      final controller = build();
      addTearDown(controller.dispose);

      final pending = controller.load();
      expect(controller.state, ViewState.loading);

      matches.gate!.complete();
      await pending;
      expect(controller.state, ViewState.ready);
    });

    test('an empty league (no teams) is isEmpty and ready', () async {
      teams.teams.clear();
      matches.matches.clear();
      final controller = build();
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.isEmpty, isTrue);
      expect(controller.rows, isEmpty);
    });

    test('a teams error is the error state and keeps the AppError', () async {
      teams.listError = const Network();
      final controller = build();
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.state, ViewState.error);
      expect(controller.error, isA<Network>());
      expect(controller.rows, isEmpty);
      // Both fetches are started in parallel, so the matches were requested too.
      expect(matches.recorder.countOf('listByLeague'), 1);
    });

    test('a matches error is the error state and keeps the AppError', () async {
      matches.listError = const Forbidden();
      final controller = build();
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.state, ViewState.error);
      expect(controller.error, isA<Forbidden>());
      expect(controller.rows, isEmpty);
    });

    test('a retry after an error loads the data', () async {
      matches.listError = const Network();
      final controller = build();
      addTearDown(controller.dispose);
      await controller.load();

      matches.listError = null;
      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.error, isNull);
      expect(controller.rows, hasLength(4));
    });

    test('when both fetches fail the teams error is reported', () async {
      teams.listError = const Network();
      matches.listError = const Forbidden();
      final controller = build();
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.state, ViewState.error);
      expect(controller.error, isA<Network>());
    });
  });

  group('rank', () {
    test('ranks are 1..n in table order, ties broken by name', () async {
      final controller = build();
      addTearDown(controller.dispose);

      await controller.load();

      final ranked = controller.rows;
      expect([for (final r in ranked) r.rank], [1, 2, 3, 4]);
      // Aces and Cats have 3 points and no sets lost: name order decides (Aces first).
      // blue and dogs have 0 points and 0 sets won: lowercased name order decides.
      expect(
        [for (final r in ranked) r.row.teamName],
        ['Aces', 'Cats', 'blue', 'dogs'],
      );
      expect(ranked.first.row.points, 3);
    });
  });

  group('skipped matches', () {
    test('an illegal FINISHED score is counted and adds no points', () async {
      matches.matches.add(_match('bad', 'a', 'c', 3, 3));
      final controller = build();
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.skippedMatches, 1);
      final aces = controller.rows.firstWhere((r) => r.row.teamId == 'a');
      expect(aces.row.played, 1);
      expect(aces.row.points, 3);
    });

    test(
      'a FINISHED match with a missing score is not counted as skipped',
      () async {
        matches.matches.add(
          Match(
            id: 'partial',
            scheduledAt: DateTime.utc(2026, 12, 6, 10),
            status: MatchStatus.finished,
            homeTeam: _matchTeam('a', 'Aces'),
            awayTeam: _matchTeam('c', 'Cats'),
          ),
        );
        final controller = build();
        addTearDown(controller.dispose);

        await controller.load();

        expect(controller.skippedMatches, 0);
      },
    );

    test('skippedMatches is zero for a clean league', () async {
      final controller = build();
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.skippedMatches, 0);
    });
  });

  group('refresh', () {
    test('reloads the rows without the loading state', () async {
      final controller = build();
      addTearDown(controller.dispose);
      await controller.load();
      matches.matches.add(_match('m3', 'b', 'd', 3, 2));

      final pending = controller.refresh();
      expect(controller.state, ViewState.ready);
      await pending;

      expect(controller.rows, hasLength(4));
      final blue = controller.rows.firstWhere((r) => r.row.teamId == 'b');
      expect(blue.row.points, 2);
    });

    test('a failed refresh keeps the rows and the state', () async {
      final controller = build();
      addTearDown(controller.dispose);
      await controller.load();
      final before = controller.rows;

      matches.listError = const Network();
      await controller.refresh();

      expect(controller.state, ViewState.ready);
      expect(controller.error, isNull);
      expect(controller.rows, before);
    });

    test('is a no-op while a load is in flight', () async {
      matches.gate = Completer<void>();
      final controller = build();
      addTearDown(controller.dispose);

      final load = controller.load();
      await controller.refresh();

      expect(teams.recorder.countOf('list'), 1);
      expect(matches.recorder.countOf('listByLeague'), 1);

      matches.gate!.complete();
      await load;
      expect(controller.rows, hasLength(4));
    });
  });

  group('refresh state and overlap', () {
    test(
      'a successful refresh after an error moves the state to ready',
      () async {
        matches.listError = const Network();
        final controller = build();
        addTearDown(controller.dispose);
        await controller.load();
        expect(controller.state, ViewState.error);

        matches.listError = null;
        await controller.refresh();

        expect(controller.state, ViewState.ready);
        expect(controller.error, isNull);
        expect(controller.rows, hasLength(4));
      },
    );

    test('of two overlapping refreshes the newest one wins', () async {
      final held = _HeldMatches();
      final controller = StandingsController(teams, held, 'league-1');
      addTearDown(controller.dispose);
      final load = controller.load();
      held.calls[0].complete(
        Ok([_match('m1', 'a', 'b', 3, 0), _match('m2', 'c', 'd', 3, 0)]),
      );
      await load;

      final older = controller.refresh();
      final newer = controller.refresh();
      expect(held.calls, hasLength(3));

      // The newer refresh answers first with blue beating dogs; the older one answers last with the
      // old data. The older answer must not replace the newer one.
      held.calls[2].complete(
        Ok([
          _match('m1', 'a', 'b', 3, 0),
          _match('m2', 'c', 'd', 3, 0),
          _match('m3', 'b', 'd', 3, 2),
        ]),
      );
      await newer;
      held.calls[1].complete(
        Ok([_match('m1', 'a', 'b', 3, 0), _match('m2', 'c', 'd', 3, 0)]),
      );
      await older;

      final blue = controller.rows.firstWhere((r) => r.row.teamId == 'b');
      expect(blue.row.points, 2);
    });
  });

  group('dispose', () {
    test('a fetch that finishes after dispose does not throw', () async {
      matches.gate = Completer<void>();
      final controller = build();

      final load = controller.load();
      controller.dispose();
      matches.gate!.complete();

      await expectLater(load, completes);
    });

    test('a refresh that finishes after dispose does not throw', () async {
      final controller = build();
      await controller.load();
      matches.gate = Completer<void>();

      final refresh = controller.refresh();
      controller.dispose();
      matches.gate!.complete();

      await expectLater(refresh, completes);
    });
  });
}

/// Match service whose every `listByLeague` call waits for its own completer, in call order.
class _HeldMatches extends FakeMatchService {
  final List<Completer<Result<List<Match>>>> calls = [];

  @override
  Future<Result<List<Match>>> listByLeague(
    String leagueId, {
    MatchStatus? status,
  }) {
    final call = Completer<Result<List<Match>>>();
    calls.add(call);
    return call.future;
  }
}

Team _team(String id, String name) =>
    Team(id: id, leagueId: 'league-1', name: name);

MatchTeam _matchTeam(String id, String name) => MatchTeam(id: id, name: name);

Match _match(
  String id,
  String home,
  String away,
  int homeScore,
  int awayScore,
) {
  final names = {'a': 'Aces', 'b': 'blue', 'c': 'Cats', 'd': 'dogs'};
  return Match(
    id: id,
    scheduledAt: DateTime.utc(2026, 12, 6, 10),
    status: MatchStatus.finished,
    homeTeam: _matchTeam(home, names[home]!),
    awayTeam: _matchTeam(away, names[away]!),
    homeScore: homeScore,
    awayScore: awayScore,
  );
}
