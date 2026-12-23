/// Client apps that may send a user through the web auth flows (S134, decision 0020).
///
/// The `client` value is informational: it changes the return message and the redirect targets of
/// the auth emails, and it grants nothing. A missing, empty or unknown value is ignored, so the
/// flow stays the plain web flow (contract v1).
enum ClientOrigin {
  volleyref;

  /// Query key that carries the origin on `/register`, `/reset-password`, `/auth/callback` and
  /// `/update-password`.
  static const String queryKey = 'client';

  /// Brand name used in the return message. A brand, so it is not translated.
  String get brandName => switch (this) {
    ClientOrigin.volleyref => 'VolleyRef',
  };

  /// The origin for a query value, or null for a missing, empty or unknown value. Exact match.
  static ClientOrigin? parse(String? raw) {
    if (raw == null) return null;
    for (final origin in ClientOrigin.values) {
      if (origin.name == raw) return origin;
    }
    return null;
  }
}
