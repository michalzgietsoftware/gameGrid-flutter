/// A referee found by the picker search (`search_referees`, S105).
///
/// Only the fields the picker shows: the user id, the display name and the avatar. [isFavourite] is true
/// for a favourite of the league. The e-mail is never sent to the client, so it is not a field here.
class RefereeCandidate {
  const RefereeCandidate({
    required this.userId,
    this.displayName,
    this.avatarUrl,
    this.isFavourite = false,
  });

  factory RefereeCandidate.fromJson(Map<String, dynamic> json) {
    return RefereeCandidate(
      userId: json['user_id'] as String,
      displayName: json['display_name'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      isFavourite: json['is_favourite'] as bool? ?? false,
    );
  }

  final String userId;

  /// The profile's full name; null when the profile has none.
  final String? displayName;

  final String? avatarUrl;

  /// True when the referee is a favourite of the league searched.
  final bool isFavourite;

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'display_name': displayName,
    'avatar_url': avatarUrl,
    'is_favourite': isFavourite,
  };

  @override
  bool operator ==(Object other) =>
      other is RefereeCandidate &&
      other.userId == userId &&
      other.displayName == displayName &&
      other.avatarUrl == avatarUrl &&
      other.isFavourite == isFavourite;

  @override
  int get hashCode => Object.hash(userId, displayName, avatarUrl, isFavourite);

  @override
  String toString() =>
      'RefereeCandidate($userId, $displayName, favourite: $isFavourite)';
}
