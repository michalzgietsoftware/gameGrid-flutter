/// Account role of the signed-in user (S137, decision 0023). Wire names are the SQL values of
/// `user_capability` plus `statistician`, which `my_account_roles` derives from a staff link.
enum AccountRole {
  organizer('organizer'),
  teamOwner('team_owner'),
  referee('referee'),
  statistician('statistician');

  const AccountRole(this.wire);

  /// The value sent by `my_account_roles`.
  final String wire;

  /// The role of [wire], or null for a value this app version does not know (skipped, not an error).
  static AccountRole? fromWire(String wire) {
    for (final role in values) {
      if (role.wire == wire) return role;
    }
    return null;
  }
}
