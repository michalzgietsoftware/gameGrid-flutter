# S130 Link a Firebase identity to a Supabase account

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S130

**Depends on:** `2026-12-08_0950-referee-app-link-contract.md`, `2026-12-06_1423-auth-config-for-referee-app.md`

## TLDR

NEXT PHASE (owner decision 2026-12-15, decision 0019). VolleyRef keeps Firebase for its subscriptions. A referee signs in to Supabase (e-mail account) and links that account to the Firebase identity of the app. The link lives in a GameGrid table, written by an Edge Function that verifies both identities. Everything else (assignments, claim, RPCs) keeps using the Supabase session and `auth.uid()`.

## Goal

GameGrid knows which Supabase account belongs to which VolleyRef Firebase identity, with proof of both, so features that depend on the subscription or on the device identity can use it later.

## Non-goals

- No change of `auth.uid()`; Firebase JWTs are NOT accepted by PostgREST as a third-party provider (it would make `auth.uid()` a non-uuid and break the RPCs).
- No reading of the subscription state in GameGrid; no entitlement checks (a later spec, Backlog).
- No migration of Firebase data, no change of the Firebase project.

## Claim without a prior account (owner decision 2026-12-15)

A referee may claim a match WITHOUT having a GameGrid account. The claim creates the Supabase account and the account must be activated afterwards:

- Mechanism (proposal, Supabase anonymous sign-in): the app signs in anonymously (`signInAnonymously`; needs `enable_anonymous_sign_ins = true` in `config.toml` and the hosted project, with CAPTCHA or an equivalent abuse limit decided in the Backtrack). The anonymous user has the role `authenticated` and a stable uuid, so `claim_match_referee` works as it is. At the claim the referee enters an e-mail address; the app upgrades the same user with `updateUser({email})`. Supabase sends the confirmation mail "as after a sign-up"; the link lets the referee set a password. The uuid does not change, so the assignment and the identity link survive the activation.
- Until the mail link is used, the referee is shown as the **anonymous referee** (a new l10n key in both ARB files, shown wherever the referee of a match is displayed). No e-mail address and no other personal data of an unactivated account is exposed to anybody else.
- An unactivated referee may do everything the claim allows for that match (start, push, submit); the account has no other rights.
- Cleanup: an account that never activates and has no live or open assignment is deleted after **7 days** (owner, 2026-12-15); a finished match keeps its audit rows with the referee shown as anonymous.
- SECURITY REQUIREMENT: an anonymous user is `authenticated` for RLS. Before enabling anonymous sign-in every policy and RPC that says "authenticated" must be audited, so an anonymous user cannot create leagues, teams, invitations or anything else reserved for registered users (check the claim `is_anonymous` or a helper `is_registered_user()`); pgTAP matrix cell for anonymous-authenticated on every table. This audit is part of this spec's acceptance.
- The identity link of this spec may be made from the anonymous account as well; the link remains valid after the activation because the uuid is the same.

## Behaviour (proposal, to confirm in the Backtrack when built)

- Table `external_identities` (`provider text check (provider = 'firebase')`, `external_uid text`, `user_id uuid references auth.users on delete cascade`, `created_at`, `last_verified_at`; unique `(provider, external_uid)` and unique `(provider, user_id)`). RLS on; a signed-in user may select only their own row; no client insert, update or delete; REVOKE ALL first, then the minimal grant (S120 rule).
- Edge Function `link-firebase-identity` (POST, CORS restricted to the allowed origins like S60/S61): the request carries the Supabase access token (Authorization header, verified through Auth) and the Firebase ID token in the body. The function verifies the Firebase token (signature against Google's public keys for the project, `iss`, `aud` = `FIREBASE_PROJECT_ID` from env, `exp`, `sub` present) and then calls a service-role-only SQL function that inserts the pair. The Firebase project id is configuration, not a secret; no service-role key reaches the app.
- Results: 200 linked (idempotent for the same pair), 401 invalid token of either kind, 409 the Firebase uid is already linked to another account or the account to another Firebase uid, 429 rate limited, 400 bad input. Tokens are never logged or stored.
- Unlink: a function the user calls for their own row (and a documented owner procedure for support). Account deletion cascades.
- An anonymous Firebase identity may be linked (the subscription may belong to it). The Supabase account may be an unactivated (anonymous) one, see the section above.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_external_identities.sql` | create | table, RLS, service-only link function, unlink function |
| `supabase/functions/link-firebase-identity/` | create | the function and its Deno tests (run in CI after S127) |
| `supabase/tests/external_identities.test.sql` | create | pgTAP: RLS per role, grants, uniqueness, cascade, the 409 cases |
| `docs/referee-integration-guide.md`, `docs/referee-app-contract.md`, `supabase/functions/README.md`, `supabase/CLAUDE.md` | change | docs |

## Acceptance criteria

- [ ] A user links once; the same call again is a no-op; a second account or a second Firebase uid is refused with 409.
- [ ] A forged, expired or wrong-project Firebase token is refused (Deno tests with a locally signed key set).
- [ ] No API role can write the table; a user reads only their own row (pgTAP).
- [ ] No token appears in logs or responses.
- [ ] A referee without an account claims a match, scores and submits; the web shows the anonymous referee until the mail link is used, then the activated account; the assignment survives the activation.
- [ ] Anonymous-authenticated users are refused everywhere a registered user is required (pgTAP matrix over all tables and RPCs).
- [ ] Never-activated accounts are cleaned up after 7 days (asserted); the referee app shows the notice about the risk of a lost session.
- [ ] Rollback SQL posted in the PR.

## Open questions

- ANSWERED 2026-12-15 (owner): the e-mail address is typed by the referee at the claim.
- ANSWERED 2026-12-15 (owner): anonymous sign-in plus `updateUser`. The owner accepts the risk that a lost anonymous session (app data cleared) before activation loses access to that match until the owner issues a new invite; the app must tell the referee this clearly and keep reminding them to activate the account (a visible notice on the claim screen and while the match is live).
- ANSWERED 2026-12-15 (owner): never-activated accounts are cleaned up after 7 days.
- Still open: abuse protection for anonymous sign-ins (CAPTCHA, per-IP limits).
- ANSWERED 2026-12-15 (read-only investigation of the referee repository, branch `dev`, d2bab6f9): VolleyRef premium is keyed by the **Google Play purchase token**, not by the Firebase uid. Billing is `in_app_purchase` (Android only; iOS is unverified and not released); products `premium_monthly`, `premium_lifetime`, `premium_pro_monthly`. State lives only in the device cache (SharedPreferences); no server record "user X is premium" exists. The Cloud Function `verifyPurchase` re-verifies with the Google Play Developer API (`subscriptionsv2.get`, `products.get`) on start when the last check is older than 1 day or the cached expiry has passed; there is no RTDN or webhook; offline grace is 7 days; a reinstall restores through `restorePurchases()`. The Firebase uid is used only for the owner of live shares (`shares/{id}.ownerUid`, cap of 2 concurrent) and for the free-tier share quota (hash of the token for a valid purchase, else `uid:`+uid). The server stores only SHA-256 hashes of tokens. Consequences: the link of this spec is NOT needed for premium to keep working, and a token is not bound to any uid (one purchase could be presented by several accounts). If GameGrid ever needs account-keyed premium, it needs its own record (Supabase user, token hash or token), a Play-verifying function and RTDN or periodic re-verification (Backlog).

- Is the subscription keyed by Play purchase token or by the Firebase uid (decision 0010 says token)? It decides what the link must carry later.
- Should the link also be required before a referee may claim a match, or only for features that need the subscription? Default: not required for the claim.
- Firebase project id and key set URL for local tests: Deno tests use a locally generated key set, no network.

## Backtrack

(empty)

## Done when

- [ ] Acceptance criteria above all checked; roadmap row Done; one PR for this spec only
