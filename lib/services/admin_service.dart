import '../domain/result.dart';
import '../models/account_role.dart';
import '../models/admin_audit_entry.dart';
import '../models/admin_user.dart';

/// What `admin_set_user_role` did.
enum RoleChange { granted, revoked, unchanged }

/// The platform admin's panel (S143, S144, decision 0024): account search, account roles, audit log, and the
/// account actions (password reset link, name, e-mail).
///
/// Every call is refused by the database with `Forbidden` unless the caller holds `platform_admin`;
/// hiding the panel is only the mirror. Implemented by `supabase/supabase_admin_service.dart`; tests use
/// `test/fakes/fake_admin_service.dart`.
abstract interface class AdminService {
  /// Accounts whose e-mail or name contains [query] (case-insensitive; empty lists everyone), by e-mail.
  /// The server caps [limit] at 100.
  Future<Result<List<AdminUser>>> searchUsers(
    String query, {
    int limit = 50,
    int offset = 0,
  });

  /// Grants ([on] true) or revokes an account role of [userId]. `platform_admin` is refused with
  /// `Conflict(roleNotAssignable)`; an unknown user is `NotFound`.
  Future<Result<RoleChange>> setUserRole(
    String userId,
    AccountRole role, {
    required bool on,
  });

  /// The admin audit log, newest first. The server caps [limit] at 100.
  Future<Result<List<AdminAuditEntry>>> auditEntries({
    int limit = 50,
    int offset = 0,
  });

  /// Sends the account a password reset link (Edge Function `admin-account`, S144). The admin never sets or sees a
  /// password. An account without an e-mail is `Conflict(businessRuleViolation)`, an unknown one `NotFound`, and
  /// too many actions in a minute `Conflict(rateLimited)`.
  Future<Result<void>> sendPasswordReset(String userId);

  /// Changes the e-mail of the account at once, without a confirmation mail, and signs the user out everywhere
  /// (`admin-account`, S144). `Conflict(emailTaken)` for an address of another account, `Conflict(sameEmail)` for the
  /// current one, `Validation({'email': 'invalid'})` for an address that does not look like one.
  Future<Result<void>> changeEmail(String userId, String email);

  /// Changes the full name of the account (RPC `admin_update_full_name`, S144). The server trims it and refuses an
  /// empty one (`Validation({'fullName': 'required'})`) or one over 100 characters (`tooLong`).
  Future<Result<void>> updateFullName(String userId, String fullName);
}
