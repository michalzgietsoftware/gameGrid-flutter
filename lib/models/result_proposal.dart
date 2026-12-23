import 'set_scores.dart';

/// A pending referee result (S107, `get_result_proposal`): the score the referee sent, the sets, when it
/// was sent and the referee's display name. [refereeName] is null when the referee has none.
class ResultProposal {
  const ResultProposal({
    required this.homeScore,
    required this.awayScore,
    required this.setScores,
    required this.submittedAt,
    this.refereeName,
  });

  factory ResultProposal.fromJson(Map<String, dynamic> json) => ResultProposal(
    homeScore: json['home_score'] as int,
    awayScore: json['away_score'] as int,
    setScores: SetScores.fromJson(
      Map<String, dynamic>.from(json['set_scores'] as Map),
    ),
    submittedAt: DateTime.parse(json['submitted_at'] as String),
    refereeName: json['referee_name'] as String?,
  );

  final int homeScore;
  final int awayScore;
  final SetScores setScores;
  final DateTime submittedAt;

  /// The referee's display name, or null when the account has none.
  final String? refereeName;
}
