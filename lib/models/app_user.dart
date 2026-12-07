/// The signed-in account as the app sees it. Built by the auth service from the Supabase user.
class AppUser {
  const AppUser({required this.id, required this.email, this.emailConfirmedAt});

  /// Auth user id (UUID).
  final String id;

  /// Login email. Empty when the account has no email (for example phone-only accounts).
  final String email;

  /// When the email was confirmed, or null while it is unconfirmed.
  final DateTime? emailConfirmedAt;

  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.id == id &&
      other.email == email &&
      other.emailConfirmedAt == emailConfirmedAt;

  @override
  int get hashCode => Object.hash(id, email, emailConfirmedAt);

  @override
  String toString() => 'AppUser($id, $email)';
}
