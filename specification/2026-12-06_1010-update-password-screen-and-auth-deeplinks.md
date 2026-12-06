# S15 Update password screen and auth callback / deep links

**Status:** Draft | **Release:** v0.2.0 Auth & Profile | **ID:** S15

**Depends on:** `2026-12-06_0945-auth-service-and-session-controller.md`, `2026-12-06_0950-route-guard-and-redirects.md`, `2026-12-06_1005-reset-password-request-screen.md`

## TLDR

Handle the links in verification and recovery emails on web and mobile: an `/auth/callback` route (web) and an app deep link scheme (mobile), then the `/update-password` form for the recovery session.

## Goal

Replace `/api/auth/callback` (PKCE code exchange + redirect) with supabase_flutter's built-in link handling and keep the user-visible outcomes.

## Non-goals

- No change of the Supabase email templates beyond redirect URLs (documented, done by owner in the dashboard).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-AUTH-CALLBACK, SCR-UPDATE-PW, API-AUTH-UPDATE (recovery branch), Q-16.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/auth/update_password_page.dart` | create | view |
| `lib/controllers/update_password_controller.dart` | create | validation + `setNewPassword` |
| `lib/pages/auth/auth_callback_page.dart` | create | web: reads `type`, `error`, `error_description`; waits for session; redirects |
| `android/app/src/main/AndroidManifest.xml` | change | intent filter for `io.gamegrid.app://auth-callback` |
| `ios/Runner/Info.plist` | change | URL scheme |
| `docs/auth-redirect-urls.md` | create | list of URLs to add to Supabase Auth > URL configuration (site URL, web origin `/auth/callback`, mobile scheme) |

## Service API

None in this spec.

## Controller API

```dart
class UpdatePasswordController extends ChangeNotifier {
  Map<String,String> fieldErrors; String? bannerError; bool isSubmitting, succeeded, linkExpired;
  Future<void> submit({required String password, required String confirm});
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `updatePasswordTitle` | Set a new password | Ustaw nowe hasło |
| `updatePasswordNew` | New password | Nowe hasło |
| `updatePasswordSubmit` | Update password | Zmień hasło |
| `updatePasswordDone` | Password successfully updated | Hasło zostało zmienione |
| `updatePasswordExpired` | Reset link has expired or is invalid. Please request a new password reset. | Link wygasł lub jest nieprawidłowy. Poproś o nowy link do resetu hasła. |

## Acceptance criteria

- [ ] After the recovery link the user lands on `/update-password` with `recoveryPending == true`; submitting valid matching passwords (min 8) calls `setNewPassword`, shows success and navigates to `/dashboard` (user stays signed in, old behaviour) or `/login` per open question.
- [ ] Expired/invalid link -> 'Reset link has expired or is invalid. Please request a new password reset.' with a link to `/reset-password`.
- [ ] Signup verification link ends on `/dashboard` (signed in) like the old callback; errors go to `/login?error=<desc>`.
- [ ] The set of redirect URLs required in the Supabase project is documented and verified in S53.

## Tests to write

- `test/controllers/update_password_controller_test.dart`: validation, success, expired
- `test/pages/auth/auth_callback_page_test.dart`: error param, type=recovery, no session

## Open questions

- Old UI redirected to login after success while the session stayed active (auto-redirect). Choose: go to dashboard (session active) or sign out and go to login.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
