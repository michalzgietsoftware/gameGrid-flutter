import 'match_referee.dart';

/// One match of the signed-in referee on "My refereeing" (S106, `my_referee_assignments()`).
///
/// Only pending and confirmed assignments of unfinished matches come back. [scheduledAt] is UTC from the
/// server; the page shows it in local time.
class MyRefereeAssignment {
  const MyRefereeAssignment({
    required this.matchId,
    required this.leagueName,
    required this.seasonName,
    required this.homeTeamName,
    required this.awayTeamName,
    required this.scheduledAt,
    required this.status,
  });

  factory MyRefereeAssignment.fromJson(Map<String, dynamic> json) {
    return MyRefereeAssignment(
      matchId: json['match_id'] as String,
      leagueName: json['league_name'] as String,
      seasonName: json['season_name'] as String,
      homeTeamName: json['home_team_name'] as String,
      awayTeamName: json['away_team_name'] as String,
      scheduledAt: DateTime.parse(json['scheduled_at'] as String).toUtc(),
      status: RefereeStatus.values.byName(json['status'] as String),
    );
  }

  final String matchId;
  final String leagueName;
  final String seasonName;
  final String homeTeamName;
  final String awayTeamName;
  final DateTime scheduledAt;

  /// [RefereeStatus.pending] (waiting for the answer) or [RefereeStatus.confirmed].
  final RefereeStatus status;

  @override
  bool operator ==(Object other) =>
      other is MyRefereeAssignment &&
      other.matchId == matchId &&
      other.leagueName == leagueName &&
      other.seasonName == seasonName &&
      other.homeTeamName == homeTeamName &&
      other.awayTeamName == awayTeamName &&
      other.scheduledAt == scheduledAt &&
      other.status == status;

  @override
  int get hashCode => Object.hash(
    matchId,
    leagueName,
    seasonName,
    homeTeamName,
    awayTeamName,
    scheduledAt,
    status,
  );

  @override
  String toString() => 'MyRefereeAssignment($matchId, ${status.name})';
}
