/// A user who reads the statistics of a team (S112): one grant row of `list_statistics_access`, or the
/// grant a `grant_statistics_access` call returned. [userDisplayName] is the name of the profile (never an
/// e-mail); [matchId] null means every match of the team. [matchLabel] ("home - away") is filled by the
/// controller from the team's match list, so it is null until then.
class StatisticsGrant {
  const StatisticsGrant({
    required this.id,
    this.userDisplayName,
    this.matchId,
    this.matchLabel,
    required this.grantedAt,
  });

  final String id;
  final String? userDisplayName;
  final String? matchId;
  final String? matchLabel;
  final DateTime grantedAt;

  /// The same grant with its match label (null when the match is not in the team's list).
  StatisticsGrant withMatchLabel(String? label) => StatisticsGrant(
    id: id,
    userDisplayName: userDisplayName,
    matchId: matchId,
    matchLabel: label,
    grantedAt: grantedAt,
  );

  @override
  String toString() => 'StatisticsGrant($id, ${matchId ?? 'all'})';
}

/// A manager or statistician of a team who reads its statistics without a grant (`via_role` of
/// `list_statistics_access`: `owner`, `manager` or `statistician`).
class ImplicitStatisticsReader {
  const ImplicitStatisticsReader({
    required this.userId,
    this.userDisplayName,
    required this.viaRole,
  });

  final String userId;
  final String? userDisplayName;

  /// The wire value of the role: `owner`, `manager` or `statistician`.
  final String viaRole;

  @override
  String toString() => 'ImplicitStatisticsReader($viaRole)';
}

/// One of the signed-in user's own grants (`my_statistics_grants`, S112): the team and the match, or null
/// for every match.
class MyStatisticsGrant {
  const MyStatisticsGrant({
    required this.id,
    required this.teamProfileId,
    required this.teamName,
    this.matchId,
    this.matchLabel,
    required this.grantedAt,
  });

  final String id;
  final String teamProfileId;
  final String teamName;
  final String? matchId;
  final String? matchLabel;
  final DateTime grantedAt;

  @override
  String toString() => 'MyStatisticsGrant($id, $teamName)';
}

/// A match of a league entry linked to a team profile (`list_team_statistics_matches`, S112), for the
/// one-match scope of a grant. [label] is "home - away".
class StatisticsMatch {
  const StatisticsMatch({
    required this.id,
    required this.leagueName,
    required this.label,
    this.scheduledAt,
    required this.status,
  });

  final String id;
  final String leagueName;
  final String label;
  final DateTime? scheduledAt;

  /// `SCHEDULED` or `FINISHED`.
  final String status;

  @override
  String toString() => 'StatisticsMatch($id, $status)';
}
