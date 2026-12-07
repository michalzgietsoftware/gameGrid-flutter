# S13 Register screen

**Status:** Done | **Release:** v0.2.0 Auth & Profile | **ID:** S13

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

- [x] Validation order and messages as in the old zod schema: email required/format, password required then min 8, confirm required then equality.
- [x] `emailRedirectTo = siteUrl + /auth/callback` (see S15 for the callback route).
- [x] On success the form is replaced by the 'check your inbox' state with the email, plus a 'Go to sign in' button; no automatic sign-in.
- [x] Already-registered email shows 'A user with this email address already exists'.
- [x] Route guarded by `flags.registerAccount`.

## Tests to write

- `test/controllers/register_controller_test.dart`: validation matrix, success, duplicate email, generic failure
- `test/pages/auth/register_page_test.dart`: success state rendering

## Open questions

- See S10 open question on duplicate-email detection with email confirmation enabled.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

Implementation deviations (S13 implemented on `dev`, not committed):

1. **Validators.** `AuthFieldError` gained `passwordTooShort`, `confirmRequired` and `passwordsMismatch`. `AuthValidators.password(value)` (required, then min 8 via `passwordMinLength`) and `AuthValidators.confirmPassword(password, confirm)` (required, then equality, compared as typed) were added to `lib/domain/validators/auth_validators.dart`.
2. **Controller field errors are typed, not a map.** `fieldErrors: Map<String,String>` became three getters `emailError`, `passwordError`, `confirmError` (`AuthFieldError?`), as in `LoginController`. The page maps them to l10n. `bannerError: String?` became `banner`, a `RegisterBanner?` enum (`emailAlreadyRegistered`, `network`, `unknown`). `isSubmitting`, `succeeded` and `submittedEmail` are as specified. `submit` returns `Future<void>`.
3. **Both sign-up outcomes succeed.** `needsEmailVerification` and `signedIn` both set `succeeded = true`. There is no automatic navigation.
4. **Submit guard.** A submit is ignored while one is in flight and also after success (no second `signUp` call).
5. **Duplicate email (S10 open question, still open).** `ConflictKind.emailAlreadyRegistered` was added to `lib/domain/app_error.dart`. `SupabaseAuthService.signUp` maps `AuthException` with code `user_already_exists`, or a message containing "already registered" (case-insensitive), to `Conflict(emailAlreadyRegistered)`. The mapping lives in the service, not in `error_mapper.dart`. A success response whose `user.identities` is an empty list (not null) is also `Conflict(emailAlreadyRegistered)`. **This is unverified against the live project.** The tests cover only mocked responses. Confirm with a real sign-up on the hosted project with email confirmation on. No `switch` over `ConflictKind` exists in `lib/components/app_error_message.dart` (it switches over `AppError`, and `Conflict()` shows `errorConflict`), so nothing else changed there.
6. **Redirect URL.** `signUp` uses `emailRedirectTo = siteUrl + '/auth/callback'` (`_signUpRedirectTo`). The reset-password target (`_redirectTo`) is unchanged. The `/auth/callback` route is built in S15, so the link in the sign-up email returns 404 until then. Trailing slashes of the site URL are stripped (`_baseUrl`) for both redirect targets, so SITE_URL `https://x.com/` gives `https://x.com/auth/callback` (AppConfig validates only that it is an http URL). The reset target is now also slash-stripped; for slash-less URLs it is unchanged.
7. **Shared banner.** The private `_ErrorBanner` of the login page moved to `lib/pages/auth/auth_error_banner.dart` as the public `AuthErrorBanner`, used by login and register. This file was not in the spec's file table.
8. **No new l10n keys beyond the 8.** The back link on the form uses `registerGoToSignIn` ("Go to sign in"). Required messages reuse `commonRequired` with `loginEmail`, `loginPassword` or `registerConfirmPassword` as the field name. Server validation errors (`Validation`) map to the generic `errorUnknown` banner, so no server text is shown.
9. **Router tests.** The register-flag test is a whole-app test in `test/router/auth_guard_widget_test.dart` (flag off: `/register` goes to `/`; flag on: `RegisterPage`). The `/register` row of the route table test in `test/router/app_router_test.dart` became a "register path shows the register page" test. The guard itself was not changed.
10. **Roadmap not edited.** As in S12 (its Backtrack item 12), `specification/roadmap.md` was not touched. The Status line of this spec is unchanged.
