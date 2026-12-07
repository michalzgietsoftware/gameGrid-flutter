/// Field errors of the auth forms. Pages map them to localised text (`validationEmailInvalid`,
/// `commonRequired`); the domain never returns display strings.
enum AuthFieldError { emailRequired, emailInvalid, passwordRequired }

/// Pure validators for the auth forms (S12 login, shared with S13-S16).
abstract final class AuthValidators {
  /// Same rule as zod `email()` (the legacy validation): local part without a leading dot or a
  /// double dot, a domain of labels, and a TLD of at least two letters. No spaces.
  static final RegExp _email = RegExp(
    r"^(?!\.)(?!.*\.\.)[a-z0-9_'+\-.]*[a-z0-9_+\-]@([a-z0-9][a-z0-9\-]*\.)+[a-z]{2,}$",
    caseSensitive: false,
  );

  /// Email format. Surrounding whitespace is ignored. Empty input is [AuthFieldError.emailRequired].
  static AuthFieldError? email(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return AuthFieldError.emailRequired;
    return _email.hasMatch(trimmed) ? null : AuthFieldError.emailInvalid;
  }

  /// Login password: required, with NO minimum length. Legacy accounts may have short passwords
  /// (decision 0005). Register, reset and change password add their own rules in S13-S16.
  static AuthFieldError? loginPassword(String value) =>
      value.isEmpty ? AuthFieldError.passwordRequired : null;
}
