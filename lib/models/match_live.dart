import 'set_scores.dart';

/// Which side serves, as stored in `match_live.serving` (`home` or `away`).
enum ServingSide {
  home('home'),
  away('away');

  const ServingSide(this.value);

  /// The database value.
  final String value;

  /// Parses the database value. Unknown values throw [FormatException]: no silent fallback.
  static ServingSide fromJson(String value) {
    for (final side in values) {
      if (side.value == value) return side;
    }
    throw FormatException('Unknown serving side', value);
  }
}

/// The live state of a match in progress (`match_live` row, S86). Home and away are the GameGrid sides:
/// the referee app maps its own team labels before it writes ([homeIsTeamA] records that mapping).
/// [rev] grows with every write, so a reader can tell a newer row from an older one.
class MatchLive {
  const MatchLive({
    required this.matchId,
    required this.rev,
    required this.homeIsTeamA,
    required this.currentSet,
    required this.homePoints,
    required this.awayPoints,
    required this.homeSets,
    required this.awaySets,
    required this.updatedAt,
    this.completedSets = const <SetScore>[],
    this.serving,
  });

  factory MatchLive.fromJson(Map<String, dynamic> json) => MatchLive(
    matchId: json['match_id'] as String,
    rev: json['rev'] as int,
    homeIsTeamA: json['home_is_team_a'] as bool,
    currentSet: json['current_set'] as int,
    homePoints: json['home_points'] as int,
    awayPoints: json['away_points'] as int,
    homeSets: json['home_sets'] as int,
    awaySets: json['away_sets'] as int,
    completedSets: [
      for (final set in (json['completed_sets'] as List<dynamic>?) ?? const [])
        SetScore.fromJson(set as Map<String, dynamic>),
    ],
    serving: json['serving'] == null
        ? null
        : ServingSide.fromJson(json['serving'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );

  final String matchId;
  final int rev;

  /// True when the referee's Team A is the GameGrid home team (`match_live.home_is_team_a`).
  final bool homeIsTeamA;

  /// The set in play, 1 to 5.
  final int currentSet;

  /// Points of the set in play.
  final int homePoints;
  final int awayPoints;

  /// Sets won so far in the match.
  final int homeSets;
  final int awaySets;

  /// Finished sets, in play order.
  final List<SetScore> completedSets;

  /// The serving side, or null when the referee has not set it.
  final ServingSide? serving;

  final DateTime updatedAt;

  @override
  String toString() =>
      'MatchLive($matchId, rev $rev, set $currentSet, $homeSets:$awaySets)';
}
