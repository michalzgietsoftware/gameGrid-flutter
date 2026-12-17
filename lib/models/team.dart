/// A team row (`teams` table). Teams belong to one league; `logoUrl` is null when there is no logo.
/// `teamProfileId` is the linked team profile (S94), null while the entry is unlinked.
class Team {
  const Team({
    required this.id,
    required this.leagueId,
    required this.name,
    this.logoUrl,
    this.teamProfileId,
  });

  factory Team.fromJson(Map<String, dynamic> json) => Team(
    id: json['id'] as String,
    leagueId: json['league_id'] as String,
    name: json['name'] as String,
    logoUrl: json['logo_url'] as String?,
    teamProfileId: json['team_profile_id'] as String?,
  );

  final String id;
  final String leagueId;
  final String name;

  /// Public URL of the logo, or null when the team has none.
  final String? logoUrl;

  /// The linked team profile (`teams.team_profile_id`, S94), or null when the entry is not linked.
  final String? teamProfileId;

  Map<String, dynamic> toJson() => {
    'id': id,
    'league_id': leagueId,
    'name': name,
    'logo_url': logoUrl,
    'team_profile_id': teamProfileId,
  };

  @override
  bool operator ==(Object other) =>
      other is Team &&
      other.id == id &&
      other.leagueId == leagueId &&
      other.name == name &&
      other.logoUrl == logoUrl &&
      other.teamProfileId == teamProfileId;

  @override
  int get hashCode => Object.hash(id, leagueId, name, logoUrl, teamProfileId);

  @override
  String toString() => 'Team($id, $name)';
}
