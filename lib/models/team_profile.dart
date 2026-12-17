/// Role of the signed-in user in a team profile (`team_manager_role`, S92). Wire names are the SQL labels.
enum TeamManagerRole {
  owner('owner'),
  manager('manager');

  const TeamManagerRole(this.wire);

  /// The value stored in the database and sent in JSON.
  final String wire;

  static TeamManagerRole fromWire(String wire) => values.firstWhere(
    (role) => role.wire == wire,
    orElse: () => throw FormatException('unknown team_manager_role: $wire'),
  );
}

/// A team profile (`team_profiles`, S92): the manager-side identity of a team, independent of leagues.
///
/// [myRole] is the role of the signed-in user, taken from `team_managers` by the service; it is null
/// when the profile was read without that embed. The JSON keys are the column names, plus `my_role`.
class TeamProfile {
  const TeamProfile({
    required this.id,
    required this.name,
    this.city,
    this.description,
    this.logoUrl,
    required this.isPublic,
    this.myRole,
  });

  factory TeamProfile.fromJson(Map<String, dynamic> json) => TeamProfile(
    id: json['id'] as String,
    name: json['name'] as String,
    city: json['city'] as String?,
    description: json['description'] as String?,
    logoUrl: json['logo_url'] as String?,
    isPublic: json['is_public'] as bool,
    myRole: json['my_role'] == null
        ? null
        : TeamManagerRole.fromWire(json['my_role'] as String),
  );

  final String id;
  final String name;
  final String? city;
  final String? description;

  /// Public URL of the logo, or null when there is none (the logo is not written by S96).
  final String? logoUrl;

  /// Whether the team is listed publicly (owner choice; S95 computes the effective value).
  final bool isPublic;

  final TeamManagerRole? myRole;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'city': city,
    'description': description,
    'logo_url': logoUrl,
    'is_public': isPublic,
    'my_role': myRole?.wire,
  };

  @override
  bool operator ==(Object other) =>
      other is TeamProfile &&
      other.id == id &&
      other.name == name &&
      other.city == city &&
      other.description == description &&
      other.logoUrl == logoUrl &&
      other.isPublic == isPublic &&
      other.myRole == myRole;

  @override
  int get hashCode =>
      Object.hash(id, name, city, description, logoUrl, isPublic, myRole);

  /// Only the id and the role: the name is not logged.
  @override
  String toString() => 'TeamProfile($id, ${myRole?.wire ?? 'no role'})';
}
