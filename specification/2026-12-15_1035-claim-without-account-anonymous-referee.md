# S130 Claim without an account: anonymous referee and activation

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S130

**Depends on:** `2026-12-08_0950-referee-app-link-contract.md`, `2026-12-06_1423-auth-config-for-referee-app.md`

## TLDR

NEXT PHASE (owner decision 2026-12-15; rescoped 2026-12-17 by decision 0020). A referee may claim a match in VolleyRef WITHOUT a SMYLE account. The app signs in anonymously to this project, claims, and activates the same account later with an e-mail address. Until then the web shows the "anonymous referee". Before anonymous sign-in is enabled, every policy and RPC that says "authenticated" is audited so an anonymous user gets nothing beyond the claimed match. Normal sign-in of VolleyRef is the SMYLE account contract v1 (`docs/referee-integration-guide.md` section 1a), not this spec.

## Goal

A referee without an account can score and submit the claimed match, the assignment survives the activation of the account, and an anonymous session cannot do anything reserved for registered users.

## Non-goals

- No Firebase identity link (dropped by decision 0020, see Backtrack). Firebase is no identity; nothing is stored per Firebase uid.
- No own sign-in, sign-up or reset screens in VolleyRef (contract v1, section 1a).
- No federation of anonymous accounts: they never reach a relying party (decision 0020, rule 4).
- No subscription or entitlement checks in GameGrid.

## Behaviour (proposal, to confirm in the Backtrack when built)

- **Anonymous sign-in.** The app calls `signInAnonymously` (needs `enable_anonymous_sign_ins = true` in `supabase/config.toml` and the hosted project, with CAPTCHA or an equivalent abuse limit, see Open questions). The anonymous user has the role `authenticated`, the claim `is_anonymous = true` and a stable uuid, so `claim_match_referee` can identify the caller (see Open questions for the S63 role check).
- **Activation.** At the claim the referee types an e-mail address; the app upgrades the same user with `updateUser({email})`. Supabase sends the confirmation mail "as after a sign-up"; its link lets the referee set a password. The uuid does not change, so the assignment survives the activation. After activation the account is an ordinary SMYLE account and signs in as in section 1a.
- **Anonymous referee.** Until the mail link is used, the referee is shown as the **anonymous referee** (a new l10n key in both ARB files, shown wherever the referee of a match is displayed). No e-mail address and no other personal data of an unactivated account is exposed to anybody else.
- **Rights.** An unactivated referee may do everything the claim allows for that match (start, push, submit); the account has no other rights.
- **Cleanup.** An account that never activates and has no live or open assignment is deleted after **7 days** (owner, 2026-12-15); a finished match keeps its audit rows with the referee shown as anonymous.
- **Lost session notice.** VolleyRef tells the referee clearly that clearing app data before activation loses access to the match, and keeps reminding them to activate (a visible notice on the claim screen and while the match is live).
- **No OAuth consent.** An anonymous session can never pass the OAuth consent page (decision 0020, rule 4); the consent page spec refuses it.
- **No self-service account deletion.** The account deletion function of S134 refuses an anonymous session with 403; such accounts end through the 7-day cleanup.

## Security requirement: anonymous-user audit

An anonymous user is `authenticated` for RLS. Before anonymous sign-in is enabled, every policy and RPC that says "authenticated" is audited so an anonymous user cannot create leagues, teams, invitations, capabilities or anything else reserved for registered users (check the claim `is_anonymous` or a helper `is_registered_user()`). The pgTAP matrix gets an anonymous-authenticated cell on every table and RPC. This audit is part of this spec's acceptance.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_anonymous_referee.sql` | create | `is_registered_user()` helper, policy and RPC changes from the audit, 7-day cleanup job |
| `supabase/config.toml` | change | `enable_anonymous_sign_ins = true` and the abuse limit |
| `supabase/tests/anonymous_users.test.sql` | create | pgTAP: anonymous-authenticated cell on every table and RPC, claim, activation keeps the uuid, cleanup |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` (+ generated) | change | "anonymous referee" label |
| `docs/referee-integration-guide.md`, `docs/referee-app-contract.md`, `supabase/CLAUDE.md`, `hitl-todo.md` | change | docs; hosted setting as an owner step |

## Acceptance criteria

- [ ] A referee without an account claims a match, scores and submits; the web shows the anonymous referee until the mail link is used, then the activated account; the assignment survives the activation.
- [ ] Anonymous-authenticated users are refused everywhere a registered user is required (pgTAP matrix over all tables and RPCs).
- [ ] An anonymous session is refused by the OAuth consent page (when it exists) and by the S134 account deletion function (403).
- [ ] Never-activated accounts are cleaned up after 7 days (asserted); the referee app shows the notice about the risk of a lost session.
- [ ] Rollback SQL posted in the PR.

## Open questions

- ANSWERED 2026-12-15 (owner): the e-mail address is typed by the referee at the claim.
- ANSWERED 2026-12-15 (owner): anonymous sign-in plus `updateUser`. The owner accepts the risk that a lost anonymous session (app data cleared) before activation loses access to that match until the owner issues a new invite; the app must say this clearly and keep reminding the referee to activate.
- ANSWERED 2026-12-15 (owner): never-activated accounts are cleaned up after 7 days.
- Still open: abuse protection for anonymous sign-ins (CAPTCHA, per-IP limits).
- OPEN (owner), conflict with S63 / S111: S63 makes `claim_match_referee` return `referee_role_required` when the caller has no `referee` capability, and the capability comes only from the user's own declaration (`set_referee_capability`). A fresh anonymous user has no capability, so the claim without an account fails unless this is decided otherwise. Options for the owner: (a) an anonymous user may call `set_referee_capability(true)` (VolleyRef shows the same confirmation as for a registered user), (b) the claim of an anonymous user skips the role check for that one match, or (c) the claim without an account waits until activation. Related: can an anonymous user call `set_referee_capability` at all, given the audit above?

## Backtrack

2026-12-17 (owner, decision 0020): rescoped. The spec was "Link a Firebase identity to a Supabase account" (decision 0019). Dropped: the `external_identities` table, the Edge Function `link-firebase-identity` with its Firebase ID token verification and its 409 cases, and the premium investigation as a requirement. Reason: VolleyRef premium is keyed by the Google Play purchase token and nothing is stored per Firebase uid, so the link protected nothing; VolleyRef now signs in to this project directly (contract v1). The claim without an account and its anonymous-user audit stay.

## Done when

- [ ] Acceptance criteria above all checked; roadmap row Done; one PR for this spec only
