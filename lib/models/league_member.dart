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

/// One membership row of `league_members`: a user and their role in a league (S58).
///
/// [email] is optional: the table has no email column, so the list query leaves it null until a
/// profile source exists.
class LeagueMember {
  const LeagueMember({required this.userId, required this.role, this.email});

  factory LeagueMember.fromJson(Map<String, dynamic> json) => LeagueMember(
    userId: json['user_id'] as String,
    role: LeagueRole.fromJson(json['role'] as String),
    email: json['email'] as String?,
  );

  final String userId;

  /// The member's email when known, otherwise null.
  final String? email;

  final LeagueRole role;

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'role': role.toJson(),
    'email': email,
  };

  @override
  bool operator ==(Object other) =>
      other is LeagueMember &&
      other.userId == userId &&
      other.email == email &&
      other.role == role;

  @override
  int get hashCode => Object.hash(userId, email, role);

  /// Omits the email on purpose: logs and test failures must not print personal data.
  @override
  String toString() => 'LeagueMember($userId, ${role.value})';
}
