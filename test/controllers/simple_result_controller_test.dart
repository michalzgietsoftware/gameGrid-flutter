import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/simple_result_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/scoring/match_points.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/result_input.dart';
import 'package:game_grid/models/set_scores.dart';

import '../fakes/fake_match_service.dart';

Match _match({SetScores? setScores}) => Match(
  id: 'm1',
  scheduledAt: DateTime.utc(2026, 12, 6, 18),
  status: setScores == null ? MatchStatus.scheduled : MatchStatus.finished,
  homeTeam: const MatchTeam(id: 't1', name: 'Red Hawks'),
  awayTeam: const MatchTeam(id: 't2', name: 'Blue Foxes'),
  homeScore: setScores == null ? null : 3,
  awayScore: setScores == null ? null : 1,
  setScores: setScores,
);

SimpleResultController _controller(FakeMatchService service, {Match? match}) =>
    SimpleResultController(service, 'league-1', match ?? _match());

/// A service whose submitResult waits for [release] before answering like the fake.
class _GatedMatchService extends FakeMatchService {
  _GatedMatchService() : super(matches: [_match()]);

  final Completer<void> release = Completer<void>();

  @override
  Future<Result<Match>> submitResult(
    String leagueId,
    String matchId,
    ResultInput input, {
    bool allowOverwrite = true,
  }) async {
    await release.future;
    return super.submitResult(
      leagueId,
      matchId,
      input,
      allowOverwrite: allowOverwrite,
    );
  }
}

void main() {
  group('final score options', () {
    test('exactly the six legal final scores, in display order', () {
      expect(
        [for (final score in FinalScore.values) (score.home, score.away)],
        [(3, 0), (3, 1), (3, 2), (2, 3), (1, 3), (0, 3)],
      );
    });

    test('every option is a valid final score (S34)', () {
      for (final score in FinalScore.values) {
        expect(
          isValidFinalScore(score.home, score.away),
          isTrue,
          reason: '$score',
        );
      }
    });
  });

  group('selection', () {
    test('nothing is selected and save is off for a new controller', () {
      final c = _controller(FakeMatchService(matches: [_match()]));
      expect(c.selected, isNull);
      expect(c.canSave, isFalse);
      expect(c.locked, isFalse);
    });

    test('selecting an option enables save and replaces the choice', () {
      final c = _controller(FakeMatchService(matches: [_match()]));
      var notified = 0;
      c.addListener(() => notified++);

      c.select(FinalScore.twoThree);
      expect(c.selected, FinalScore.twoThree);
      expect(c.canSave, isTrue);

      c.select(FinalScore.threeZero);
      expect(c.selected, FinalScore.threeZero);
      expect(notified, 2);
      c.dispose();
    });
  });

  group('submit', () {
    for (final score in FinalScore.values) {
      test('${score.home}:${score.away} sends the final score only', () async {
        final service = FakeMatchService(matches: [_match()]);
        final c = _controller(service)..select(score);

        final result = await c.submit();

        expect(result, isA<Ok<Match>>());
        final input = service.recorder.calls.single.args[2] as ResultInput;
        expect(input.homeScore, score.home);
        expect(input.awayScore, score.away);
        expect(input.setScores, isNull);
        expect(service.recorder.countOf('submitResult'), 1);
        final updated = (result as Ok<Match>).value;
        expect(updated.homeScore, score.home);
        expect(updated.awayScore, score.away);
        c.dispose();
      });
    }

    test('without a selection no call is made', () async {
      final service = FakeMatchService(matches: [_match()]);
      final c = _controller(service);

      final result = await c.submit();

      expect(result, isA<Err<Match>>());
      expect(service.recorder.countOf('submitResult'), 0);
      c.dispose();
    });

    test('a service error is returned as is', () async {
      final service = FakeMatchService(matches: [_match()])
        ..submitResultResult = const Err(Network());
      final c = _controller(service)..select(FinalScore.threeOne);

      final result = await c.submit();

      expect((result as Err<Match>).error, isA<Network>());
      expect(c.isSubmitting, isFalse);
      c.dispose();
    });

    test(
      'a second submit while in flight returns the pending result',
      () async {
        final service = _GatedMatchService();
        final c = _controller(service, match: service.matches.single)
          ..select(FinalScore.threeTwo);

        final first = c.submit();
        expect(c.isSubmitting, isTrue);
        final second = c.submit();

        service.release.complete();
        final results = await Future.wait([first, second]);

        expect(service.recorder.countOf('submitResult'), 1);
        expect(results[0], isA<Ok<Match>>());
        expect(results[1], isA<Ok<Match>>());
        expect(c.isSubmitting, isFalse);
        c.dispose();
      },
    );

    test('dispose during submit drops the late notification', () async {
      final service = _GatedMatchService();
      final c = _controller(service)..select(FinalScore.zeroThree);

      final pending = c.submit();
      c.dispose();
      service.release.complete();

      expect(await pending, isA<Ok<Match>>());
    });
  });

  group('locked when the match has set scores', () {
    final withSets = _match(
      setScores: const SetScores(
        sets: [SetScore(home: 25, away: 10), SetScore(home: 25, away: 12)],
      ),
    );

    test('locked is true and nothing can be selected or saved', () {
      final c = _controller(
        FakeMatchService(matches: [withSets]),
        match: withSets,
      );
      expect(c.locked, isTrue);

      c.select(FinalScore.threeZero);
      expect(c.selected, isNull);
      expect(c.canSave, isFalse);
      c.dispose();
    });

    test('submit makes no service call', () async {
      final service = FakeMatchService(matches: [withSets]);
      final c = _controller(service, match: withSets);

      final result = await c.submit();

      expect(result, isA<Err<Match>>());
      expect(service.recorder.countOf('submitResult'), 0);
      c.dispose();
    });

    test('an empty set list is not a lock', () {
      final c = _controller(
        FakeMatchService(matches: [_match()]),
        match: _match(setScores: const SetScores(sets: [])),
      );
      expect(c.locked, isFalse);
      c.dispose();
    });
  });
}
