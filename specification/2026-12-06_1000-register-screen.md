# S13 Register screen

**Status:** Draft | **Release:** v0.2.0 Auth & Profile | **ID:** S13

**Depends on:** `2026-12-06_0955-login-screen.md`

## TLDR

Sign-up form with confirm-password, verification-email success state and duplicate-email handling.

## Goal

Parity with SCR-REGISTER.

## Non-goals

- No profile fields.
- No terms/consent checkbox (not in old app).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-REGISTER, API-AUTH-REGISTER, flag `auth.registerAccount`, DB trigger `on_auth_user_created`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/auth/register_page.dart` | create | view incl. success state |
| `lib/controllers/register_controller.dart` | create | validation + `signUp` |
| `lib/domain/validators/auth_validators.dart` | change | add `confirmPassword` rule |

## Service API

None in this spec.

## Controller API

```dart
class RegisterController extends ChangeNotifier {
  RegisterController(this._auth);
  Map<String,String> fieldErrors; String? bannerError; bool isSubmitting, succeeded; String? submittedEmail;
  Future<void> submit({required String email, required String password, required String confirm});
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `registerTitle` | Create account | Utwórz konto |
| `registerConfirmPassword` | Confirm password | Powtórz hasło |
| `registerSubmit` | Sign up | Zarejestruj |
| `registerCheckInbox` | We sent a verification email to {email}. Click the link to activate your account. | Wysłaliśmy wiadomość weryfikacyjną na {email}. Kliknij link, aby aktywować konto. |
| `registerGoToSignIn` | Go to sign in | Przejdź do logowania |
| `registerEmailExists` | A user with this email address already exists | Użytkownik z tym adresem e-mail już istnieje |
| `validationPasswordMin` | Password must be at least 8 characters | Hasło musi mieć co najmniej 8 znaków |
| `validationPasswordsMismatch` | Passwords do not match | Hasła nie są takie same |

## Acceptance criteria

- [ ] Validation order and messages as in the old zod schema: email required/format, password required then min 8, confirm required then equality.
- [ ] `emailRedirectTo = siteUrl + /auth/callback` (see S15 for the callback route).
- [ ] On success the form is replaced by the 'check your inbox' state with the email, plus a 'Go to sign in' button; no automatic sign-in.
- [ ] Already-registered email shows 'A user with this email address already exists'.
- [ ] Route guarded by `flags.registerAccount`.

## Tests to write

- `test/controllers/register_controller_test.dart`: validation matrix, success, duplicate email, generic failure
- `test/pages/auth/register_page_test.dart`: success state rendering

## Open questions

- See S10 open question on duplicate-email detection with email confirmation enabled.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
