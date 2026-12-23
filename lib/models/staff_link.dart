/// A single-use statistician link as the manager gets it from `create_staff_link` (S109). The [token]
/// is shown once and is a secret: [toString] never prints it, and it is never logged.
class ClaimLink {
  const ClaimLink({required this.token, required this.expiresAt});

  factory ClaimLink.fromJson(Map<String, dynamic> json) => ClaimLink(
    token: json['token'] as String,
    expiresAt: DateTime.parse(json['expires_at'] as String).toUtc(),
  );

  /// The raw token (the fragment of the link). Only the link is built from it.
  final String token;

  /// When the link stops working (7 days after creation), in UTC.
  final DateTime expiresAt;

  @override
  String toString() => 'ClaimLink(expiresAt: $expiresAt)';
}

/// One statistician link of the signed-in user (`my_staff_links`, S108/S109): the entry, its team and
/// whether the team still has a manager ([isActive]). Holds no roster data beyond the team name.
class StaffLink {
  const StaffLink({
    required this.personId,
    required this.teamProfileId,
    required this.teamName,
    required this.linkedAt,
    required this.isActive,
  });

  factory StaffLink.fromJson(Map<String, dynamic> json) => StaffLink(
    personId: json['person_id'] as String,
    teamProfileId: json['team_profile_id'] as String,
    teamName: json['team_name'] as String,
    linkedAt: DateTime.parse(json['user_linked_at'] as String).toUtc(),
    isActive: json['is_active'] as bool,
  );

  final String personId;
  final String teamProfileId;
  final String teamName;
  final DateTime linkedAt;

  /// False while the team has no manager: the role is paused, not removed (S108 `is_statistician`).
  final bool isActive;

  @override
  bool operator ==(Object other) =>
      other is StaffLink &&
      other.personId == personId &&
      other.teamProfileId == teamProfileId &&
      other.teamName == teamName &&
      other.linkedAt == linkedAt &&
      other.isActive == isActive;

  @override
  int get hashCode =>
      Object.hash(personId, teamProfileId, teamName, linkedAt, isActive);

  @override
  String toString() => 'StaffLink(team: $teamName, active: $isActive)';
}
