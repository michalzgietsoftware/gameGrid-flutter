import 'set_scores.dart';

/// Match status, as stored in the `match_status` enum.
enum MatchStatus {
  scheduled('SCHEDULED'),
  finished('FINISHED');

  const MatchStatus(this.value);

  /// The database value.
  final String value;

  /// Parses the database value. Unknown values throw [FormatException], like `LeagueStatus`.
  static MatchStatus fromJson(String value) {
    for (final status in values) {
      if (status.value == value) return status;
    }
    throw FormatException('Unknown match status', value);
  }

  String toJson() => value;
}

/// Statistics flag of a match (`matches.stats_status`, S86): set by the referee app, shown as a label.
enum MatchStatsStatus {
  none('none'),
  recording('recording'),
  available('available');

  const MatchStatsStatus(this.value);

  /// The database value.
  final String value;

  /// Parses the database value. Unknown values throw [FormatException], like [MatchStatus].
  static MatchStatsStatus fromJson(String value) {
    for (final status in values) {
      if (status.value == value) return status;
    }
    throw FormatException('Unknown stats status', value);
  }

  String toJson() => value;
}

/// A team as embedded in a match (`home_team:home_team_id(id,name,logo_url)`).
class MatchTeam {
  const MatchTeam({required this.id, required this.name, this.logoUrl});

  factory MatchTeam.fromJson(Map<String, dynamic> json) => MatchTeam(
    id: json['id'] as String,
    name: json['name'] as String,
    logoUrl: json['logo_url'] as String?,
  );

  final String id;
  final String name;

  /// Public URL of the logo, or null when the team has none.
  final String? logoUrl;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'logo_url': logoUrl,
  };

  @override
  String toString() => 'MatchTeam($id, $name)';
}

/// A match row (`matches` table) with the two teams embedded. Scores are null until a result is
/// entered; [setScores] is null when the column is null. [startedAt] is set when a referee started the
/// match (S86); a live match is SCHEDULED with a start time.
class Match {
  const Match({
    required this.id,
    required this.scheduledAt,
    required this.status,
    required this.homeTeam,
    required this.awayTeam,
    this.homeScore,
    this.awayScore,
    this.setScores,
    this.startedAt,
    this.statsStatus = MatchStatsStatus.none,
    this.walkover = false,
    this.stageId,
  });

  factory Match.fromJson(Map<String, dynamic> json) => Match(
    id: json['id'] as String,
    scheduledAt: DateTime.parse(json['scheduled_at'] as String),
    status: MatchStatus.fromJson(json['status'] as String),
    homeScore: json['home_score'] as int?,
    awayScore: json['away_score'] as int?,
    setScores: json['set_scores'] == null
        ? null
        : SetScores.fromJson(json['set_scores'] as Map<String, dynamic>),
    startedAt: json['started_at'] == null
        ? null
        : DateTime.parse(json['started_at'] as String),
    statsStatus: MatchStatsStatus.fromJson(json['stats_status'] as String),
    walkover: json['walkover'] as bool? ?? false,
    stageId: json['stage_id'] as String?,
    homeTeam: MatchTeam.fromJson(json['home_team'] as Map<String, dynamic>),
    awayTeam: MatchTeam.fromJson(json['away_team'] as Map<String, dynamic>),
  );

  final String id;

  /// Kick-off time (`timestamptz`; parsed as UTC when the value carries an offset).
  final DateTime scheduledAt;
  final MatchStatus status;
  final MatchTeam homeTeam;
  final MatchTeam awayTeam;

  /// Sets won by the home team, or null before a result is entered.
  final int? homeScore;

  /// Sets won by the away team, or null before a result is entered.
  final int? awayScore;

  /// Set-by-set scores, or null when none were entered.
  final SetScores? setScores;

  /// When the referee started the match (`started_at`), or null. Not null while live and after a
  /// referee-submitted finish.
  final DateTime? startedAt;

  /// Statistics flag (`stats_status`); [MatchStatsStatus.none] unless the referee set it.
  final MatchStatsStatus statsStatus;

  /// True when the match ended by a walkover (S160, `walkover`): FINISHED with a full win and every set 25:0.
  final bool walkover;

  /// The tournament stage of the match (`stage_id`, S150): null for a regular league match, set for
  /// group and playoff matches. The regular season table counts only matches without a stage (S157).
  final String? stageId;

  Map<String, dynamic> toJson() => {
    'id': id,
    'scheduled_at': scheduledAt.toUtc().toIso8601String(),
    'status': status.toJson(),
    'home_score': homeScore,
    'away_score': awayScore,
    'set_scores': setScores?.toJson(),
    'started_at': startedAt?.toUtc().toIso8601String(),
    'stats_status': statsStatus.toJson(),
    'walkover': walkover,
    'stage_id': stageId,
    'home_team': homeTeam.toJson(),
    'away_team': awayTeam.toJson(),
  };

  @override
  String toString() =>
      'Match($id, ${homeTeam.name} vs ${awayTeam.name}, ${status.value})';
}
