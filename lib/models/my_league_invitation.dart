import 'league_member.dart';

/// A pending league invitation of the signed-in user (S142, `my_league_invitations`): the league, its
/// season, the role the invitation grants and the inviter's name. The token is never part of it.
class MyLeagueInvitation {
  const MyLeagueInvitation({
    required this.id,
    required this.leagueId,
    required this.leagueName,
    required this.season,
    required this.role,
    required this.invitedByName,
    required this.createdAt,
    required this.expiresAt,
  });

  factory MyLeagueInvitation.fromJson(Map<String, dynamic> json) =>
      MyLeagueInvitation(
        id: json['id'] as String,
        leagueId: json['league_id'] as String,
        leagueName: json['league_name'] as String,
        season: json['season'] as String,
        role: LeagueRole.fromJson(json['role'] as String),
        invitedByName: json['invited_by_name'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        expiresAt: DateTime.parse(json['expires_at'] as String),
      );

  /// The invitation id (the key for [InvitationAcceptService.respond]).
  final String id;
  final String leagueId;
  final String leagueName;

  /// The season name of the league.
  final String season;

  /// Admin or viewer; the owner is never granted by an invitation.
  final LeagueRole role;

  /// The inviter's full name, or null when the profile has none.
  final String? invitedByName;

  final DateTime createdAt;
  final DateTime expiresAt;
}
