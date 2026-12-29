// Enums and rows of the roster (`team_people`, S93). Wire names are the SQL enum labels.
//
// Personal data: a [TeamPerson] is shown only to the managers of its team (S90 section 8). Its
// `toString` never prints names.

/// A roster role (`team_role`). A person may hold several roles, at most once each.
enum TeamRole {
  player('player'),
  captain('captain'),
  headCoach('head_coach'),
  assistantCoach('assistant_coach'),
  statistician('statistician'),
  physiotherapist('physiotherapist'),
  doctor('doctor'),
  teamManager('team_manager'),
  boardMember('board_member'),
  president('president');

  const TeamRole(this.wire);

  final String wire;

  /// A staff role: every role except player and captain (captain is a player attribute).
  bool get isStaff => this != TeamRole.player && this != TeamRole.captain;

  static TeamRole fromWire(String wire) => values.firstWhere(
    (role) => role.wire == wire,
    orElse: () => throw FormatException('unknown team_role: $wire'),
  );
}

/// Playing position (`volleyball_position`). Required for a player, null otherwise.
enum VolleyballPosition {
  setter('setter'),
  outsideHitter('outside_hitter'),
  opposite('opposite'),
  middleBlocker('middle_blocker'),
  libero('libero'),
  defensiveSpecialist('defensive_specialist');

  const VolleyballPosition(this.wire);

  final String wire;

  static VolleyballPosition fromWire(String wire) => values.firstWhere(
    (position) => position.wire == wire,
    orElse: () => throw FormatException('unknown volleyball_position: $wire'),
  );
}

/// Gender (`person_gender`), optional.
enum PersonGender {
  female('female'),
  male('male'),
  other('other');

  const PersonGender(this.wire);

  final String wire;

  static PersonGender fromWire(String wire) => values.firstWhere(
    (gender) => gender.wire == wire,
    orElse: () => throw FormatException('unknown person_gender: $wire'),
  );
}

/// One person of a team roster, a row of `team_people`.
///
/// The fields are all the non-secret columns. [publicConsentAt] and [publicConsentBy] are set by the
/// database trigger (S93); the client never writes them. [createdAt] and [updatedAt] may be null on a
/// draft that the form builds before the first save (see `roster_rules.dart`).
class TeamPerson {
  const TeamPerson({
    required this.id,
    required this.teamProfileId,
    required this.firstName,
    required this.lastName,
    this.alias,
    this.heightCm,
    this.gender,
    this.birthYear,
    this.isMinor = false,
    this.roles = const [],
    this.jerseyNumber,
    this.position,
    this.publicConsentAt,
    this.publicConsentBy,
    this.consentTextVersion,
    this.createdAt,
    this.updatedAt,
    this.isAccountLinked = false,
  });

  factory TeamPerson.fromJson(Map<String, dynamic> json) => TeamPerson(
    id: json['id'] as String,
    teamProfileId: json['team_profile_id'] as String,
    firstName: json['first_name'] as String,
    lastName: json['last_name'] as String,
    alias: json['alias'] as String?,
    heightCm: json['height_cm'] as int?,
    gender: _optional(json['gender'], PersonGender.fromWire),
    birthYear: json['birth_year'] as int?,
    isMinor: json['is_minor'] as bool,
    roles: [
      for (final role in json['roles'] as List<dynamic>)
        TeamRole.fromWire(role as String),
    ],
    jerseyNumber: json['jersey_number'] as int?,
    position: _optional(json['position'], VolleyballPosition.fromWire),
    publicConsentAt: _instant(json['public_consent_at']),
    publicConsentBy: json['public_consent_by'] as String?,
    consentTextVersion: json['consent_text_version'] as String?,
    createdAt: _instant(json['created_at']),
    updatedAt: _instant(json['updated_at']),
    // Only the fact of a link reaches the client, never the account id (S108, S90 section 8).
    isAccountLinked: json['user_id'] != null,
  );

  final String id;
  final String teamProfileId;
  final String firstName;
  final String lastName;
  final String? alias;

  /// Height in centimetres (100 to 250), or null.
  final int? heightCm;
  final PersonGender? gender;

  /// Year of birth (1900 to 2100). A full birth date is never stored (S90 section 8).
  final int? birthYear;

  /// The checkbox; the full rule is `isMinor(...)` in `roster_rules.dart` (checkbox or age).
  final bool isMinor;

  final List<TeamRole> roles;

  /// Jersey number (0 to 99), set for a player only.
  final int? jerseyNumber;

  /// Position, set for a player only.
  final VolleyballPosition? position;

  /// When the public display consent was attested (server time), or null when withdrawn.
  final DateTime? publicConsentAt;

  /// True when a statistician entry is linked to an account (S108 `user_id`). The account id itself is
  /// not kept here.
  final bool isAccountLinked;

  /// The account that attested the consent (`auth.users` id), or null.
  final String? publicConsentBy;

  /// Version of the consent text the manager saw; required together with [publicConsentAt].
  final String? consentTextVersion;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'team_profile_id': teamProfileId,
    'first_name': firstName,
    'last_name': lastName,
    'alias': alias,
    'height_cm': heightCm,
    'gender': gender?.wire,
    'birth_year': birthYear,
    'is_minor': isMinor,
    'roles': [for (final role in roles) role.wire],
    'jersey_number': jerseyNumber,
    'position': position?.wire,
    'public_consent_at': publicConsentAt?.toUtc().toIso8601String(),
    'public_consent_by': publicConsentBy,
    'consent_text_version': consentTextVersion,
    'created_at': createdAt?.toUtc().toIso8601String(),
    'updated_at': updatedAt?.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is TeamPerson &&
      other.id == id &&
      other.teamProfileId == teamProfileId &&
      other.firstName == firstName &&
      other.lastName == lastName &&
      other.alias == alias &&
      other.heightCm == heightCm &&
      other.gender == gender &&
      other.birthYear == birthYear &&
      other.isMinor == isMinor &&
      _sameRoles(other.roles, roles) &&
      other.jerseyNumber == jerseyNumber &&
      other.position == position &&
      other.publicConsentAt == publicConsentAt &&
      other.publicConsentBy == publicConsentBy &&
      other.consentTextVersion == consentTextVersion &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    teamProfileId,
    firstName,
    lastName,
    alias,
    heightCm,
    gender,
    birthYear,
    isMinor,
    Object.hashAll(roles),
    jerseyNumber,
    position,
    publicConsentAt,
    publicConsentBy,
    consentTextVersion,
    createdAt,
    updatedAt,
  );

  /// Only the id: names and other personal data are not logged.
  @override
  String toString() => 'TeamPerson($id)';
}

/// The editable fields of a person, as the form sends them to the roster service.
///
/// [publicConsent] false withdraws the consent (both fields null). true is a grant or a change of text
/// version: the service then sends the attestation time and [consentTextVersion]; an unchanged consent
/// sends neither (see `TeamRosterService.update`). The database stamps the attester itself.
class TeamPersonInput {
  const TeamPersonInput({
    required this.firstName,
    required this.lastName,
    this.alias,
    this.heightCm,
    this.gender,
    this.birthYear,
    this.isMinor = false,
    this.roles = const [],
    this.jerseyNumber,
    this.position,
    this.publicConsent = false,
    this.consentTextVersion,
  });

  final String firstName;
  final String lastName;
  final String? alias;
  final int? heightCm;
  final PersonGender? gender;

  /// Computed by the form from the typed age; the full birth date is never sent.
  final int? birthYear;
  final bool isMinor;
  final List<TeamRole> roles;
  final int? jerseyNumber;
  final VolleyballPosition? position;
  final bool publicConsent;

  /// Version of the consent text shown with [publicConsent]. Sent as is; null with consent is refused
  /// by the database (S93 consent fields).
  final String? consentTextVersion;
}

T? _optional<T>(Object? value, T Function(String) fromWire) =>
    value == null ? null : fromWire(value as String);

DateTime? _instant(Object? value) =>
    value == null ? null : DateTime.parse(value as String).toUtc();

bool _sameRoles(List<TeamRole> a, List<TeamRole> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
