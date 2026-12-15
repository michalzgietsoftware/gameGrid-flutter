/// Role of a user inside one league, as stored in the `league_role` enum (S54).
///
/// Referee is not a league role (it is scoped to one match, S63).
enum LeagueRole {
  owner('owner'),
  admin('admin'),
  viewer('viewer');

  const LeagueRole(this.value);

  /// The database value.
  final String value;

  /// Parses the database value. Unknown values throw [FormatException]: no silent fallback.
  static LeagueRole fromJson(String value) {
    for (final role in values) {
      if (role.value == value) return role;
    }
    throw FormatException('Unknown league role', value);
  }

  String toJson() => value;
}

/// One member of a league, as returned by `list_league_members` (S58, S122).
///
/// [email] is filled only for the owner (the RPC returns null to an admin). [fullName] comes from
/// `profiles`; [joinedAt] is the membership's creation time.
class LeagueMember {
  const LeagueMember({
    required this.userId,
    required this.role,
    this.email,
    this.fullName,
    this.joinedAt,
  });

  factory LeagueMember.fromJson(Map<String, dynamic> json) => LeagueMember(
    userId: json['user_id'] as String,
    role: LeagueRole.fromJson(json['role'] as String),
    email: json['email'] as String?,
    fullName: json['full_name'] as String?,
    joinedAt: json['joined_at'] == null
        ? null
        : DateTime.parse(json['joined_at'] as String),
  );

  final String userId;

  /// The member's email when the caller may see it (the owner), otherwise null.
  final String? email;

  /// The member's full name from the profile, or null when none is set.
  final String? fullName;

  /// When the membership was created, or null when unknown.
  final DateTime? joinedAt;

  final LeagueRole role;

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'role': role.toJson(),
    'email': email,
    'full_name': fullName,
    'joined_at': joinedAt?.toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is LeagueMember &&
      other.userId == userId &&
      other.email == email &&
      other.fullName == fullName &&
      other.joinedAt == joinedAt &&
      other.role == role;

  @override
  int get hashCode => Object.hash(userId, email, fullName, joinedAt, role);

  /// Omits the email on purpose: logs and test failures must not print personal data.
  @override
  String toString() => 'LeagueMember($userId, ${role.value})';
}
