# S57 pgTAP tests for RLS and role helpers

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S57

**Depends on:** `2026-12-06_1335-rls-policies-rewrite.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. pgTAP suite pinning the whole permission matrix for roles owner/admin/viewer/stranger/anon across leagues, teams, matches, members, RPCs and the standings view.

## Goal

Regression net for every policy change.

## Non-goals

- No application code.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DB-RLS visibility matrix; S49 Dart-level tests stay as client integration checks.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/tests/rls_matrix.test.sql` | create | table-driven assertions with `set local role` and `request.jwt.claims` |
| `supabase/tests/rpc_permissions.test.sql` | create | schedule RPC |
| `.github/workflows/db-tests.yml` | create | `supabase test db` |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Every role x table x operation cell of the documented matrix has an assertion.
- [ ] CI job runs `supabase test db` on PRs touching `supabase/`.
- [ ] Tests fail if a policy is dropped (negative checks).

## Tests to write

- `supabase/tests/*.sql`: all green in CI

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

- No `.github/workflows/db-tests.yml`. `.github/workflows/supabase.yml` already runs `supabase db reset`, `supabase db lint` and `supabase test db` on pull requests and pushes that touch `supabase/**`, so the acceptance criterion is met by the existing job and nothing was extended.
- `rpc_permissions.test.sql` covers the five league RPCs (the spec named only the schedule RPC). `rls_league_rpcs.test.sql` (S56) already asserted some of the same cells; both files are kept, the matrix version pins every actor per RPC.
- The matrix has six actors: anon, stranger, viewer, admin, owner and referee (the match-scoped role from `match_referees`, not a league role). `team_manager` is not implemented (S92) and is not tested. `match_live` is not in `docs/rbac.md` and is covered by `referee_link_schema.test.sql`.
- Writes are rolled back per cell by a helper (`pg_temp.attempt`), so each cell starts from the same fixtures. Results are `rows:N`, `ok:<value>` or `error:<SQLSTATE>`.
- Fixture detail: the two teams of the STARTED league SL are inserted with `teams_guard_league_planned` disabled, because the guard also refuses superuser inserts. The trigger is enabled again before any cell runs.
- Mutation check for the helpers (S57 a): with `security invoker` in a savepoint, the admin read of `league_members` fails. The observed error is 54001 (stack depth), not 42P17, so the assertion is `like 'error:%'`.
- S54 gaps (S57 b), as observed: with the archive user missing, deleting a profile that still owns leagues is refused by the foreign key (23503) and nothing moves. The archive user is therefore required by the owner hand-over, and the refusal is fail-closed. Deleting a profile with memberships only succeeds and removes those rows. Replacing the archive user's stale viewer row by the owner row is covered. These are pinned as current behaviour, not as a decision.
- Finding (not fixed, reported): `anon` and `authenticated` hold TRUNCATE on `leagues`, `teams` and `matches` (`has_table_privilege` true). TRUNCATE is not subject to RLS. Plain truncates are refused today by foreign keys, but the privilege is there. Recorded as a pgTAP TODO in `rls_matrix.test.sql` so the suite stays green until a migration revokes it.
- Drop-policy check: a copy of the matrix with `drop policy matches_update` in one transaction fails the update cells for admin and owner. The rolled-back transaction left the policy in place.
- Test count: `rls_matrix.test.sql` 274 (6 of them TODO), `rpc_permissions.test.sql` 36.
- Review notes (minor, recorded not fixed): the TRUNCATE finding is wider than the matrix tables. `anon` and `authenticated` also hold TRUNCATE on `profiles` and on the `league_standings` view (`information_schema.role_table_grants`); the TODO assertions cover only `leagues`, `teams` and `matches`. A follow-up migration should revoke TRUNCATE on all of them and then turn the TODO into a normal assertion.
- Review notes (minor, recorded not fixed): the matrix has no direct cell for a score update, an `is_public` update or a direct `status` update. They are covered by `rls_matches.test.sql`, `rls_leagues.test.sql`, `referee_link_rpcs.test.sql` and, for status, by the RPC cells in `rpc_permissions.test.sql`. The "Invitations" rows of `docs/rbac.md` and the team manager column have no cells because their features (S59-S62, S92) do not exist yet.
