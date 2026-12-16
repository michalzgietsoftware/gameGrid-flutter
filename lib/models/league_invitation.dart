import 'league_member.dart';

/// A pending invitation of a league, as listed to its owner (S61). Only pending rows are read: not
/// accepted and not revoked. The token hash is never read (the column is not granted to clients, S59).
class LeagueInvitation {
  const LeagueInvitation({
    required this.id,
    required this.email,
    required this.role,
    required this.createdAt,
    required this.expiresAt,
  });

  factory LeagueInvitation.fromJson(Map<String, dynamic> json) =>
      LeagueInvitation(
        id: json['id'] as String,
        email: json['email'] as String,
        role: LeagueRole.fromJson(json['role'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
        expiresAt: DateTime.parse(json['expires_at'] as String),
      );

  final String id;

  /// The invited address (lower case, as stored).
  final String email;

  /// Admin or viewer; the owner is never granted by an invitation.
  final LeagueRole role;

  final DateTime createdAt;

  /// The invitation stops working at this instant (seven days after creation).
  final DateTime expiresAt;

  /// True when [now] is at or after [expiresAt]. The invitation is still listed, as expired.
  bool isExpired(DateTime now) => !expiresAt.isAfter(now);

  @override
  bool operator ==(Object other) =>
      other is LeagueInvitation &&
      other.id == id &&
      other.email == email &&
      other.role == role &&
      other.createdAt == createdAt &&
      other.expiresAt == expiresAt;

  @override
  int get hashCode => Object.hash(id, email, role, createdAt, expiresAt);
}
