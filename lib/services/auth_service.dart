import '../domain/result.dart';
import '../models/app_user.dart';
import '../models/auth_models.dart';

/// Authentication: sign-in, registration, password reset and the session state stream.
///
/// Every operation returns a [Result]; controllers never see a raw auth exception. Implemented by
/// `supabase/supabase_auth_service.dart`; tests use `test/fakes/fake_auth_service.dart`.
abstract class AuthService {
  /// The signed-in user, or null when there is no session.
  AppUser? get currentUser;

  /// Session changes: signedIn, signedOut, passwordRecovery, tokenRefreshed.
  /// The first event after subscribing reflects the stored session (signedIn or signedOut).
  Stream<AuthEvent> get events;

  /// Signs in with email and password. Every rejection is a generic [Validation]; it does not say
  /// whether the password or the confirmation was wrong.
  Future<Result<AppUser>> signIn(String email, String password);

  /// Creates an account. [RegistrationOutcome.needsEmailVerification] when no session came back.
  Future<Result<RegistrationOutcome>> signUp(String email, String password);

  Future<Result<void>> signOut();

  /// Sends a reset email. Ok for unknown emails too (anti-enumeration); only network failures are Err.
  Future<Result<void>> requestPasswordReset(String email);

  /// Sets the password of the current session (recovery flow). No re-authentication, no sign-out.
  Future<Result<void>> setNewPassword(String newPassword);

  /// Re-authenticates with [oldPassword], updates the password, then signs out.
  /// A wrong old password is `Validation({'oldPassword': ...})`.
  Future<Result<void>> changePassword(String oldPassword, String newPassword);
}
