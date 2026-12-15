# S59 league_invitations table and policies

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S59

**Depends on:** `2026-12-06_1335-rls-policies-rewrite.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. `league_invitations(id, league_id, email, role, token_hash, invited_by, created_at, expires_at, accepted_at, revoked_at)` with RLS (owner/admin manage, nobody reads token hashes from clients), unique pending invitation per (league, lower(email)), and RPC `accept_league_invitation(token)` that inserts the membership atomically.

## Goal

Persistent, auditable invitations.

## Non-goals

- No email sending (S60), no UI.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- None (new capability).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_league_invitations.sql` | create | table, indexes, RLS, accept RPC (`security definer`, checks expiry, email match with `auth.jwt()`) |
| `supabase/tests/invitations.test.sql` | create | pgTAP |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Tokens stored hashed (sha256); raw token only exists in the email link.
- [ ] Accept fails for expired, revoked, already accepted, or mismatching email.
- [ ] Accepting twice is idempotent-safe (second call returns `already accepted`).

## Tests to write

- `supabase/tests/invitations.test.sql`: all paths

## Open questions

- Must the invitee's auth email equal the invited email? Recommended yes.
- 2026-12-09 (S90, S99): the team claim link for a league entry is a separate token table (`team_claim_links`, S99, S86 claim pattern, no email match), not a new row kind in `league_invitations`. No change to this spec.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Implementation (branch `feat/s59-league-invitations`): migration `20261215100000_league_invitations.sql`, pgTAP `supabase/tests/league_invitations.test.sql` (57 assertions). No Dart change.

- Test file name: `supabase/tests/league_invitations.test.sql` (the spec named `invitations.test.sql`), to match the table name.
- Creation is not a client write: no insert grant and no insert policy for API roles. The S60 invite function creates rows with service_role (RLS bypass). "owner/admin manage" is therefore read plus revoke for clients.
- Revoke: authenticated may update `revoked_at` only, and only for a pending invitation of a league where it is owner or admin. A revoke by `token_hash` is refused because clients cannot read the hash (use `id` or `email`).
- Column privileges: clients read every column except `token_hash`, which is never readable by a client (spec: nobody reads token hashes from clients).
- Constraints beyond the spec: role in (admin, viewer) (owner is never granted), token_hash is 64 lower-case hex, e-mail lower-case, trimmed and matching the shared address rule, `expires_at > created_at`, not both accepted and revoked, token_hash unique.
- `accept_league_invitation(text)` returns jsonb and does not raise for a bad token, so the client checks the `error` key (the S86 referee RPC pattern): `invalid_token`, `revoked`, `already_accepted`, `expired`, `email_mismatch`; checks run in that order and a failure changes nothing. A call without a user raises 42501 `not_authenticated`. Success returns `{result: accepted, league_id, role}`.
- An existing member who accepts keeps the current role (`on conflict do nothing`); the invitation is still consumed.
- Open for S60: a pending row that has expired still occupies the one-pending-per-address slot until it is revoked. S60 must revoke the old invitation before it sends a new one.
