import 'league_rules.dart';

/// What a PLANNED league still lacks to start (S132). Built by [LeagueRules.startReadiness] from the
/// league's start date and the team and match data the page has loaded.
///
/// A league starts once its start date is reached and it has at least [minTeams] teams and a
/// schedule. [isWaiting] is true for a PLANNED league whose date has come but whose conditions are
/// not all met; the page then explains why it is still PLANNED.
class StartReadiness {
  const StartReadiness({
    required this.planned,
    required this.teamCount,
    required this.hasSchedule,
    required this.startDateReached,
    this.minTeams = LeagueRules.minTeams,
  });

  /// The league is PLANNED (a started, finished or archived league never waits).
  final bool planned;

  /// Teams in the league.
  final int teamCount;

  /// At least one match exists.
  final bool hasSchedule;

  /// The start date is today or in the past (local calendar day).
  final bool startDateReached;

  /// Teams needed before the league may start.
  final int minTeams;

  /// True when the date has come and the league is PLANNED, but it lacks teams or a schedule.
  bool get isWaiting =>
      planned && startDateReached && !(teamCount >= minTeams && hasSchedule);
}
