import 'set_draft.dart';
import 'set_rules.dart';

/// Largest score a set field accepts (the controller clamps typed digits to it).
const int maxSetScore = 99;

/// Fills the empty side of a set when the other side is typed (legacy DLG-ADD-RESULT auto-fill on
/// blur). Pure Dart, no I/O.
///
/// Only a set with exactly one side filled changes. The target is 25 points (15 in the fifth set,
/// [setIndex] 4). Let [filled] be the typed score:
/// - [filled] >= target: nothing (the typed side may still be a winning score);
/// - [filled] < target - 1: the empty side becomes the target;
/// - otherwise ([filled] = target - 1): the empty side becomes [filled] + 2, capped at 99, so a
///   24 gives 26 for the opponent.
///
/// Returns [draft] unchanged when both sides are filled or both are empty.
SetDraft autofill(SetDraft draft, int setIndex) {
  final home = draft.home;
  final away = draft.away;
  if ((home == null) == (away == null)) return draft;

  final target = setIndex == 4 ? fifthSetTargetPoints : setTargetPoints;
  final filled = home ?? away!;
  final int opponent;
  if (filled >= target) {
    return draft;
  } else if (filled < target - 1) {
    opponent = target;
  } else {
    opponent = filled + 2 > maxSetScore ? maxSetScore : filled + 2;
  }

  return home == null
      ? SetDraft(home: opponent, away: away)
      : SetDraft(home: home, away: opponent);
}
