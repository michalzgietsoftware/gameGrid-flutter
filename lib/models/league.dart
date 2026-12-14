import 'league_member.dart';

/// Lifecycle status of a league, as stored in the `league_status` enum.
enum LeagueStatus {
  planned('PLANNED'),
  started('STARTED'),
  finished('FINISHED');

  const LeagueStatus(this.value);

  /// The database value.
  final String value;

  /// Parses the database value. Unknown values throw [FormatException]: there is no silent fallback,
  /// so a schema change surfaces as an error instead of a wrong status.
  static LeagueStatus fromJson(String value) {
    for (final status in values) {
      if (status.value == value) return status;
    }
    throw FormatException('Unknown league status', value);
  }

  String toJson() => value;
}

/// A league row with every column the app reads (`leagues` table).
class League {
  const League({
    required this.id,
    required this.userId,
    required this.name,
    required this.seasonName,
    required this.status,
    required this.startDate,
    required this.isPublic,
    required this.createdAt,
    required this.updatedAt,
    required this.version,
    this.finishedAt,
    this.archivedAt,
    this.myRole,
  });

  factory League.fromJson(Map<String, dynamic> json) => League(
    id: json['id'] as String,
    userId: json['user_id'] as String,
    name: json['name'] as String,
    seasonName: json['season_name'] as String,
    status: LeagueStatus.fromJson(json['status'] as String),
    startDate: DateTime.parse(json['start_date'] as String),
    finishedAt: _parseNullableDate(json['finished_at']),
    archivedAt: _parseNullableDate(json['archived_at']),
    isPublic: json['is_public'] as bool,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
    version: json['version'] as int,
    myRole: _parseEmbeddedRole(json['league_members']),
  );

  final String id;

  /// Owner (`leagues.user_id`, the auth user id).
  final String userId;
  final String name;
  final String seasonName;
  final LeagueStatus status;

  /// Scheduled first match date (`timestamptz`, stored as UTC).
  final DateTime startDate;

  /// Set when the league is marked finished (all matches completed).
  final DateTime? finishedAt;

  /// Set when the league is archived (soft delete).
  final DateTime? archivedAt;

  /// True when anyone (also signed-out visitors) can read the league.
  final bool isPublic;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Optimistic-locking counter, bumped by the database on every update.
  final int version;

  /// The signed-in user's role in this league (S58), parsed from an embedded `league_members` row.
  /// Null when the query did not embed one (owner screens, public reads) or the user is not a member.
  /// Not written by [toJson]: it is not a column of `leagues`.
  final LeagueRole? myRole;

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'name': name,
    'season_name': seasonName,
    'status': status.toJson(),
    'start_date': startDate.toUtc().toIso8601String(),
    'finished_at': finishedAt?.toUtc().toIso8601String(),
    'archived_at': archivedAt?.toUtc().toIso8601String(),
    'is_public': isPublic,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'version': version,
  };

  League copyWith({
    String? id,
    String? userId,
    String? name,
    String? seasonName,
    LeagueStatus? status,
    DateTime? startDate,
    DateTime? finishedAt,
    DateTime? archivedAt,
    bool? isPublic,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? version,
    LeagueRole? myRole,
  }) => League(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    name: name ?? this.name,
    seasonName: seasonName ?? this.seasonName,
    status: status ?? this.status,
    startDate: startDate ?? this.startDate,
    finishedAt: finishedAt ?? this.finishedAt,
    archivedAt: archivedAt ?? this.archivedAt,
    isPublic: isPublic ?? this.isPublic,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    version: version ?? this.version,
    myRole: myRole ?? this.myRole,
  );

  @override
  bool operator ==(Object other) =>
      other is League &&
      other.id == id &&
      other.userId == userId &&
      other.name == name &&
      other.seasonName == seasonName &&
      other.status == status &&
      other.startDate == startDate &&
      other.finishedAt == finishedAt &&
      other.archivedAt == archivedAt &&
      other.isPublic == isPublic &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      other.version == version &&
      other.myRole == myRole;

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    name,
    seasonName,
    status,
    startDate,
    finishedAt,
    archivedAt,
    isPublic,
    createdAt,
    updatedAt,
    version,
    myRole,
  );

  @override
  String toString() => 'League($id, $name, ${status.value})';
}

DateTime? _parseNullableDate(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

/// PostgREST answers a to-many embed as a list and a single row as a map. The membership embed of
/// a league holds at most the caller's own row, so the first element is that row.
LeagueRole? _parseEmbeddedRole(Object? embed) {
  final Object? row = switch (embed) {
    List() when embed.isNotEmpty => embed.first,
    Map() => embed,
    _ => null,
  };
  if (row is! Map) return null;
  return LeagueRole.fromJson(row['role'] as String);
}
