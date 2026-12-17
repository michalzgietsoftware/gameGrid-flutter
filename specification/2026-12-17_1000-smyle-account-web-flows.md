# S134 SMYLE account web flows for VolleyRef: client hint and account deletion

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S134

**Depends on:** `2026-12-06_1000-register-screen.md`, `2026-12-06_1005-reset-password-request-screen.md`, `2026-12-06_1010-update-password-screen-and-auth-deeplinks.md`, `2026-12-06_1245a-static-policy-pages.md`

## TLDR

NEXT PHASE (owner, 2026-12-17; decision 0020). VolleyRef signs in to the SMYLE account of this project and leaves every account action to the web app (contract v1 in `docs/referee-integration-guide.md` section 1a). This spec builds the web side: the `client` query parameter on `/register` and `/reset-password` (carried through the e-mails to `/auth/callback`, shows "Return to VolleyRef and sign in"), a self-service account deletion page `/account/delete` with an Edge Function, and the VolleyRef policy pages updated for the account. Google Play needs an account deletion URL once the referee app leads users to an account; GDPR and decision 0020 rule 7 need it anyway.

## Goal

A referee who comes from VolleyRef can create an account, reset the password and delete the account on the web, and is sent back to the app with a clear message; any signed-in user can delete their own account.

## Non-goals

- The `league_organizer` capability itself (its own spec, decision 0020). This spec only passes the `client` value to the sign-up metadata so that spec can read it.
- OAuth server, consent page, `client_id` token guard, `accounts` schema, SMYLE branding of the Auth e-mails (decision 0020 follow-ups).
- Any VolleyRef code (refereeApp spec `2026-12-17_0946-league-account-sign-in.md`).
- E-mail change.

## Legacy behaviour reference

None (no legacy account deletion). Profile deletion trigger in `supabase/migrations/20260101000100_functions_triggers_views.sql` (leagues handed to the archive user, audit columns rewritten).

## Behaviour

**`client` parameter.**
- Allowed values: a fixed list in `lib/domain/client_origin.dart` (`volleyref` today). A missing, empty or unknown value is ignored: the flow is exactly the plain web flow (contract v1).
- `/register?client=volleyref`: the controller passes `client` to `signUp` as `data: {"client": "volleyref"}` (user metadata, informational only; it grants nothing) and appends `?client=volleyref` to `emailRedirectTo` (`<SITE_URL>/auth/callback?client=volleyref`).
- `/reset-password?client=volleyref`: the same suffix on `redirectTo`.
- Redirect allow-list: Supabase matches exact URLs (`docs/auth-redirect-urls.md`). Check on the local stack whether `<SITE_URL>/auth/callback?client=volleyref` is accepted as is; if not, add a `**` pattern limited to the callback path (`<SITE_URL>/auth/callback**`) and record it in the Backtrack and in `docs/auth-redirect-urls.md`. Never a pattern that matches other hosts.
- `/auth/callback?client=volleyref`: after the confirmation the page shows "Your account is ready. Return to VolleyRef and sign in." with no automatic redirect into the league app; after a password recovery the existing update-password page is shown and, on success, the same "return to VolleyRef" message. The web session stays signed in.
- The l10n texts name VolleyRef as a brand (not translated).

**Account deletion.**
- Route `/account/delete` (signed-in only; the auth guard sends a signed-out user to `/login?redirect=/account/delete%3Fclient%3Dvolleyref` and back). Reached also from the profile page (a "Delete account" item).
- The page explains what happens (EN + PL): the account and the sign-in are removed for every SMYLE product; leagues the user owns are handed to the archive user, as today; results and audit rows stay without the name; the action cannot be undone. The user confirms with the current password and a checkbox.
- Edge Function `delete-account` (POST, CORS like `invite-member`): verifies the caller's access token through Auth, re-checks the password with `signInWithPassword` for the caller's own e-mail (wrong password: 401 `invalid_credentials`, nothing deleted), signs out every session of the user (`auth.admin.signOut(jwt, 'global')` or the equivalent), then `auth.admin.deleteUser(uid)` with the service role on the server. Rate limited per user (5 attempts per 10 minutes, 429). Returns 204. Never logs the token or the password.
- After success the web signs out locally and shows "Your account was deleted" on the landing page; with `client=volleyref` it adds "You can close this page; VolleyRef signs you out the next time you open it".
- Anonymous accounts (S130) cannot use the page: the function returns 403 for `is_anonymous` (they are cleaned up after 7 days by S130).

**Policy pages.** `web/policies/volleyref/` (EN) and `web/policies/volleyref/pl/` (PL): new section on the optional league account (e-mail, account data held by SMYLE-volley, purpose, retention until deletion, deletion URL `<SITE_URL>/account/delete`). The legal text comes from the owner; the structure check `scripts/check_policy_pages.sh` stays green.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/client_origin.dart` | create | allowed `client` values, parse (unknown -> null) |
| `lib/router/routes.dart`, `lib/router/app_router.dart`, `lib/router/auth_guard.dart` | change | `client` query on register, reset, callback; route `/account/delete` (signed-in) |
| `lib/controllers/register_controller.dart`, `lib/controllers/reset_password_controller.dart`, `lib/controllers/auth_callback_controller.dart`, `lib/controllers/update_password_controller.dart` | change | carry `client`; "return to VolleyRef" state |
| `lib/services/auth_service.dart`, `lib/services/supabase/supabase_auth_service.dart` | change | `signUp` / `resetPassword` take an optional client origin; `deleteAccount(password)` calls the function |
| `lib/controllers/delete_account_controller.dart`, `lib/pages/account/delete_account_page.dart` | create | deletion screen |
| `lib/pages/auth/auth_callback_page.dart`, `lib/pages/auth/update_password_page.dart`, `lib/pages/profile/account_section.dart` | change | return message; "Delete account" entry on the profile page |
| `supabase/functions/delete-account/` | create | function, CORS, Deno tests (no network) |
| `supabase/config.toml`, `docs/auth-redirect-urls.md` | change (only if needed) | callback with query on the allow-list |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | new keys |
| `web/policies/volleyref/index.html`, `web/policies/volleyref/pl/index.html` | change | league account section |
| `docs/referee-integration-guide.md` | change | mark section 1a items as shipped |
| folder `CLAUDE.md` files | change | new files |

## Service API

```dart
enum ClientOrigin { volleyref }

// AuthService
Future<Result<RegistrationOutcome>> signUp(String email, String password, {ClientOrigin? client});
Future<Result<void>> requestPasswordReset(String email, {ClientOrigin? client});
Future<Result<void>> deleteAccount(String password); // Edge Function delete-account
```

## Controller API

- `RegisterController`, `ResetPasswordController`: constructor takes `ClientOrigin? client`.
- `AuthCallbackController`: exposes `ClientOrigin? client` and a `returnToClient` state after confirmation or password update.
- `DeleteAccountController`: `password`, `confirmed`, `submit()`, states idle / busy / wrongPassword / rateLimited / failed / deleted.

## l10n keys

`authReturnToClientTitle`, `authReturnToClientBody` (`{client}`), `deleteAccountTitle`, `deleteAccountExplanation`, `deleteAccountPasswordLabel`, `deleteAccountConfirmCheckbox`, `deleteAccountSubmit`, `deleteAccountWrongPassword`, `deleteAccountRateLimited`, `deleteAccountDone`, `deleteAccountDoneClient` (`{client}`), `profileDeleteAccount`. EN and PL texts are written in the implementation PR (gender-neutral PL).

## Acceptance criteria

- [ ] `/register?client=volleyref`: the confirmation mail link lands on `/auth/callback?client=volleyref`, which shows the return message; `auth.users.raw_user_meta_data->>'client' = 'volleyref'`.
- [ ] `/register` and `/register?client=unknown` behave exactly as before (widget and controller tests).
- [ ] `/reset-password?client=volleyref`: after the new password the return message is shown.
- [ ] `/account/delete`: wrong password deletes nothing; correct password deletes the auth user, all its sessions are revoked (`refresh_token_not_found` on refresh), owned leagues go to the archive user; an anonymous account gets 403.
- [ ] Deno tests for `delete-account` (CORS, missing token, wrong password, rate limit, anonymous, success) run in CI with the other function tests.
- [ ] Policy pages EN and PL contain the league account section; `scripts/check_policy_pages.sh` passes.
- [ ] No service-role key outside the function's server environment.

## Tests to write

- `test/domain/client_origin_test.dart`
- `test/controllers/register_controller_test.dart`, `reset_password_controller_test.dart`, `auth_callback_controller_test.dart`, `delete_account_controller_test.dart` (extend or create)
- `test/pages/account/delete_account_page_test.dart`
- `supabase/functions/delete-account/index.test.ts`
- `scripts/check_invite_flow.sh`-style local check is optional; the e2e suite gets one deletion case if cheap

## Open questions

- Owner: the legal text of the policy section (EN and PL).
- Does the hosted allow-list accept the callback URL with `?client=`? Checked on the local stack during implementation; the hosted entry is an owner step in `hitl-todo.md` if a pattern is needed.

## Backtrack

(empty)

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean, `flutter test` green, `deno test supabase/functions/` green
- [ ] New strings in both ARB files, `flutter gen-l10n` run
- [ ] Folder `CLAUDE.md` files updated; `scripts/audit_claude_md.sh` clean
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
