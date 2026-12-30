import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/scoring/match_validation.dart';
import 'package:game_grid/domain/scoring/set_draft.dart';
import 'package:game_grid/domain/scoring/set_rules.dart';

SetDraft s(int home, int away) => SetDraft(home: home, away: away);

const SetDraft empty = SetDraft();

void main() {
  group('complete matches', () {
    test('3:0 is valid with 3 home wins', () {
      final result = validateMatch([s(25, 20), s(25, 18), s(25, 16)]);
      expect(result.isValid, isTrue);
      expect(result.setErrors, isEmpty);
      expect(result.formError, isNull);
      expect(result.homeWins, 3);
      expect(result.awayWins, 0);
    });

    test('3:1 is valid', () {
      final result = validateMatch([
        s(25, 20),
        s(20, 25),
        s(25, 18),
        s(25, 22),
      ]);
      expect(result.isValid, isTrue);
      expect(result.homeWins, 3);
      expect(result.awayWins, 1);
    });

    test('3:2 with a fifth set of 15 points is valid', () {
      final result = validateMatch([
        s(25, 20),
        s(20, 25),
        s(25, 18),
        s(22, 25),
        s(15, 10),
      ]);
      expect(result.isValid, isTrue);
      expect(result.homeWins, 3);
      expect(result.awayWins, 2);
    });

    test('2:3 away win is valid', () {
      final result = validateMatch([
        s(20, 25),
        s(25, 20),
        s(20, 25),
        s(25, 22),
        s(13, 15),
      ]);
      expect(result.isValid, isTrue);
      expect(result.homeWins, 2);
      expect(result.awayWins, 3);
    });

    test('a fifth set of 25:20 is a deuce error at index 4', () {
      final result = validateMatch([
        s(25, 20),
        s(20, 25),
        s(25, 20),
        s(20, 25),
        s(25, 20),
      ]);
      expect(result.setErrors, {4: SetErrorCode.deuceMustBeTwo});
      expect(result.formError, isNull);
      expect(result.isValid, isFalse);
    });
  });

  group('form errors', () {
    test('4 sets with 2:2 is not finished', () {
      final result = validateMatch([
        s(25, 20),
        s(20, 25),
        s(25, 20),
        s(20, 25),
      ]);
      expect(result.setErrors, isEmpty);
      expect(result.formError, MatchFormError.notFinished);
      expect(result.homeWins, 2);
      expect(result.awayWins, 2);
    });

    test('3 sets with 2:1 is not finished', () {
      final result = validateMatch([s(25, 20), s(25, 20), s(20, 25)]);
      expect(result.formError, MatchFormError.notFinished);
    });

    test('fewer than 3 filled sets is too few, including none at all', () {
      expect(
        validateMatch([s(25, 20), s(25, 20)]).formError,
        MatchFormError.tooFewSets,
      );
      expect(validateMatch([]).formError, MatchFormError.tooFewSets);
      expect(
        validateMatch([empty, empty, empty, empty, empty]).formError,
        MatchFormError.tooFewSets,
      );
    });

    test('a set error hides the form error', () {
      final result = validateMatch([s(25, 24), s(25, 20), s(25, 20)]);
      expect(result.setErrors, {0: SetErrorCode.leadTooSmall});
      expect(result.formError, isNull);
      expect(result.homeWins, 2);
      expect(result.awayWins, 0);
    });
  });

  group('set-level errors', () {
    test('a gap marks every filled set after the empty one; those sets do not count', () {
      final result = validateMatch([s(25, 20), empty, s(25, 20), s(25, 20)]);
      expect(result.setErrors, {2: SetErrorCode.gap, 3: SetErrorCode.gap});
      expect(result.formError, isNull);
      expect(result.homeWins, 1);
    });

    test('a half-filled set is bothRequired and does not count', () {
      final result = validateMatch([
        s(25, 20),
        s(25, 20),
        SetDraft(home: 20),
        empty,
      ]);
      expect(result.setErrors, {2: SetErrorCode.bothRequired});
      expect(result.homeWins, 2);
      expect(result.awayWins, 0);
    });

    test('a set after the match is decided is afterFinished', () {
      final result = validateMatch([
        s(25, 20),
        s(25, 20),
        s(25, 20),
        s(25, 20),
      ]);
      expect(result.setErrors, {3: SetErrorCode.afterFinished});
      expect(result.formError, isNull);
    });

    test('a half-filled set after the match is decided is afterFinished, not bothRequired', () {
      final result = validateMatch([
        s(25, 20),
        s(25, 20),
        s(25, 20),
        SetDraft(home: 25),
        empty,
      ]);
      expect(result.setErrors, {3: SetErrorCode.afterFinished});
    });

    test('the first error of a set is kept: a gap before afterFinished', () {
      final result = validateMatch([
        s(25, 20),
        s(25, 20),
        s(25, 20),
        empty,
        s(25, 20),
      ]);
      expect(result.setErrors, {4: SetErrorCode.gap});
    });

    test('an equal set is equalScores and the match can still finish', () {
      final result = validateMatch([
        s(25, 25),
        s(25, 20),
        s(25, 20),
        s(25, 20),
      ]);
      expect(result.setErrors, {0: SetErrorCode.equalScores});
      expect(result.homeWins, 3);
    });

    test('a fifth set below 15 points is belowTarget', () {
      final result = validateMatch([
        s(25, 20),
        s(20, 25),
        s(25, 20),
        s(20, 25),
        s(14, 12),
      ]);
      expect(result.setErrors, {4: SetErrorCode.belowTarget});
    });

    test('setErrors is unmodifiable', () {
      final result = validateMatch([s(25, 20), s(25, 20), s(25, 20)]);
      expect(
        () => result.setErrors[9] = SetErrorCode.gap,
        throwsUnsupportedError,
      );
    });
  });

  group('invalid sets are not won (S164)', () {
    test('25:24 then 25:18 shows 1 : 0, only the valid set counts', () {
      final result = validateMatch([s(25, 24), s(25, 18)]);
      expect(result.setErrors, {0: SetErrorCode.leadTooSmall});
      expect(result.homeWins, 1);
      expect(result.awayWins, 0);
    });

    test('25:20 then 25:18 shows 2 : 0', () {
      final result = validateMatch([s(25, 20), s(25, 18)]);
      expect(result.setErrors, isEmpty);
      expect(result.homeWins, 2);
      expect(result.awayWins, 0);
    });

    test('an invalid set does not finish the match early', () {
      // 25:24 is invalid, so the home team has 2 valid wins after set 3, not 3.
      // Set 4 is therefore not afterFinished: it is the third valid win.
      final result = validateMatch([
        s(25, 24),
        s(25, 20),
        s(25, 20),
        s(25, 18),
      ]);
      expect(result.setErrors, {0: SetErrorCode.leadTooSmall});
      expect(result.homeWins, 3);
      expect(result.awayWins, 0);
    });

    test(
      'three valid wins with one invalid set in between is not finished',
      () {
        final result = validateMatch([s(25, 20), s(25, 24), s(25, 20)]);
        expect(result.setErrors, {1: SetErrorCode.leadTooSmall});
        expect(result.homeWins, 2);
        expect(result.awayWins, 0);
      },
    );
  });
}
