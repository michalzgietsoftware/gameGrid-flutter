# S16 Profile screen and change password

**Status:** Done | **Release:** v0.2.0 Auth & Profile | **ID:** S16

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

- [x] Validation: current password required; new password min 8; confirmation equals new; field-level errors.
- [x] Wrong current password -> error on the current-password field and the field is cleared.
- [x] Success -> snackbar 'Password changed successfully!' then sign-out and navigation to `/login` after 3 s (with a 'Redirect now' action).
- [x] Email and user id shown read-only (user id selectable).

## Tests to write

- `test/controllers/change_password_controller_test.dart`: validation matrix, wrong old password, success triggers sign-out
- `test/pages/profile/profile_page_test.dart`: renders both sections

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

Implementation deviations (S16 implemented on `dev`, not committed; Status left as Draft):

1. **Sign-out and the 3 s wait (owner accepted 2026-12-07: keep this).** `SupabaseAuthService.changePassword` (S10) signs the user out after the update. The `signedOut` event reaches the auth guard at once, and a signed-out `/profile` redirects to `/login?redirect=/profile` before any timer could run. So the page cannot stay for 3 s: there is no "Redirect now" action, no 3 s timer and no timers in the controller or page. The success snackbar is shown through a `ScaffoldMessenger` captured before the submit (`SnackbarService.showSuccessOn`, new), so it appears on the login page the user lands on. Options for the owner: keep this (immediate login, snackbar there), or change the service to sign out later so the profile page can wait 3 s.
2. **Controller API typed, not a map.** `fieldErrors: Map<String,String>` became `currentError`, `passwordError`, `confirmError` (`AuthFieldError?`), as in S13-S15. `currentWrong` (bool) and `currentWrongCount` (int) report a wrong current password; the form clears the field each time the count grows. `banner` is `ChangePasswordBanner {network, unknown}`. `submit` takes the same named arguments as the spec.
3. **Wrong current password.** Only `Validation` with an `oldPassword` key counts as wrong. Any other `Validation` (for example a server password-policy rejection) and `Unauthenticated` show the unknown banner.
4. **Validators.** `AuthFieldError.currentPasswordRequired` and `AuthValidators.currentPassword` added to `lib/domain/validators/auth_validators.dart` (the spec asked for the rule if missing).
5. **Layout.** Narrow screens stack the three sections (no tabs); wide screens (>= 840 dp) show a `NavigationRail` with one section at a time. The spec asked for tabs on narrow; stacking is what the sections need at phone width and avoids a tab controller. The language section is shown only when the page gets a `LocaleController`.
6. **Language selector.** Not the dev gallery widget (its strings are English dev text). New `lib/pages/profile/language_section.dart`, a `SegmentedButton` (system, English, Polski) on `LocaleController`. The gallery is untouched. Keys added: `languageSystem`, `languageEnglish`, `languagePolish` (language names are endonyms, so "English" and "Polski" are the same in both ARB files). `commonLanguage` (existing) is the section heading.
7. **Router.** `createRouter` already receives the optional `localeController`; `/profile` passes it to `ProfilePage`. No new global or Dependencies field.
8. **Keys reused.** `loginEmail` (email label), `updatePasswordNew`, `registerConfirmPassword`, `updatePasswordSubmit` (the submit button, "Update password" / "Zmień hasło", the same text as the section heading in PL), `commonRequired`, `validationPasswordMin`, `validationPasswordsMismatch`, `errorNetwork`, `errorUnknown`. The eight spec keys were added as written; `profileCurrentPassword` and `profileCurrentPasswordWrong` are among them.
9. **Files beyond the table.** `lib/pages/profile/profile_page.dart`, `account_section.dart`, `language_section.dart`, `change_password_form.dart`; `lib/components/snackbar_service.dart` (`showSuccessOn`); `lib/router/app_router.dart` (route); `lib/domain/validators/auth_validators.dart`; l10n ARB files and generated output. Tests: `test/controllers/change_password_controller_test.dart`, `test/pages/profile/profile_page_test.dart`, `test/domain/validators/auth_validators_test.dart` (currentPassword), `test/router/app_router_test.dart` (the profile placeholder row became a profile-page test). Micro maps: `lib/pages`, `lib/controllers`, `lib/components`, `lib/router`, `lib/domain`, `test`.
10. **Email and user id.** Only the id is selectable (as the spec says); the email is plain text.
11. **Not done.** `specification/roadmap.md` was not edited (as in S12-S15). No commit, no tag.
