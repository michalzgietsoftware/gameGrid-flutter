# S14 Reset password request screen

**Status:** Draft | **Release:** v0.2.0 Auth & Profile | **ID:** S14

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

- [ ] `redirectTo = siteUrl + /auth/callback?type=recovery` (route in S15).
- [ ] Success message identical for known/unknown email; the message mentions the 1-hour validity.
- [ ] Network failure shows the generic error; validation failure shows the email error.

## Tests to write

- `test/controllers/reset_password_controller_test.dart`: invalid email, success, network error

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
