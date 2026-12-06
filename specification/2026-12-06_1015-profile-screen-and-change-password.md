# S16 Profile screen and change password

**Status:** Draft | **Release:** v0.2.0 Auth & Profile | **ID:** S16

**Depends on:** `2026-12-06_0945-auth-service-and-session-controller.md`, `2026-12-06_0955-login-screen.md`

## TLDR

`/profile` with two sections: account information (email, user id) and change password (current, new, confirm) which signs the user out afterwards. Hosts the language selector (S02).

## Goal

Parity with SCR-PROFILE.

## Non-goals

- No avatar/name editing (`profiles` table stays unused, as before).
- No account deletion.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-PROFILE, API-AUTH-UPDATE (old_password branch).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/profile/profile_page.dart` | create | responsive: side nav on wide, tabs on narrow |
| `lib/pages/profile/change_password_form.dart` | create | form widget |
| `lib/controllers/change_password_controller.dart` | create | validation + `changePassword` |

## Service API

None in this spec.

## Controller API

```dart
class ChangePasswordController extends ChangeNotifier {
  Map<String,String> fieldErrors; bool isSubmitting, succeeded;
  Future<void> submit({required String oldPassword, required String newPassword, required String confirm});
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `profileTitle` | Profile | Profil |
| `profileAccountInfo` | Account information | Informacje o koncie |
| `profileUserId` | User ID | ID użytkownika |
| `profileChangePassword` | Change password | Zmień hasło |
| `profileCurrentPassword` | Current password | Obecne hasło |
| `profilePasswordChangedLogout` | After changing your password, you will be logged out. | Po zmianie hasła zostaniesz wylogowany. |
| `profilePasswordChanged` | Password changed successfully! | Hasło zostało zmienione! |
| `profileCurrentPasswordWrong` | Current password is incorrect | Obecne hasło jest nieprawidłowe |

## Acceptance criteria

- [ ] Validation: current password required; new password min 8; confirmation equals new; field-level errors.
- [ ] Wrong current password -> error on the current-password field and the field is cleared.
- [ ] Success -> snackbar 'Password changed successfully!' then sign-out and navigation to `/login` after 3 s (with a 'Redirect now' action).
- [ ] Email and user id shown read-only (user id selectable).

## Tests to write

- `test/controllers/change_password_controller_test.dart`: validation matrix, wrong old password, success triggers sign-out
- `test/pages/profile/profile_page_test.dart`: renders both sections

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
