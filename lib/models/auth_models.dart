/// Auth state changes the app reacts to. Services map Supabase's `AuthChangeEvent` to these;
/// the initial session is mapped to [signedIn] or [signedOut].
enum AuthEvent { signedIn, signedOut, passwordRecovery, tokenRefreshed }

/// What a sign-up produced: a live session, or an email that must be confirmed first.
enum RegistrationOutcome { needsEmailVerification, signedIn }
