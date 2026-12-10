# S15 Update password screen and auth callback / deep links

**Status:** Done | **Release:** v0.2.0 Auth & Profile | **ID:** S15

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

- [x] After the recovery link the user lands on `/update-password` with `recoveryPending == true`; submitting valid matching passwords (min 8) calls `setNewPassword`, shows success and navigates to `/dashboard` (user stays signed in, old behaviour) or `/login` per open question.
- [x] Expired/invalid link -> 'Reset link has expired or is invalid. Please request a new password reset.' with a link to `/reset-password`.
- [x] Signup verification link ends on `/dashboard` (signed in) like the old callback; errors go to `/login?error=<desc>`.
- [x] The set of redirect URLs required in the Supabase project is documented and verified in S53.

## Tests to write

- `test/controllers/update_password_controller_test.dart`: validation, success, expired
- `test/pages/auth/auth_callback_page_test.dart`: error param, type=recovery, no session

## Open questions

- Old UI redirected to login after success while the session stayed active (auto-redirect). Choose: go to dashboard (session active) or sign out and go to login.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

Implementation deviations (S15, same change as the code; Status left as Draft):

1. **Open question decided, owner confirmed 2026-12-07.** After a successful password change the user stays signed in and goes to `/dashboard` after 3 s (the success text stays visible meanwhile; legacy SCR-PROFILE used 3 s too). Not `/login`.
2. **Controller API typed, not a map.** `UpdatePasswordController` exposes `passwordError` and `confirmError` (`AuthFieldError?`, like S12-S14) instead of `Map<String,String> fieldErrors`, and `banner` (`UpdatePasswordBanner {network, unknown}`) instead of `bannerError`. It takes the `SessionController` in its constructor (positional `this._auth`, then the session) so that success clears `recoveryPending`.
3. **`Validation` and `Unauthenticated` both mean "link expired".** As the spec says. A server-side password-policy rejection (422) also gets the expired-link text, because `setNewPassword` maps 400/422 to `Validation` without a field. The client-side rule (min 8) runs first, so this only happens for policies the app does not check.
4. **Callback is a controller plus a page.** `AuthCallbackController(session, {uri, timeout})` holds all logic: it reads `type`, `error` and `error_description` from the query and the fragment, waits for the session (10 s timeout) and decides one `AuthCallbackOutcome {recovery, dashboard, failed}`. The page only maps the outcome to a location and navigates once. The controller starts after the first frame, because a decided outcome notifies a listener that calls `context.go`.
5. **Recovery decision.** Recovery is `type=recovery` or `SessionController.recoveryPending`, and it goes to `/update-password` at once. Web supabase_flutter strips `type` from the URL before the router starts, so the flag is the signal that matters there. A plain `signedIn` (no recovery) waits for a zero-length timer before it decides, because the auth stream replays `signedIn` then `passwordRecovery` in one turn of the event loop.
6. **Sixth l10n key.** `authCallbackFailed` (EN/PL) is the generic text for a failed link without a provider description (timeout, signed out, no session). `updatePasswordExpired` is not reused for the callback, because its wording is about password reset and a sign-up link would be wrong. The expired-link link on the update page reuses `resetSubmit` ("Send reset link"), and the confirm field reuses `registerConfirmPassword`.
7. **Guard.** `/auth/callback` is in the always-open list of `authRedirect` (never redirected, whatever the status). The `recoveryPending` rules of `/`, `/login`, `/register` are unchanged, as the spec asked.
8. **Service redirect targets.** `SupabaseAuthService` takes `isWeb` (default `kIsWeb`). Web: `<siteUrl>/auth/callback` and `?type=recovery`; mobile: `io.gamegrid.app://auth-callback` (exposed as `mobileCallbackUrl`). The Android bundle id is `com.gamegrid.game_grid` and the iOS one is `com.gamegrid.gameGrid`. The custom scheme does not depend on them, so it stays `io.gamegrid.app` as the spec says.
9. **Native files.** Android: an intent filter (VIEW, DEFAULT, BROWSABLE, scheme `io.gamegrid.app`, host `auth-callback`) in `MainActivity`. iOS: `CFBundleURLTypes` with the scheme in `Info.plist`.
10. **Local Supabase config.** `supabase/config.toml` `additional_redirect_urls` gained `http://127.0.0.1:3000/auth/callback` and `io.gamegrid.app://auth-callback`. The existing `https://127.0.0.1:3000` entry is kept. `site_url` is unchanged. `docs/auth-redirect-urls.md` lists the entries per environment; `hitl-todo.md` has the owner line for the hosted projects (verified in S53). The allow-list match of `?type=recovery` against exact entries is not verified (see 12).
11. **Files beyond the table.** Controllers: `lib/controllers/auth_callback_controller.dart`, `lib/controllers/update_password_controller.dart`. Pages: `lib/pages/auth/auth_callback_page.dart`, `lib/pages/auth/update_password_page.dart`. Routes and guard: `lib/router/routes.dart`, `lib/router/auth_guard.dart`, `lib/router/app_router.dart`. Docs: `docs/auth-redirect-urls.md`, `agent_docs/auth-and-email.md`, micro maps (`lib/pages`, `lib/controllers`, `lib/router`, `lib/services`, `test`). Tests: `test/controllers/update_password_controller_test.dart`, `test/controllers/auth_callback_controller_test.dart`, `test/pages/auth/auth_callback_page_test.dart`, `test/pages/auth/update_password_page_test.dart`, `test/services/supabase_auth_redirect_test.dart`, `test/services/supabase_auth_events_test.dart`, `test/helpers/pump_router.dart`. `test/services/supabase_auth_service_test.dart` gained `isWeb: true` in its two constructors and had its `events` group moved to `supabase_auth_events_test.dart` (LOC gate: it was 510 lines).
12. **Checked against supabase_flutter 2.18.3 and gotrue 2.27.3 sources, not on a device or a real Supabase (check in S53):**
    - **Web URL stripping (handled).** `Supabase.initialize` (awaited before `runApp`) runs the link exchange. On success `clearAuthUrlParameters` removes `code`, `type`, `error` and `error_description` from the URL with `history.replaceState`, so the router sees `/auth/callback` without `type`. The callback therefore treats `recoveryPending` as recovery too (item 5). Provider errors are not stripped: `getSessionFromUrl` throws on error params, so the clear step is skipped and the error text stays in the URL, and `/auth/callback?error=...` reaches the page.
    - **Recovery event not missed.** GoTrueClient's `onAuthStateChange` is a replay subject, so a subscriber made after `initialize` (SessionController's `start()`) still receives `initialSession` and then `passwordRecovery`. `recoveryPending` is set by the replay. The earlier suspicion of a missed event was wrong.
    - **Mobile deep link (gap, not mapped).** `io.gamegrid.app://auth-callback?...` reaches go_router as `/`: the empty path is normalised to `/`. supabase_flutter handles the link itself through app_links. A recovery link therefore reaches `/` with a session and `recoveryPending`, and the `/` rule sends it to `/update-password`. A sign-up link goes to `/dashboard`. A provider error link lands on `/` and shows no message. A guard or route mapping to `/auth/callback` was not added (the scheme is not visible in go_router's `state.uri`, and a `/?error=` mapping would also change web behaviour); recorded in `lib/router/CLAUDE.md`.
    - `/update-password` does not need `recoveryPending`: the guard leaves it public, and a signed-out submit gets `Validation` (from `AuthSessionMissingException`) and shows the expired-link text.
    - **Still to check (S53).** Whether Supabase accepts `?type=recovery` against the exact entries of `additional_redirect_urls`. The mobile routing above, the intent filter and the URL type on a device. The 10 s timeout and the spinner-to-login path were tested with fake time only.
13. **Not done.** `specification/roadmap.md` was not edited, and the Status line stays Draft (as the task asked). Nothing was committed.
- Note (2026-12-07): the reset redirect no longer carries `?type=recovery` (web `<siteUrl>/auth/callback`, mobile `io.gamegrid.app://auth-callback`); the recovery signal is `recoveryPending`. Items 8 and 10 above describe the earlier state.
