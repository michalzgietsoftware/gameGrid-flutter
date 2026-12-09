/// A referee claim token issued by `create_referee_invite` (S86). The plain [token] is returned once;
/// the server keeps only its hash. Never log the token: [toString] omits it.
class RefereeInvite {
  const RefereeInvite({required this.token, required this.expiresAt});

  /// Reads the RPC result `{"token": "...", "expires_at": "..."}`.
  factory RefereeInvite.fromJson(Map<String, dynamic> json) => RefereeInvite(
    token: json['token'] as String,
    expiresAt: DateTime.parse(json['expires_at'] as String),
  );

  /// Base64url claim token (22 characters).
  final String token;

  /// When the token stops working (server clock, `timestamptz`).
  final DateTime expiresAt;

  @override
  String toString() => 'RefereeInvite(expires $expiresAt)';
}
