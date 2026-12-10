import 'set_scores.dart';

/// The result the owner enters for one match (S35): the sets won by each team and, optionally,
/// the set-by-set scores. Not stored as such; it is sent to `MatchService.submitResult`.
///
/// When [setScores] is null only the final score is written and the stored set scores are kept.
class ResultInput {
  const ResultInput({
    required this.homeScore,
    required this.awayScore,
    this.setScores,
  });

  /// Sets won by the home team.
  final int homeScore;

  /// Sets won by the away team.
  final int awayScore;

  /// Set-by-set scores, or null to leave the stored ones unchanged.
  final SetScores? setScores;
}
