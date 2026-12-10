import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/match.dart';
import '../models/result_input.dart';
import '../services/match_service.dart';

/// The six legal final scores (RULE-SCORE, S34), the sets won by the home and the away team.
enum FinalScore {
  threeZero(3, 0),
  threeOne(3, 1),
  threeTwo(3, 2),
  twoThree(2, 3),
  oneThree(1, 3),
  zeroThree(0, 3);

  const FinalScore(this.home, this.away);

  /// Sets won by the home team.
  final int home;

  /// Sets won by the away team.
  final int away;
}

/// State and submit of the "Final score only" mode of the result dialog (S37). The page shows the
/// six [FinalScore] options and forwards the selection; the rules live here.
///
/// The submit sends the final score only: `ResultInput` without `setScores`, so the stored set
/// scores are kept. A match that already has set scores is [locked]: the database trigger would
/// reject a final score that disagrees with them, so no score can be selected or submitted and
/// the page points the user to the set-by-set mode.
///
/// [submit] while a submit is in flight returns the pending result (no second service call).
/// Notifications after [dispose] are dropped.
class SimpleResultController extends ChangeNotifier {
  SimpleResultController(this._matches, this.leagueId, this.match);

  final MatchService _matches;
  final String leagueId;
  final Match match;

  FinalScore? _selected;
  Future<Result<Match>>? _inFlight;
  bool _disposed = false;

  /// The selected final score, or null when none is chosen.
  FinalScore? get selected => _selected;

  /// True when the match already has set scores: this mode is blocked.
  bool get locked => match.setScores?.sets.isNotEmpty ?? false;

  /// True when a final score is selected and the mode is not locked.
  bool get canSave => !locked && _selected != null;

  /// True while a submit is in flight.
  bool get isSubmitting => _inFlight != null;

  /// Selects [score]. Ignored when the mode is locked or a submit is in flight.
  void select(FinalScore score) {
    if (locked || isSubmitting) return;
    _selected = score;
    _notify();
  }

  /// Sends the selected final score without set scores. A locked mode or no selection makes no
  /// service call and returns `Err(Validation)`. A call while a submit is in flight returns that
  /// pending result.
  Future<Result<Match>> submit() async {
    final running = _inFlight;
    if (running != null) return running;

    final score = _selected;
    if (locked) {
      return const Err(Validation({}, 'setScoresPresent'));
    }
    if (score == null) {
      return const Err(Validation({}, 'noFinalScore'));
    }

    final attempt = _matches.submitResult(
      leagueId,
      match.id,
      ResultInput(homeScore: score.home, awayScore: score.away),
    );
    _inFlight = attempt;
    _notify();
    try {
      return await attempt;
    } finally {
      _inFlight = null;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
