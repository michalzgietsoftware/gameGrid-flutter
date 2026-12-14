import 'match.dart';

/// The league columns the public match page needs (`league:league_id(id,name,season_name,user_id,is_public)`).
class LeagueInfo {
  const LeagueInfo({
    required this.id,
    required this.name,
    required this.seasonName,
    required this.ownerId,
    required this.isPublic,
    this.archivedAt,
  });

  factory LeagueInfo.fromJson(Map<String, dynamic> json) => LeagueInfo(
    id: json['id'] as String,
    name: json['name'] as String,
    seasonName: json['season_name'] as String,
    ownerId: json['user_id'] as String,
    isPublic: json['is_public'] as bool,
    archivedAt: json['archived_at'] == null
        ? null
        : DateTime.parse(json['archived_at'] as String),
  );

  final String id;
  final String name;
  final String seasonName;

  /// Owner (`leagues.user_id`, the auth user id).
  final String ownerId;

  /// True when anyone (also signed-out visitors) can read the league.
  final bool isPublic;

  /// Set when the league is archived (soft delete, `leagues.archived_at`).
  final DateTime? archivedAt;

  bool get isArchived => archivedAt != null;

  @override
  String toString() => 'LeagueInfo($id, $name, public: $isPublic)';
}

/// A match with the teams embedded, plus the league it belongs to (S42).
class MatchDetail {
  const MatchDetail({required this.match, required this.league});

  /// Reads the match columns and the nested `league` object of one row.
  factory MatchDetail.fromJson(Map<String, dynamic> json) => MatchDetail(
    match: Match.fromJson(json),
    league: LeagueInfo.fromJson(json['league'] as Map<String, dynamic>),
  );

  final Match match;
  final LeagueInfo league;

  @override
  String toString() => 'MatchDetail($match, $league)';
}
