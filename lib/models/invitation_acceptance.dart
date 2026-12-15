import 'league_member.dart';

/// The result of accepting a league invitation (S62, `accept_league_invitation`): the league the
/// caller joined and the role the invitation granted.
///
/// An existing member who accepts keeps the role it already has; the RPC still reports the invited
/// role, so [role] is the role of the invitation, not necessarily the caller's role afterwards.
class InvitationAcceptance {
  const InvitationAcceptance({required this.leagueId, required this.role});

  factory InvitationAcceptance.fromJson(Map<String, dynamic> json) =>
      InvitationAcceptance(
        leagueId: json['league_id'] as String,
        role: LeagueRole.fromJson(json['role'] as String),
      );

  final String leagueId;
  final LeagueRole role;
}
