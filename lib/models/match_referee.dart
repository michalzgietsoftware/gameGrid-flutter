/// State of one referee assignment (S63, `match_referee_status`).
///
/// [pending] and [confirmed] are active: one per match. [declined] and [expired] are inactive and show a
/// chip; [revoked] shows nothing (the owner removed the referee).
enum RefereeStatus {
  pending,
  confirmed,
  declined,
  expired,
  revoked;

  /// True for the states that hold the match slot.
  bool get isActive => this == pending || this == confirmed;
}

/// A referee assigned to a match, as the league's schedule shows it (S64).
///
/// [displayName] is null for a viewer (the database returns the name to owner and admin only). [avatarUrl]
/// is null when the profile has no picture. Built from `list_league_match_referees` rows, and from the row
/// `assign_match_referee` returns (no name there).
class MatchReferee {
  const MatchReferee({
    required this.matchId,
    required this.userId,
    required this.status,
    this.displayName,
    this.avatarUrl,
  });

  factory MatchReferee.fromJson(Map<String, dynamic> json) {
    return MatchReferee(
      matchId: json['match_id'] as String,
      userId: json['referee_user_id'] as String,
      displayName: json['display_name'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      status: RefereeStatus.values.byName(json['status'] as String),
    );
  }

  final String matchId;

  /// The referee's user id.
  final String userId;

  /// The profile's full name, or null (viewers, or no name).
  final String? displayName;

  final String? avatarUrl;

  final RefereeStatus status;

  @override
  bool operator ==(Object other) =>
      other is MatchReferee &&
      other.matchId == matchId &&
      other.userId == userId &&
      other.displayName == displayName &&
      other.avatarUrl == avatarUrl &&
      other.status == status;

  @override
  int get hashCode =>
      Object.hash(matchId, userId, displayName, avatarUrl, status);

  @override
  String toString() => 'MatchReferee($matchId, $userId, ${status.name})';
}
