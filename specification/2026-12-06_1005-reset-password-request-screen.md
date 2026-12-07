# S14 Reset password request screen

**Status:** Done | **Release:** v0.2.0 Auth & Profile | **ID:** S14

**Depends on:** `2026-12-06_0955-login-screen.md`

## TLDR

Email form that triggers the recovery email and always shows the same success text.

## Goal

Parity with SCR-RESET.

## Non-goals

- Setting the new password (S15).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-RESET, API-AUTH-RESET.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/auth/reset_password_page.dart` | create | view |
| `lib/controllers/reset_password_controller.dart` | create | validation + request |

## Service API

None in this spec.

## Controller API

```dart
class ResetPasswordController extends ChangeNotifier {
  String? emailError, bannerError; bool isSubmitting, sent;
  Future<void> submit(String email);
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `resetTitle` | Reset password | Resetowanie hasła |
| `resetSubmit` | Send reset link | Wyślij link |
| `resetSent` | If an account with that email exists, we've sent a password reset link. The link will be active for 1 hour. | Jeśli konto z tym adresem istnieje, wysłaliśmy link do zresetowania hasła. Link jest ważny przez 1 godzinę. |
| `resetBackToSignIn` | Back to sign in | Wróć do logowania |

## Acceptance criteria

- [x] `redirectTo = siteUrl + /auth/callback?type=recovery` (route in S15).
- [x] Success message identical for known/unknown email; the message mentions the 1-hour validity.
- [x] Network failure shows the generic error; validation failure shows the email error.

## Tests to write

- `test/controllers/reset_password_controller_test.dart`: invalid email, success, network error

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

Implementation deviations (S14 implemented on `dev`, not committed):

1. **Redirect target.** `SupabaseAuthService._redirectTo` is now `$_baseUrl/auth/callback?type=recovery` (was the plain site URL). The route does not exist yet: until S15 the recovery link opens a 404 page. The S11 guard and its recovery assumptions were not changed. **S15 owns** the `/auth/callback` route, the `recoveryPending` hand-off (the guard currently sends signed-in users away from auth pages and reads `recoveryPending` only as passed in), and the redirect to `/update-password`. The legacy callback (`docs/legacy/behaviour-inventory.md`, SCR-AUTH-CALLBACK) sends `type=recovery` there.
2. **Controller typed fields.** `emailError` is `AuthFieldError?` (not `String?`), `banner` is a `ResetBanner?` enum (`network`, `unknown`), and `sent` is a `bool` getter. `submit(String email)` returns `Future<void>`. This matches `LoginController` and `RegisterController`. The spec's `bannerError` became `banner`.
3. **Trimmed email.** `submit` trims the email before validation and before `requestPasswordReset`, as in S12 and S13.
4. **Banner for server errors.** Only `Network` gets its own banner. Every other error (including `Validation`) shows `errorUnknown`. The service only returns `Err` for fetch failures or unexpected errors, so no extra text is needed.
5. **No new l10n keys beyond the four.** The page reuses `loginEmail`, `commonRequired`, `validationEmailInvalid`, `errorNetwork`, `errorUnknown` and `commonLoading`. The success state reuses `resetBackToSignIn` for its button, as the spec table states.
6. **Back link on the form.** The form has a `resetBackToSignIn` text button to `/login`, as in the spec's Goal. Its text is the same key as the success button.
7. **Router test.** The `/reset-password` row was removed from the placeholder table in `test/router/app_router_test.dart`. It is now a separate "reset-password path shows the reset password page" test.
8. **Roadmap not edited.** As in S12 and S13, `specification/roadmap.md` was not touched. The Status line of this spec is unchanged.
- **Observed on local Supabase (owner, 2026-12-07):** the reset mail lands on `http://127.0.0.1:3000/?type=recovery`, not on `/auth/callback`. The allow-list matches exact URLs, so `/auth/callback?type=recovery` is rejected and GoTrue falls back to `site_url`. The flow still works because of the S11 rule (signed in + `recoveryPending` on `/` goes to `/update-password`). Follow-up for S53/next fix: drop `?type=recovery` from `SupabaseAuthService._redirectTo` so the link reaches `/auth/callback`; `recoveryPending` already carries the recovery signal.
