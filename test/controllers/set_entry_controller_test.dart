import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/set_entry_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/scoring/match_validation.dart';
import 'package:game_grid/domain/scoring/set_rules.dart';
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
  setScores: setScores,
);

SetEntryController _controller(FakeMatchService service, {Match? match}) =>
    SetEntryController(service, 'league-1', match ?? _match());

/// Types a full set through the same calls the page makes: both sides, then blur.
void _type(SetEntryController c, int index, String home, String away) {
  c.setScore(index, home: home);
  c.onBlur(index);
  c.setScore(index, away: away);
  c.onBlur(index);
}

/// A service whose submitResult waits for [gate] before answering like the fake.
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
  group('sets and derived score', () {
    test('always five rows, all empty for a new match', () {
      final c = _controller(FakeMatchService());
      expect(c.sets, hasLength(setRowCount));
      expect(c.sets.every((s) => s.home == null && s.away == null), isTrue);
      expect(c.homeWins, 0);
      expect(c.awayWins, 0);
      expect(c.canSave, isFalse);
      expect(c.isSubmitting, isFalse);
    });

    test('3:0 is valid, locks the form and can be saved', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '20');
      _type(c, 1, '25', '18');
      _type(c, 2, '25', '16');
      expect(c.homeWins, 3);
      expect(c.awayWins, 0);
      expect(c.matchWon, isTrue);
      expect(c.canSave, isTrue);
      expect(c.isSetEnabled(3, true), isFalse);
      expect(c.isSetEnabled(4, false), isFalse);
    });

    test('3:2 with a 15-point fifth set is valid', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '20');
      _type(c, 1, '20', '25');
      _type(c, 2, '25', '18');
      _type(c, 3, '22', '25');
      _type(c, 4, '15', '10');
      expect(c.homeWins, 3);
      expect(c.awayWins, 2);
      expect(c.matchWon, isTrue);
      expect(c.canSave, isTrue);
    });

    test('a gap is a set error on the later set and blocks saving', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '20');
      _type(c, 2, '25', '20');
      expect(c.setErrors, {2: SetErrorCode.gap});
      expect(c.canSave, isFalse);
      expect(c.matchWon, isFalse);
    });

    test('a half-filled set is a set error and the form is not finished', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '20');
      _type(c, 1, '25', '20');
      c.setScore(2, home: '10');
      expect(c.setErrors, {2: SetErrorCode.bothRequired});
      expect(c.homeWins, 2);
      expect(c.canSave, isFalse);
    });
  });

  group('input', () {
    test('digits only, clamped to 99, empty clears one side', () {
      final c = _controller(FakeMatchService());
      c.setScore(0, home: '1a2');
      expect(c.sets[0].home, 12);
      c.setScore(0, home: '250');
      expect(c.sets[0].home, 99);
      c.setScore(0, home: '0000000000000000000000025');
      expect(c.sets[0].home, 25);
      c.setScore(0, home: 'x');
      expect(c.sets[0].home, isNull);
    });

    test('a side that is not passed keeps its value', () {
      final c = _controller(FakeMatchService());
      c.setScore(0, home: '20');
      c.setScore(0, away: '18');
      expect(c.sets[0].home, 20);
      expect(c.sets[0].away, 18);
    });

    test('onBlur fills the empty side with the autofill rule', () {
      final c = _controller(FakeMatchService());
      c.setScore(0, home: '24');
      c.onBlur(0);
      expect(c.sets[0].home, 24);
      expect(c.sets[0].away, 26);
    });

    test('onBlur on the fifth set uses 15 as the target', () {
      final c = _controller(FakeMatchService());
      c.setScore(4, away: '14');
      c.onBlur(4);
      expect(c.sets[4].home, 16);
    });

    test('clearSet empties the row', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '20');
      c.clearSet(0);
      expect(c.sets[0].home, isNull);
      expect(c.sets[0].away, isNull);
    });
  });

  group('disabled after 3 sets', () {
    test('inputs ignore edits and clear re-enables the form', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '20');
      _type(c, 1, '25', '20');
      _type(c, 2, '25', '20');
      expect(c.matchWon, isTrue);

      c.setScore(3, home: '10');
      c.onBlur(3);
      expect(c.sets[3].home, isNull);
      expect(c.sets[3].away, isNull);

      c.clearSet(2);
      expect(c.matchWon, isFalse);
      expect(c.isSetEnabled(3, true), isTrue);
      c.setScore(2, home: '20');
      expect(c.sets[2].home, 20);
    });
  });

  group('preload', () {
    test('existing set scores fill the rows and the tally', () {
      final c = _controller(
        FakeMatchService(),
        match: _match(
          setScores: const SetScores(
            sets: [
              SetScore(home: 25, away: 20),
              SetScore(home: 25, away: 18),
              SetScore(home: 25, away: 16),
            ],
          ),
        ),
      );
      expect(c.sets[0].home, 25);
      expect(c.sets[0].away, 20);
      expect(c.sets[3].home, isNull);
      expect(c.homeWins, 3);
      expect(c.matchWon, isTrue);
      expect(c.canSave, isTrue);
    });
  });

  group('formError', () {
    test('is hidden until the first submit attempt', () async {
      final service = FakeMatchService();
      final c = _controller(service);
      _type(c, 0, '25', '20');
      _type(c, 1, '25', '20');
      expect(c.formError, isNull);

      final result = await c.submit();
      expect(c.formError, MatchFormError.tooFewSets);
      expect(result, isA<Err<Match>>());
      final error = (result as Err<Match>).error as Validation;
      expect(error.message, MatchFormError.tooFewSets.name);
      expect(error.fieldErrors, isEmpty);
    });

    test('an invalid submit makes no service call', () async {
      final service = FakeMatchService();
      final c = _controller(service);
      _type(c, 0, '25', '20');
      _type(c, 2, '25', '20');
      final result = await c.submit();
      expect(result, isA<Err<Match>>());
      final error = (result as Err<Match>).error as Validation;
      expect(error.fieldErrors, {'set3': SetErrorCode.gap.name});
      expect(service.recorder.countOf('submitResult'), 0);
    });
  });

  group('submit', () {
    test('sends the derived score and only the filled sets', () async {
      final service = FakeMatchService(matches: [_match()]);
      final c = _controller(service);
      _type(c, 0, '25', '20');
      _type(c, 1, '20', '25');
      _type(c, 2, '25', '18');
      _type(c, 3, '25', '22');

      final result = await c.submit();

      expect(result, isA<Ok<Match>>());
      final updated = (result as Ok<Match>).value;
      expect(updated.homeScore, 3);
      expect(updated.awayScore, 1);
      expect(
        updated.setScores,
        const SetScores(
          sets: [
            SetScore(home: 25, away: 20),
            SetScore(home: 20, away: 25),
            SetScore(home: 25, away: 18),
            SetScore(home: 25, away: 22),
          ],
        ),
      );

      final call = service.recorder.calls.single;
      expect(call.method, 'submitResult');
      expect(call.args[0], 'league-1');
      expect(call.args[1], 'm1');
      final input = call.args[2] as ResultInput;
      expect(input.homeScore, 3);
      expect(input.awayScore, 1);
      expect(input.setScores?.sets, hasLength(4));
      expect(c.isSubmitting, isFalse);
    });

    test('a service error is returned and the form stays editable', () async {
      final service = FakeMatchService()
        ..submitResultResult = const Err(
          Conflict(ConflictKind.resultAlreadySubmitted),
        );
      final c = _controller(service);
      _type(c, 0, '25', '20');
      _type(c, 1, '25', '20');
      _type(c, 2, '25', '20');

      final result = await c.submit();

      expect(result, isA<Err<Match>>());
      expect(
        (result as Err<Match>).error,
        isA<Conflict>().having(
          (e) => e.kind,
          'kind',
          ConflictKind.resultAlreadySubmitted,
        ),
      );
      expect(c.isSubmitting, isFalse);
      expect(c.canSave, isTrue);
    });

    test(
      'a second submit while one is in flight makes no second call',
      () async {
        final service = _GatedMatchService();
        final c = _controller(service, match: _match());
        _type(c, 0, '25', '20');
        _type(c, 1, '25', '20');
        _type(c, 2, '25', '20');

        final first = c.submit();
        final second = c.submit();
        expect(c.isSubmitting, isTrue);
        service.release.complete();

        final results = await Future.wait([first, second]);
        expect(service.recorder.countOf('submitResult'), 1);
        expect(results[0], isA<Ok<Match>>());
        expect(results[1], isA<Ok<Match>>());
        expect(c.isSubmitting, isFalse);
      },
    );

    test('dispose during a submit drops later notifications', () async {
      final service = _GatedMatchService();
      final c = _controller(service);
      _type(c, 0, '25', '20');
      _type(c, 1, '25', '20');
      _type(c, 2, '25', '20');
      final pending = c.submit();
      c.dispose();
      service.release.complete();
      expect(await pending, isA<Ok<Match>>());
    });
  });

  group('lock while typing (S36 iteration 2)', () {
    test('a focused complete set locks only after it leaves focus', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '10');
      _type(c, 1, '25', '10');
      c.focusSet(2);
      c.setScore(2, home: '25');
      c.setScore(2, away: '2'); // 25:2 is a valid set, but the row has focus
      expect(c.matchWon, isFalse);
      expect(c.isSetEnabled(0, true), isTrue);
      c.setScore(2, away: '20');
      expect(c.matchWon, isFalse);
      expect(c.isSetEnabled(2, false), isTrue);

      c.blurSet(2);
      expect(c.matchWon, isTrue);
      expect(c.isSetEnabled(0, true), isFalse);
    });

    test('an invalid deciding set never locks', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '10');
      _type(c, 1, '25', '10');
      c.focusSet(2);
      c.setScore(2, home: '25', away: '24'); // no 2-point lead
      c.blurSet(2);
      expect(c.matchWon, isFalse);
      expect(c.isSetEnabled(0, true), isTrue);
    });

    test('blurSet of another row keeps the focused row out of the lock', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '10');
      _type(c, 2, '25', '10');
      c.focusSet(1);
      c.setScore(1, home: '25', away: '10');
      c.blurSet(0); // not the focused row: focus stays on set 2
      expect(c.matchWon, isFalse);
      c.blurSet(1);
      expect(c.matchWon, isTrue);
    });
  });

  group('gap case', () {
    test('set 1 empty and sets 2 to 4 won: locked, not savable, clearing a set unlocks', () {
      final c = _controller(FakeMatchService());
      _type(c, 1, '25', '10');
      _type(c, 2, '25', '10');
      _type(c, 3, '25', '10');

      expect(c.matchWon, isTrue);
      expect(c.isSetEnabled(0, true), isFalse);
      expect(
        c.canSave,
        isFalse,
      ); // the gap is a set error, validateMatch still rejects it

      c.clearSet(1);
      expect(c.matchWon, isFalse);
      expect(c.isSetEnabled(0, true), isTrue);
    });
  });

  group('formHint', () {
    test(
      'shows as soon as one set is filled, formError only after an attempt',
      () {
        final c = _controller(FakeMatchService());
        expect(c.formHint, isNull);
        c.setScore(0, home: '25', away: '20');
        expect(c.formHint, MatchFormError.tooFewSets);
        expect(c.formError, isNull);
      },
    );
  });

  group('preview counts only valid sets (S164)', () {
    test('25:24 then 25:18 previews 1 : 0', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '24');
      _type(c, 1, '25', '18');
      expect(c.setErrors, {0: SetErrorCode.leadTooSmall});
      expect(c.homeWins, 1);
      expect(c.awayWins, 0);
      expect(c.matchWon, isFalse);
      expect(c.canSave, isFalse);
    });

    test('25:20 then 25:18 previews 2 : 0', () {
      final c = _controller(FakeMatchService());
      _type(c, 0, '25', '20');
      _type(c, 1, '25', '18');
      expect(c.setErrors, isEmpty);
      expect(c.homeWins, 2);
      expect(c.awayWins, 0);
    });

    test(
      'an invalid set does not finish the match: three valid sets are needed',
      () {
        final c = _controller(FakeMatchService());
        _type(c, 0, '25', '24');
        _type(c, 1, '25', '20');
        _type(c, 2, '25', '20');
        expect(c.homeWins, 2);
        expect(c.canSave, isFalse);
        _type(c, 3, '25', '18');
        expect(c.homeWins, 3);
        expect(c.setErrors, {0: SetErrorCode.leadTooSmall});
        expect(c.canSave, isFalse);
      },
    );
  });
}
