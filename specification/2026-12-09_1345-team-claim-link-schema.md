# S99 Claim link for a league entry: schema and RPCs

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S99

**Depends on:** `2026-12-09_1320-team-search-and-league-links.md`

## TLDR

Backend. The owner's second verification path: a league owner/admin who defined a team entry creates a single-use claim link for it and gives it to the real manager (messenger, QR, email by hand: no email provider needed). A signed-in user who opens the link either links one of their teams to the entry or creates a new team prefilled from the entry name (subject to the team limit and the declaration). Same token pattern as the S86 referee claim (hash only, expiry, rate-limited attempts, `{"error": ...}` return so the attempt row survives). Owner decision D1 (2026-12-09): a person without an account can register from the link and gets the team automatically when the email is confirmed; the token travels in the signup metadata and a trigger on `auth.users` performs the claim, so it works even when the confirmation mail is opened on another device.

## Goal

A league admin can hand an entry to its manager without search and without the email provider (decision 0009 still open).

## Non-goals

- No email sending (a later spec may reuse the S60 transport).
- No UI (S100).
- No co-manager invitations (Backlog).

## Legacy behaviour reference

NEW. Pattern: `create_referee_invite` / `claim_match_referee` (S86, `supabase/migrations/20261208150000_referee_link_rpcs.sql`).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_claim_links.sql` | create | tables and RPCs below |
| `supabase/tests/team_claim_links.test.sql` | create | pgTAP (including inserts into `auth.users` for the signup trigger, as the existing signup-trigger tests do) |
| `supabase/CLAUDE.md` | change | file map, RLS-without-policy exception list |

## Design notes

```
team_claim_links(
  id uuid pk, team_id uuid not null references teams(id) on delete cascade,
  token_hash bytea not null unique, created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(), expires_at timestamptz not null,
  claimed_at timestamptz null, claimed_by uuid null references auth.users(id) on delete set null,
  revoked_at timestamptz null
)
team_claim_attempts(user_id uuid, attempted_at timestamptz)   -- rate limit, index on attempted_at
```

Both tables: RLS on, no policy, no client privilege (RPC access only), like `match_referee_invites`.

| RPC | Who | Effect |
|---|---|---|
| `create_team_claim_link(p_team_id uuid)` returns `{token, expires_at}` | league owner/admin | revokes any open link of the entry, creates a new one (32 random bytes, `extensions.gen_random_bytes`), expiry 7 days; refused for an entry that is already linked |
| `revoke_team_claim_link(p_team_id uuid)` | league owner/admin | sets `revoked_at` |
| `preview_team_claim(p_token text)` returns `{league_name, season_name, team_name, expires_at}` or `{"error":"invalid_or_expired_claim"}` | `anon` and authenticated | lets the page show what is being claimed before sign-in (no attempt row for anon: 256-bit tokens cannot be guessed; nothing is changed) |
| `claim_team_entry(p_token text, p_team_profile_id uuid null, p_declaration_version text null)` | authenticated | with a profile id: caller must manage it; links the entry (accepted `team_link_requests` row with `requested_by` = link creator, for the audit trail). Without: creates a profile named like the entry (limit trigger applies, declaration required) and links it. Marks the link claimed. Returns `{team_profile_id}` or `{"error": ...}` |

- Errors returned as `{"error": code}` (not raised) for invalid tokens so the attempt row is kept: `invalid_or_expired_claim`, `rate_limited` (more than 10 attempts per user per 15 minutes), `team_already_linked`, `not_team_manager`, `team_limit_reached`, `declaration_required`.
- Re-checks under `for update` on the link and the entry row.
- Signup path (D1): the client signs up with `data: {"gg_team_claim": "<token>", "gg_declaration_version": "<version>"}` (S100). Trigger `claim_team_on_email_confirmed` (`after insert or update of email_confirmed_at on auth.users`, `security definer`, `set search_path = ''`) runs when `email_confirmed_at` changes from null to a value (or is set on insert, when confirmations are off) and the metadata holds `gg_team_claim`: it calls the internal `claim_team_entry_internal(user_id, token, null, declaration_version)` (new team from the entry, user becomes owner), then removes both keys from `raw_user_meta_data` in the same statement. The update touches only `raw_user_meta_data`, so the trigger does not fire again. Any error (expired, already claimed, limit) is caught; the account is never blocked. The outcome is stored in `team_claim_signup_results(user_id pk, outcome text, team_profile_id uuid null, created_at)` (RLS: the user reads own row) so the app can show "Your team is ready" or "The link had expired, ask the league admin" on first sign-in.
- The raw token sits in `raw_user_meta_data` only between signup and confirmation; an unconfirmed account has no session, so the token is in no JWT. Unconfirmed signups that never confirm keep it until the account is removed; the token itself expires after 7 days.
- Writes to `teams.team_profile_id` use the S94 `app.team_link_rpc` flag.

## Service API

None in this spec (S100).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] Only the token hash is stored; the raw token is returned once by `create_team_claim_link`.
- [ ] Expired, revoked, already claimed and unknown tokens all return `invalid_or_expired_claim` and record an attempt.
- [ ] The 11th attempt in 15 minutes returns `rate_limited`.
- [ ] Claim with a new team at the limit returns `team_limit_reached` and links nothing.
- [ ] Claim links the entry and makes the claimer a manager (new team: owner).
- [ ] A viewer or stranger cannot create a link.
- [ ] Signup path: an auth user inserted with `gg_team_claim` and then confirmed owns a new team linked to the entry; the metadata keys are gone; `team_claim_signup_results` says `claimed`. With an expired token the user is confirmed normally and the result says `invalid_or_expired_claim`. With confirmations off (confirmed on insert) the claim also happens.
- [ ] `preview_team_claim` works for anon and changes nothing.

## Tests to write

- `supabase/tests/team_claim_links.test.sql`: all RPC paths and errors, rate limit, RLS-without-policy

## Open questions

- Expiry 7 days and single use: default; owner may want longer for season preparation.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
