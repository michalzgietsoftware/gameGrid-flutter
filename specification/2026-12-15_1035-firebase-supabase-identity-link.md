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

## Behaviour (proposal, to confirm in the Backtrack when built)

- Table `external_identities` (`provider text check (provider = 'firebase')`, `external_uid text`, `user_id uuid references auth.users on delete cascade`, `created_at`, `last_verified_at`; unique `(provider, external_uid)` and unique `(provider, user_id)`). RLS on; a signed-in user may select only their own row; no client insert, update or delete; REVOKE ALL first, then the minimal grant (S120 rule).
- Edge Function `link-firebase-identity` (POST, CORS restricted to the allowed origins like S60/S61): the request carries the Supabase access token (Authorization header, verified through Auth) and the Firebase ID token in the body. The function verifies the Firebase token (signature against Google's public keys for the project, `iss`, `aud` = `FIREBASE_PROJECT_ID` from env, `exp`, `sub` present) and then calls a service-role-only SQL function that inserts the pair. The Firebase project id is configuration, not a secret; no service-role key reaches the app.
- Results: 200 linked (idempotent for the same pair), 401 invalid token of either kind, 409 the Firebase uid is already linked to another account or the account to another Firebase uid, 429 rate limited, 400 bad input. Tokens are never logged or stored.
- Unlink: a function the user calls for their own row (and a documented owner procedure for support). Account deletion cascades.
- An anonymous Firebase identity may be linked (the subscription may belong to it); the account must be a real, signed-in Supabase user.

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
- [ ] Rollback SQL posted in the PR.

## Open questions

- Is the subscription keyed by Play purchase token or by the Firebase uid (decision 0010 says token)? It decides what the link must carry later.
- Should the link also be required before a referee may claim a match, or only for features that need the subscription? Default: not required for the claim.
- Firebase project id and key set URL for local tests: Deno tests use a locally generated key set, no network.

## Backtrack

(empty)

## Done when

- [ ] Acceptance criteria above all checked; roadmap row Done; one PR for this spec only
