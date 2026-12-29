import 'account_role.dart';

/// One account of the admin panel's user search (S143, `admin_search_users`).
///
/// [roles] are the stored account roles; a role this app version does not know is skipped.
/// The server sends nothing else of the account (no password hash, token or metadata).
class AdminUser {
  const AdminUser({
    required this.userId,
    required this.email,
    required this.fullName,
    required this.emailConfirmed,
    required this.createdAt,
    required this.lastSignInAt,
    required this.roles,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    return AdminUser(
      userId: json['user_id'] as String,
      email: json['email'] as String? ?? '',
      fullName: json['full_name'] as String?,
      emailConfirmed: json['email_confirmed'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      lastSignInAt: json['last_sign_in_at'] == null
          ? null
          : DateTime.parse(json['last_sign_in_at'] as String).toUtc(),
      roles: {
        for (final wire in (json['roles'] as List? ?? const []))
          ?AccountRole.fromWire(wire as String),
      },
    );
  }

  final String userId;
  final String email;

  /// The profile name, or null when the account has none.
  final String? fullName;
  final bool emailConfirmed;

  /// UTC from the server; the page shows it in local time.
  final DateTime createdAt;

  /// Null when the account never signed in.
  final DateTime? lastSignInAt;
  final Set<AccountRole> roles;

  /// This account with [roles] replaced (after a successful grant or revoke).
  AdminUser withRoles(Set<AccountRole> roles) => AdminUser(
    userId: userId,
    email: email,
    fullName: fullName,
    emailConfirmed: emailConfirmed,
    createdAt: createdAt,
    lastSignInAt: lastSignInAt,
    roles: roles,
  );

  /// This account with a new [fullName] (after a successful name change, S144).
  AdminUser withFullName(String fullName) => AdminUser(
    userId: userId,
    email: email,
    fullName: fullName,
    emailConfirmed: emailConfirmed,
    createdAt: createdAt,
    lastSignInAt: lastSignInAt,
    roles: roles,
  );

  /// This account with a new [email], confirmed (after a successful e-mail change, S144: the admin's
  /// change is confirmed at once).
  AdminUser withEmail(String email) => AdminUser(
    userId: userId,
    email: email,
    fullName: fullName,
    emailConfirmed: true,
    createdAt: createdAt,
    lastSignInAt: lastSignInAt,
    roles: roles,
  );
}
