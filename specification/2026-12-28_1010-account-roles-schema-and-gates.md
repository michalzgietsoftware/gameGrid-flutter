# S137 Account roles: schema, creation gates and backfill

**Status:** Done | **Release:** v0.9.1 Team editor polish and account roles | **ID:** S137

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

- [x] A user without `organizer` cannot insert a league (42501); with it they can, and the owner row is created as before (pgTAP).
- [x] A user without `team_owner` cannot insert a team profile; with it they can, up to `max_teams_per_manager` (pgTAP).
- [x] `set_referee_capability(true)` raises `role_granted_by_admin` and writes nothing; `false` removes the role and declines the open assignments (pgTAP).
- [x] `admin_set_account_role` grants and revokes by e-mail, answers `no_user` for an unknown address, and `anon`, `authenticated` and `service_role` cannot execute it (pgTAP `function_privs_are`).
- [x] Revoking `referee` with the helper declines the same assignments as `set_referee_capability(false)` (pgTAP).
- [x] `my_account_roles()` returns the stored roles of the caller only, plus `statistician` when derived (pgTAP).
- [x] After the migration, every league owner holds `organizer` and every team owner holds `team_owner` (pgTAP on fixture data).
- [ ] `supabase test db`, `mise run test-db` and `mise run e2e` pass with the updated fixtures. (`supabase test db` and `mise run test-db` pass; `mise run e2e` not run yet, owner check before merge.)

## Tests to write

- `supabase/tests/account_roles.test.sql` (new)
- the updated fixtures listed above

## Open questions

1. A league admin without `organizer` may still edit the league they are a member of (scoped role). Default: yes, `organizer` only gates creating a league.
2. A team manager added to someone else's team (S98 link request) does not need `team_owner`. Default: yes, `team_owner` only gates creating a team.

## Done when

The standard checklist; on the test project the owner grants `team_owner` to a fresh account with the helper and that account can create a team, while a second fresh account cannot.

## Backtrack

Slice A (backend SQL, implement run 1):

- Migration timestamps are `20261228100000_account_role_values.sql` and `20261228100100_account_roles.sql` (the spec said `<ts>` and `<ts+1>`).
- `set_referee_capability` and the new `decline_open_referee_assignments` use `set search_path = ''` with qualified names, as the project rule requires; the old body used `public`. Signature, return type and grants are unchanged.
- `set_referee_capability(false)` still deletes the referee row before the shared decline, so the decline runs for every withdrawal (as before).
- `admin_set_account_role` raises `invalid_argument` (22023) for a null e-mail, role or flag; the spec did not say. Revoking `referee` declines the open assignments even when the account does not hold the role, the same as `set_referee_capability(false)`.
- `admin_set_account_role` takes the first confirmed account whose e-mail matches (case-insensitive, trimmed); Supabase keeps e-mails unique, so no tie-break was added.
- `my_account_roles()` is granted to `authenticated` only and revoked from `anon` (the spec did not say which role may call it).
- `supabase/CLAUDE.md` (migration and test file map) is updated in the same change, as its own rule requires; the spec's file table did not list it.
- pgTAP: the started-match fixture sets `app.referee_rpc` around its insert (the guard rejects a started insert otherwise); the backfill check re-runs the migration's two insert statements on the fixtures, because a migration cannot run again inside the test.

Slice B (fixtures and scripts, implement run 1):

- Two pgTAP files asserted that a user can declare the referee role with `set_referee_capability(true)` (`referee_assignment_states`, 17-25, and the claim steps 79-85; `referee_assignment_notifications`). Those steps now get the role from the owner (an insert with source `granted` as postgres); the declaration itself is asserted as refused with `role_granted_by_admin` (same test count, plans unchanged). Decision 0023.
- Slice A correction: `decline_open_referee_assignments` had dropped the S106 `referee_assignment_declined` mail per declined row. It calls `referee_assignment_enqueue` again now (`20261228100100_account_roles.sql`); the migration was not applied anywhere yet.
- `scripts/db_test_users.sh confirm` also grants `organizer` and `team_owner` (source `granted`); a new `grant <email> referee` subcommand (referee only, same s49 guard) serves the claim test in `integration_test_db/rls_matrix_test.dart` through `grantReferee`.
- `scripts/e2e_test_users.sh confirm` also grants `organizer` and `team_owner` to e2e-* addresses (same regex guard); `e2e/helpers/users.ts` only gets a comment.
- `supabase/demo_data.sql`: the demo owner gets `organizer` and `team_owner`. The spec said demo referees get `referee`, but the demo data has no referee account, so none is added.
- `supabase/seed.sql` (dev-owner) is not changed: the spec does not list it, so dev-owner cannot create a league or team in the app until the owner grants the roles.

Slice C (seed and docs, implement run 1):

- `supabase/seed.sql` (not in the spec table): the local dev owner `dev-owner@example.com` gets `organizer` and `team_owner` (source `granted`), so the app keeps working locally.
- `supabase/demo_data.sql`: the demo has no referee account, so no account gets `referee` there; only `demo-owner` gets `organizer` and `team_owner` (slice B).
- Slice B fixtures: only the 13 pgTAP files that failed after slice A were changed; the other files that create leagues or teams as `authenticated` pass as they are.
- `test/contract/referee_rpc_errors_vectors.json` (not in the spec table): a `set_referee_capability` entry with `role_granted_by_admin`, so the contract test checks the new text. The VolleyRef repository keeps its own copy of this file (`hitl-todo.md`).
- `role_granted_by_admin` is raised without an `errcode` (it is P0001 by default), as the contract test requires for P0001 texts.
- Docs changed: `docs/referee-app-contract.md` (section 3 table, 3.1, 3.6, section 7, changelog, source line), `agent_docs/referee-app-handoff.md` (the claim script grants `referee` with `admin_set_account_role` on the local stack instead of calling `set_referee_capability(true)`), `docs/rbac.md` (new "Account roles" section; the league matrix stays DRAFT), `agent_docs/supabase-rls-rbac.md` (S63 paragraph corrected, S137 paragraph added), `hitl-todo.md` (new "Account roles (S137)" section: test grants, production grants, VolleyRef build).
- Not changed: `lib/controllers/referee_capability_controller.dart` and its service (`set_referee_capability` in `SupabaseMatchRefereeService`) still call `set_referee_capability(true)`. The app's "I am a referee" switch fails with `role_granted_by_admin` until S138/S139 replace it.
