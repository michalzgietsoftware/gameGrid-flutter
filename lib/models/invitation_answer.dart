import 'league_member.dart';

/// The answer to a league invitation in the app (S142, `respond_league_invitation`). [accepted] is false
/// for a decline. The league and role are those of the invitation (on accept an existing member keeps its
/// own role, as with the token path).
class InvitationAnswer {
  const InvitationAnswer({
    required this.accepted,
    required this.leagueId,
    required this.role,
  });

  factory InvitationAnswer.fromJson(Map<String, dynamic> json) =>
      InvitationAnswer(
        accepted: json['result'] == 'accepted',
        leagueId: json['league_id'] as String,
        role: LeagueRole.fromJson(json['role'] as String),
      );

  final bool accepted;
  final String leagueId;
  final LeagueRole role;
}
