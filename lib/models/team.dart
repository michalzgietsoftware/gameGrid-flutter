/// A team row (`teams` table). Teams belong to one league; `logoUrl` is null when there is no logo.
class Team {
  const Team({
    required this.id,
    required this.leagueId,
    required this.name,
    this.logoUrl,
  });

  factory Team.fromJson(Map<String, dynamic> json) => Team(
    id: json['id'] as String,
    leagueId: json['league_id'] as String,
    name: json['name'] as String,
    logoUrl: json['logo_url'] as String?,
  );

  final String id;
  final String leagueId;
  final String name;

  /// Public URL of the logo, or null when the team has none.
  final String? logoUrl;

  Map<String, dynamic> toJson() => {
    'id': id,
    'league_id': leagueId,
    'name': name,
    'logo_url': logoUrl,
  };

  @override
  bool operator ==(Object other) =>
      other is Team &&
      other.id == id &&
      other.leagueId == leagueId &&
      other.name == name &&
      other.logoUrl == logoUrl;

  @override
  int get hashCode => Object.hash(id, leagueId, name, logoUrl);

  @override
  String toString() => 'Team($id, $name)';
}
