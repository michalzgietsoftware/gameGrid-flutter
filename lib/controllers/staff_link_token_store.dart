/// Keeps a statistician link token between the link page and the sign-in redirect (S109).
///
/// The auth guard drops the fragment when it sends a signed-out visitor to sign-in, and a query
/// parameter would put the token in the URL. So the link page stores the token here, and the router
/// keeps one store for its life: after sign-in the same page reads it back. Memory only: a reload or a
/// new tab loses it, and the invitee opens the link again. Not logged, never written to storage.
class StaffLinkTokenStore {
  String? _token;

  /// The stored token, or null.
  String? get token => _token;

  /// Stores [token] for the next visit of the link page.
  void remember(String token) => _token = token;

  /// Forgets the token (after an accept or a refusal that spends it).
  void clear() => _token = null;
}
