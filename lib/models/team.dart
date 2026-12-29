/// A team row (`teams` table). Teams belong to one league; `logoUrl` is null when there is no logo.
/// `teamProfileId` is the linked team profile (S94), null while the entry is unlinked.
/// `addedForLink` and `linkDeclinedAt` are the S140 invitation state: an entry added together with its
/// link request, and the time its invitation was declined (null while not declined).
class Team {
  const Team({
    required this.id,
    required this.leagueId,
    required this.name,
    this.logoUrl,
    this.teamProfileId,
    this.addedForLink = false,
    this.linkDeclinedAt,
  });

  factory Team.fromJson(Map<String, dynamic> json) => Team(
    id: json['id'] as String,
    leagueId: json['league_id'] as String,
    name: json['name'] as String,
    logoUrl: json['logo_url'] as String?,
    teamProfileId: json['team_profile_id'] as String?,
    addedForLink: json['added_for_link'] as bool? ?? false,
    linkDeclinedAt: json['link_declined_at'] == null
        ? null
        : DateTime.parse(json['link_declined_at'] as String),
  );

  final String id;
  final String leagueId;
  final String name;

  /// Public URL of the logo, or null when the team has none.
  final String? logoUrl;

  /// The linked team profile (`teams.team_profile_id`, S94), or null when the entry is not linked.
  final String? teamProfileId;

  /// The entry was created for a link request (`teams.added_for_link`, S140).
  final bool addedForLink;

  /// When the invitation of this entry was declined (`teams.link_declined_at`, S140), or null.
  final DateTime? linkDeclinedAt;

  /// A declined invitation (S140): the entry was added for it and it was declined and not renewed. Such an
  /// entry is not a team for the start conditions and the schedule. The same rule is in SQL
  /// (`public.team_is_declined`).
  bool get isDeclined => isDeclinedJson(addedForLink, linkDeclinedAt);

  /// The declined rule on the two columns, for rows that are read without a full [Team] (the schedule).
  static bool isDeclinedJson(bool addedForLink, DateTime? linkDeclinedAt) =>
      addedForLink && linkDeclinedAt != null;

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
      other.teamProfileId == teamProfileId &&
      other.addedForLink == addedForLink &&
      other.linkDeclinedAt == linkDeclinedAt;

  @override
  int get hashCode => Object.hash(
    id,
    leagueId,
    name,
    logoUrl,
    teamProfileId,
    addedForLink,
    linkDeclinedAt,
  );

  @override
  String toString() => 'Team($id, $name)';
}
