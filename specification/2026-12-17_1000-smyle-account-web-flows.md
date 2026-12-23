# S134 SMYLE account web flows for VolleyRef: client hint and account deletion

**Status:** Done | **Release:** v0.10.0 Teams & managers | **ID:** S134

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

- [x] `/register?client=volleyref`: the confirmation mail link lands on `/auth/callback?client=volleyref`, which shows the return message; `auth.users.raw_user_meta_data->>'client' = 'volleyref'`.
- [x] `/register` and `/register?client=unknown` behave exactly as before (widget and controller tests).
- [x] `/reset-password?client=volleyref`: after the new password the return message is shown.
- [x] `/account/delete`: wrong password deletes nothing; correct password deletes the auth user, all its sessions are revoked (`refresh_token_not_found` on refresh), owned leagues go to the archive user; an anonymous account gets 403.
- [x] Deno tests for `delete-account` (CORS, missing token, wrong password, rate limit, anonymous, success) run in CI with the other function tests.
- [x] Policy pages EN and PL contain the league account section; `scripts/check_policy_pages.sh` passes.
- [x] No service-role key outside the function's server environment.

## Tests to write

- `test/domain/client_origin_test.dart`
- `test/controllers/register_controller_test.dart`, `reset_password_controller_test.dart`, `auth_callback_controller_test.dart`, `delete_account_controller_test.dart` (extend or create)
- `test/pages/account/delete_account_page_test.dart`
- `supabase/functions/delete-account/index.test.ts`
- `scripts/check_invite_flow.sh`-style local check is optional; the e2e suite gets one deletion case if cheap

## Open questions

- Owner: the legal text of the policy section (EN and PL). 2026-12-22: the owner chose an agent draft; section 16 of the VolleyRef pages is marked as a draft until the owner approves it.
- Does the hosted allow-list accept the callback URL with `?client=`? Local stack 2026-12-22: accepted as is (recovery and sign-up mails keep `?client=volleyref`; sign-up stores `raw_user_meta_data.client`). Hosted check: owner step in `hitl-todo.md`.

## Backtrack

Slice A (client parameter flows), implementation:

- Slice A: `lib/router/auth_guard.dart` is not changed for the client flows: `/auth/callback`, `/update-password`, `/register` and `/reset-password` already have the needed redirect rules, and `client` is not a guard input.
- `lib/router/app_router.dart` parses `client` for `/register`, `/reset-password` and `/update-password`. For `/auth/callback` the parse is in `AuthCallbackController` (it already reads the link URI and exposes `client`), not in the router.
- New file `lib/pages/auth/return_to_client_view.dart` (not in the files table): the shared heading and text of the return message, used by `AuthCallbackPage` and `UpdatePasswordPage`.
- `lib/router/routes.dart` gets `Routes.withClient(path, client)` (adds `?client=`), used for the recovery redirect to `/update-password`.
- The two new keys hold the title ("Your account is ready" / "Konto jest gotowe") and the body ("Return to {client} and sign in." / "Wróć do aplikacji {client} i zaloguj się."). The update password page reuses them after `updatePasswordDone`; no third key was added.
- `UpdatePasswordPage` with a client shows the return message and does not start the 3 s timer to the dashboard.
- `AuthCallbackOutcome.returnToClient` is decided only for a signed-in link without recovery (verification). A recovery with a client goes to `/update-password?client=volleyref`, as specified.
- Login and reset-password links do not carry `client` yet: `LoginPage` has no client consumer, so the carry was not cheap. Open for the follow-up slice.
- `signUp` also appends `?client=` to the mobile deep link when a client is given (the spec wording covers both targets). The client flow is web only in practice.
- Redirect allow-list (`docs/auth-redirect-urls.md`) is not checked or changed in this slice: no database work was done. Still open: does the hosted and local allow-list accept `<SITE_URL>/auth/callback?client=volleyref`? If not, add `<SITE_URL>/auth/callback**` (never a wildcard host) and record it there.
- `FakeAuthService` records the client in `lastSignUpClient` and `lastResetClient` fields, not in the `recorder` args, so the existing call assertions are unchanged.

Slice B (backend: rate-limit store, `delete-account` function, allow-list check):

- Rate-limit store in the database, not in the function (decision of the orchestrator, S134 slice B): an in-memory counter is not shared between Edge isolates. Migration `20261222134100_account_deletion_attempts.sql` (new file; no applied migration changed): table `account_deletion_attempts` (RLS on, no policy, no API privilege) and `note_account_deletion_attempt(p_user uuid) returns boolean` (security definer, `search_path = ''`, service role only).
- The RPC takes a per-user advisory transaction lock before it counts, so two parallel calls cannot both pass at 4 rows. A null `p_user` raises 22023 `invalid_user_input`. Not in the spec text; it guards the count and the input.
- Order in `delete-account`: method, token, caller (anonymous and e-mail-less refused), body, rate limit, password. A malformed body (or an empty password string, which the spec did not name) answers 400 and does not count as an attempt. The rate limit runs before the password check, as specified.
- Error codes beyond the spec text: `missing_token` and `invalid_token` (both 401), `no_email_account` (403; the spec only said 403 for an account without an e-mail), `invalid_credentials` (401). Auth's own 429 on the password grant answers 429 `rate_limited`. An unexpected fault (Auth or RPC transport) answers 500 `internal` through the wrapper in `index.ts`.
- The password re-check is a raw `POST /auth/v1/token?grant_type=password` with the anon key (no supabase-js, as in invite-member). No session is kept by the function; the temporary session is signed out as well.
- The global sign-out is `POST /auth/v1/logout?scope=global` with the user's token, the same call as `auth.admin.signOut(jwt, 'global')`. A 401 or 403 from logout means the session is already gone (the global sign-out of the caller's token already revoked the temporary session too), so it counts as revoked. A failed caller sign-out stops the flow with 500 before the delete (nothing is deleted).
- The hard delete is `DELETE /auth/v1/admin/users/<id>` with `should_soft_delete: false` (the service role; the default is a hard delete, the value is set explicitly).
- `cors.ts` is a copy of invite-member's module, not an import: each function is bundled on its own. The CORS tests are in `index.test.ts` (no separate `cors.test.ts`).
- `supabase/config.toml` is unchanged: `verify_jwt` keeps its default (the live check passed with it; the function checks the token itself too).
- Allow-list check (local stack, 2026-12-22): a recovery request with `redirect_to=http://127.0.0.1:3000/auth/callback?client=volleyref` puts that exact URL in the mail link, and the verify redirect target is `http://127.0.0.1:3000/auth/callback?client=volleyref` (the fragment carries the session). The callback with the query is accepted as is, so no `**` pattern was added. `docs/auth-redirect-urls.md` has one sentence on it. The hosted project is not checked (owner step in `hitl-todo.md` if the referee flow relies on it).
- Live check (local stack, `supabase functions serve delete-account`): wrong password 401 `invalid_credentials` and the user remains; right password 204, the user is gone (admin lookup 404), the old refresh token gives `refresh_token_not_found`, the old access token gives 403 on `/auth/v1/user`. The serve log holds outcome codes only.

Slice C (Flutter account deletion):

- `deleteAccount` lives in `SupabaseAuthService` (no separate service). The error mapping is `mapDeleteAccountError` in `supabase/supabase_auth_service.dart`, not in `error_mapper.dart` (same as `mapInviteFunctionError`, only this call has the meaning). 401 with `invalid_credentials` is `Validation({'password': 'invalid'})`; any other 401 is `Unauthenticated` (a dead token ends the session); 403 is `Forbidden` (also the anonymous and no-e-mail answers: the page shows the generic failure); 429 is `Conflict(rateLimited)`; 400 and 500 are `Unknown`.
- Iteration 2 (verifier, MAJOR): the race is real. `deleteAccount` no longer signs out locally: after 204 it returns Ok only, and the server-side revocation stands. The local sign-out moved to `DeleteAccountController`, which signs out with `AuthService.signOut()` after it has announced `deleted` (the page navigates on that notify); the result of that sign-out is ignored. Order: the page is on `/?deleted=1` before the local session ends.
- `DeleteAccountController` has `setPassword` and `setConfirmed` methods instead of public fields. `failed` keeps the `AppError` (`failure`), so the page shows the network text for a `Network` error and the generic text otherwise. `wrongPassword` is a `Validation` keyed `password`; the password field is not cleared on a wrong password.
- Generic failure text: the existing `errorUnknown` (and `errorNetwork`), no new key. Rate limit: `deleteAccountRateLimited`.
- Anonymous accounts: `AppUser` has no `isAnonymous` flag and none was added. The client does not check it; the server 403 `anonymous_not_allowed` maps to `Forbidden` and shows the generic failure text.
- Controller wiring: `DeleteAccountPage` creates `DeleteAccountController` in its State from `Dependencies.of(context).auth` (the pattern of `ProfilePage`), not in `app_router.dart`. `createRouter` keeps its signature; the route reads only `client` from the query.
- Carrier after a deletion: the landing location `/?deleted=1` with `&client=volleyref` when the flow came from a client (`Routes.landingDeleted`, query key `deleted`). `LandingPage` takes `deleted` and `client` as constructor parameters. The guard lets `/?deleted=1` through for signed-in and signed-out visitors (signed-in exception added in iteration 2, see below).
- The guard protects `/account/delete` (in `_isProtected`). `safeRedirectPath` and `LoginPage` need no change: the carried `?client=` survives the login detour (tested in `test/router/account_delete_guard_test.dart`).
- The "Delete account" entry is a button in `profile/account_section.dart` (the section the spec named), not in `profile_page.dart`.
- Iteration 2: the guard lets a signed-in visitor of `/` with `deleted=1` through (`authRedirect` returns null before the auth-page rule), so the landing page renders while the local session still exists. This closes the risk that the signedOut event bounced the page to `/login`. Tests: `test/router/account_delete_flow_test.dart` (whole app, real SessionController: the sign-out after the navigation, and the sign-out straight after the deletion; both end on `/?deleted=1`), `test/router/account_delete_guard_test.dart` (guard unit cases).
- `DeleteAccountController` states and the wrong-password/rate-limit flows are unit tested with the fake; the service mapping and the 204 path with a mocked `FunctionsClient`.

Slice D (policy pages and docs, 2026-12-22):

- Owner decision of 2026-12-22: the legal text of the new section is a DRAFT written by the agent for the owner's approval (the owner supplied no text). The EN and PL texts are in `web/policies/volleyref/index.html` and `web/policies/volleyref/pl/index.html`, section 16 "League Account (Optional)" / "Konto ligowe (opcjonalne)". Both are open for the owner's review; the Open question "the legal text" stays open until approval.
- Placement: the section is section 16, before the contact section, which is renumbered 16 to 17 in both languages (no other section number changed; no cross-reference points at 16 or 17). Sections 1 to 15 are unchanged.
- Draft marking: the section starts with a `div class="notice warn"` ("Draft, pending owner approval" / "Projekt, oczekuje na zatwierdzenie"). No page-level banner, so the approved VolleyRef text is not marked as a draft. The banner is not a `draft-banner` element, so `scripts/check_policy_pages.sh` (which only checks that element on the GameGrid pages) is unaffected.
- Host of the deletion link: the absolute URL `https://gamegrid-volley.netlify.app/account/delete` (the production host of `docs/cutover-runbook.md`) in the text and as href, so it can be copied into the Play Console. The pages' other internal links stay relative (`/policies/...`).
- Cross-link: the GameGrid privacy policy is linked as `/policies/gamegrid` (EN) and `/policies/gamegrid/pl` (PL), the same relative pattern the GameGrid pages use for VolleyRef.
- Controller: the same controller as section 1 (Michał Zgiet Software). The text says it "operates SMYLE-volley"; that link between the brand and the controller is an inference from the page header and must be confirmed by the owner.
- Date: "Last updated" set to 22 December 2026 (EN and PL) for the VolleyRef pages.
- Supabase region of the hosted project is a `todo` marker in the new section (no region was invented); the same open point already exists in the GameGrid pages (S101).
- Not changed (owner review point): sections 7 (international transfers), 8 (retention table), 10 (recipients) and 11 (third-party services) of the VolleyRef pages do not list Supabase or the account yet; the new section names Supabase as the service provider. Scope of slice D was the new section only.
- `docs/referee-integration-guide.md` section 1a: a status paragraph lists the S134 items as shipped on the branch (pending merge), with the delete-account answers and the unchanged deleted-account codes, and says the policy section is a draft. Nothing else in the guide changed.
- `CLAUDE.md` maps: `web/policies/CLAUDE.md` does not exist. The root CLAUDE.md folder line describes files, not sections, so it is unchanged.
- Iteration 2 (verifier): the PL password sentence says "wyłącznie w postaci skrótu (hash)" (EN "hashed form"); the account data list now includes the profile name (first value the e-mail local part, set by the sign-up trigger, editable), the preferred language and the technical sign-up marker `client`; the PL deletion sentence uses a gender-neutral form. Owner review point, out of slice D scope: the published GameGrid pages (`web/policies/gamegrid/index.html` and `pl/index.html`, section 2.1) say the password is stored "in encrypted form" / "w postaci zaszyfrowanej", while the new VolleyRef section says hashed. The GameGrid pages were NOT edited; the wording should be aligned in a later change.
- Iteration 3 (orchestrator's full `flutter test` run): `test/web/policy_pages_test.dart` was not updated by slice D and failed 5 tests. Test changes, recorded here because slice D was scoped to the pages and docs: the expected "last updated" line is 22 December 2026 (EN) / 22 grudnia 2026 (PL); `_sectionCount` is 17; the EN/PL link parity filter excludes every `/policies/` href (was `/policies/volleyref` only), the same rule as `scripts/check_policy_pages.sh`, because the new section cross-links `/policies/gamegrid` (EN) and `/policies/gamegrid/pl` (PL), which differ per language by design. The parity check on every other link stays strict. `test/CLAUDE.md` line for this test updated to 17 sections (its old "13" was already stale).
- Owner answers 2026-12-23: Michał Zgiet Software operates SMYLE-volley (the controller sentence of section 16 stays); the hosted Supabase project is in the EU, region Ireland. The region TODO of VolleyRef section 16 (EN, PL) is replaced, and so is the same region TODO of the GameGrid pages (`web/policies/gamegrid/`, S101) because it is the same project and the same fact. Section 16 stays marked as a draft until the owner approves the whole text.
- Owner 2026-12-23: short additions to VolleyRef sections 7 (data stays in the EU, Ireland), 8 (retention row), 10 (Supabase as a recipient; the "only" list was no longer true) and 11 (Supabase Authentication), EN and PL. Each says it applies only with the optional SMYLE league account (section 16) and is marked as a draft to be approved together with section 16.

## Done when

- [ ] Acceptance criteria above all checked
- [x] `flutter analyze` clean, `flutter test` green, `deno test supabase/functions/` green
- [x] New strings in both ARB files, `flutter gen-l10n` run
- [x] Folder `CLAUDE.md` files updated; `scripts/audit_claude_md.sh` clean
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
