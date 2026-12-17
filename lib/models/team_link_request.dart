/// Status of a link request (`team_link_requests.status`, S94). Wire names are the SQL values.
enum TeamLinkStatus {
  pending('pending'),
  accepted('accepted'),
  declined('declined'),
  revoked('revoked');

  const TeamLinkStatus(this.wire);

  /// The value stored in the database and sent in JSON.
  final String wire;

  static TeamLinkStatus fromWire(String wire) => values.firstWhere(
    (status) => status.wire == wire,
    orElse: () => throw FormatException('unknown team_link status: $wire'),
  );
}

/// A request to link a league entry (`teams`) to a team profile (`team_link_requests`, S94).
///
/// The id fields and the status are always set. The display fields come from the embeds of the service
/// select and are null when an embed is absent: a private league may be unreadable for the manager
/// (RLS returns no `leagues` embed), and the league side reads no names at all. The JSON keys are the
/// column names; [TeamLinkRequest.fromJson] also reads the PostgREST embeds
/// `teams(name, leagues(name, season_name, is_public))` and `team_profiles(name)`.
class TeamLinkRequest {
  const TeamLinkRequest({
    required this.id,
    required this.teamId,
    required this.teamProfileId,
    required this.status,
    this.createdAt,
    this.teamName,
    this.profileName,
    this.leagueName,
    this.season,
    this.leagueIsPublic,
  });

  factory TeamLinkRequest.fromJson(Map<String, dynamic> json) {
    final team = _embed(json['teams']);
    final league = _embed(team?['leagues']);
    final profile = _embed(json['team_profiles']);
    return TeamLinkRequest(
      id: json['id'] as String,
      teamId: json['team_id'] as String,
      teamProfileId: json['team_profile_id'] as String,
      status: TeamLinkStatus.fromWire(json['status'] as String),
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'] as String),
      teamName: team?['name'] as String?,
      profileName: profile?['name'] as String?,
      leagueName: league?['name'] as String?,
      season: league?['season_name'] as String?,
      leagueIsPublic: league?['is_public'] as bool?,
    );
  }

  final String id;

  /// The league entry (`teams.id`) that asks for the link.
  final String teamId;

  /// The team profile (`team_profiles.id`) the entry links to.
  final String teamProfileId;

  final TeamLinkStatus status;

  /// When the request was made, or null when the row did not carry it.
  final DateTime? createdAt;

  /// The league entry's name (a snapshot), from the `teams` embed.
  final String? teamName;

  /// The team profile's name, from the `team_profiles` embed.
  final String? profileName;

  /// The league's name, from the nested `leagues` embed; null when the league is not readable.
  final String? leagueName;

  /// The league's season name (`season_name`); null when the league is not readable.
  final String? season;

  /// Whether the league is public (the accept dialog then warns that the team page becomes public).
  final bool? leagueIsPublic;

  /// The flat columns only: the embeds are display data and are not written back.
  Map<String, dynamic> toJson() => {
    'id': id,
    'team_id': teamId,
    'team_profile_id': teamProfileId,
    'status': status.wire,
    'created_at': createdAt?.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is TeamLinkRequest &&
      other.id == id &&
      other.teamId == teamId &&
      other.teamProfileId == teamProfileId &&
      other.status == status &&
      other.createdAt == createdAt &&
      other.teamName == teamName &&
      other.profileName == profileName &&
      other.leagueName == leagueName &&
      other.season == season &&
      other.leagueIsPublic == leagueIsPublic;

  @override
  int get hashCode => Object.hash(
    id,
    teamId,
    teamProfileId,
    status,
    createdAt,
    teamName,
    profileName,
    leagueName,
    season,
    leagueIsPublic,
  );

  /// Ids and status only: the names are not logged.
  @override
  String toString() => 'TeamLinkRequest($id, ${status.wire})';
}

/// PostgREST returns a to-one embed as an object, or null when hidden. A list (an unexpected shape) is
/// read as its first element, so a changed embed does not break the inbox.
Map<String, dynamic>? _embed(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is List &&
      value.isNotEmpty &&
      value.first is Map<String, dynamic>) {
    return value.first as Map<String, dynamic>;
  }
  return null;
}
