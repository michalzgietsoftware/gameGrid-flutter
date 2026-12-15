import '../domain/result.dart';

/// The signed-in user's profile settings (S104). Only the email language is stored here for now.
///
/// Every method returns a [Result]. Implemented by `supabase/supabase_profile_service.dart`; tests use
/// `test/fakes/fake_profile_service.dart`.
abstract class ProfileService {
  /// Stores the language the app email should use: `en` or `pl`. Writes the signed-in user's own row
  /// (RLS: `profiles_update`); no session is Unauthenticated, an unknown code is a Validation error.
  Future<Result<void>> setPreferredLocale(String languageCode);
}
