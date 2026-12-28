# S137 Account roles: schema, creation gates and backfill

**Status:** Draft | **Release:** v0.9.2 Account roles and role-based dashboard | **ID:** S137

**Depends on:** `2026-12-06_1410-match-referee-assignment-schema.md`, `2026-12-09_1310-team-profiles-and-managers-schema.md`, `2026-12-09_1410-statistician-role-schema.md`

## TLDR

Backend. Decision 0023: account roles `organizer`, `team_owner` and `referee` live in `user_capabilities` (S63) and only the platform owner grants them, in the database. Creating a league needs `organizer`, creating a team needs `team_owner`; `set_referee_capability(true)` is refused, so the referee role is no longer self-declared (this replaces the S63 rule). Existing accounts are backfilled from their data. A SQL-only helper lets the owner grant and revoke a role by e-mail. The VolleyRef contract and every test fixture that creates a league or a team follow.

## Goal

The database decides what an account may start, and only the platform owner changes it.

## Non-goals

- No UI (S138, S139) and no admin screen for granting roles.
- No change of the scoped roles: `league_members`, `team_managers`, `match_referees`, the statistician derivation (S108).
- No new role beyond `organizer` and `team_owner`; the statistician stays derived and is not stored.
- Accepting a league invitation, a statistician link or a team link request needs no account role.

## Legacy behaviour reference

NEW (owner request 2026-12-28, decision 0023). Changes S63 (self-declared referee role), S56 (`leagues_insert`) and S92 (`team_profiles_insert`).

## Design notes

- **Enum.** `alter type user_capability add value 'organizer'` and `'team_owner'`. A new enum value cannot be used in the transaction that adds it, so the values go into their own migration file, before the one that uses them.
- **`user_capabilities.source`.** The check widens from `self_declared` to `self_declared`, `granted` (the owner helper) and `backfill`. Existing rows keep `self_declared`.
- **Owner helper.** `public.admin_set_account_role(p_email text, p_role user_capability, p_on boolean) returns text`, security definer, `search_path = ''`. Execute revoked from `public`, `anon`, `authenticated` and `service_role`: only a database superuser (the SQL editor, `psql` as `postgres`) runs it. It finds the confirmed user by e-mail (lower-case, trimmed), inserts with `source = 'granted'` (on conflict nothing) or deletes, and returns `granted`, `revoked`, `unchanged` or `no_user`. Revoking `referee` declines the open assignments exactly like `set_referee_capability(false)`.
- **Shared decline.** The decline loop of `set_referee_capability(false)` moves into an internal `public.decline_open_referee_assignments(p_user uuid)` (no execute for API roles), called by both functions, so the two paths cannot drift.
- **`set_referee_capability`.** `p_on = true` raises `role_granted_by_admin` (P0001), with no write; `false` works as before. Signature and grants unchanged, so old clients get a clear error instead of a missing function.
- **Gates.**
  - `leagues_insert`: `with check (auth.uid() = user_id and public.has_capability(auth.uid(), 'organizer'))`. A refused insert is the usual RLS error (42501), which the app already maps.
  - `team_profiles_insert`: adds `and public.has_capability(auth.uid(), 'team_owner')`. The `max_teams_per_manager` limit stays.
  - `assign_match_referee` and `claim_match_referee` already require `referee`; unchanged.
- **Backfill** (in the second migration, `source = 'backfill'`, on conflict nothing): every `league_members` row with role `owner` gives its user `organizer`; every `team_managers` row with role `owner` gives `team_owner`. Referee rows stay.
- **Reading.** Users already read their own rows (`user_capabilities_select_own`). A new RPC `my_account_roles() returns text[]` (security invoker, sorted) returns the stored roles plus `statistician` when `is_statistician(auth.uid())`, so the app asks once.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_account_role_values.sql` | create | the two enum values only |
| `supabase/migrations/<ts+1>_account_roles.sql` | create | source check, `decline_open_referee_assignments`, `set_referee_capability`, `admin_set_account_role`, `my_account_roles`, the two insert policies, backfill |
| `supabase/tests/account_roles.test.sql` | create | gates, helper, RPCs, backfill, grants |
| `supabase/tests/*.test.sql` (those that create a league or a team as `authenticated`, about 31 files) | change | grant the role in the fixture first |
| `integration_test_db/` fixtures, `scripts/db_test_users.sh` | change | test users get `organizer` / `team_owner` |
| `scripts/e2e_test_users.sh`, `e2e/helpers` | change | `confirm` also grants the roles to `e2e-*@example.test` users |
| `supabase/demo_data.sql` | change | demo owner gets `organizer` and `team_owner`, demo referees `referee` |
| `docs/referee-app-contract.md` | change | `set_referee_capability(true)` refused with `role_granted_by_admin`; `referee_role_required` now means "ask the administrator" |
| `agent_docs/referee-app-handoff.md` | change | the claim script grants `referee` with `admin_set_account_role` instead of `set_referee_capability(true)` |
| `docs/rbac.md`, `agent_docs/supabase-rls-rbac.md` | change | account roles next to the scoped roles; drop the DRAFT parts this settles |
| `hitl-todo.md` | change | owner how-to: `select public.admin_set_account_role('<e-mail>', 'team_owner', true);` per hosted project; VolleyRef build for the new message |

## Service API

None (S138).

## Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [ ] A user without `organizer` cannot insert a league (42501); with it they can, and the owner row is created as before (pgTAP).
- [ ] A user without `team_owner` cannot insert a team profile; with it they can, up to `max_teams_per_manager` (pgTAP).
- [ ] `set_referee_capability(true)` raises `role_granted_by_admin` and writes nothing; `false` removes the role and declines the open assignments (pgTAP).
- [ ] `admin_set_account_role` grants and revokes by e-mail, answers `no_user` for an unknown address, and `anon`, `authenticated` and `service_role` cannot execute it (pgTAP `function_privs_are`).
- [ ] Revoking `referee` with the helper declines the same assignments as `set_referee_capability(false)` (pgTAP).
- [ ] `my_account_roles()` returns the stored roles of the caller only, plus `statistician` when derived (pgTAP).
- [ ] After the migration, every league owner holds `organizer` and every team owner holds `team_owner` (pgTAP on fixture data).
- [ ] `supabase test db`, `mise run test-db` and `mise run e2e` pass with the updated fixtures.

## Tests to write

- `supabase/tests/account_roles.test.sql` (new)
- the updated fixtures listed above

## Open questions

1. A league admin without `organizer` may still edit the league they are a member of (scoped role). Default: yes, `organizer` only gates creating a league.
2. A team manager added to someone else's team (S98 link request) does not need `team_owner`. Default: yes, `team_owner` only gates creating a team.

## Done when

The standard checklist; on the test project the owner grants `team_owner` to a fresh account with the helper and that account can create a team, while a second fresh account cannot.
