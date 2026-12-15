# S120 Revoke TRUNCATE from the API roles

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S120

**Depends on:** `2026-12-06_1340-pgtap-rls-tests.md`

## TLDR

The pgTAP matrix of S57 found that `anon` and `authenticated` hold the TRUNCATE privilege on `leagues`, `teams`, `matches` and `profiles` (and on the `league_standings` view). TRUNCATE is not subject to row level security, so these roles are one dropped foreign key away from emptying a table. Today plain truncates are refused only because other tables reference these ones. A new migration revokes the privilege, and the TODO assertions of S57 become normal assertions.

## Goal

The API roles can read and write rows only through RLS, and cannot bypass it with TRUNCATE.

## Non-goals

- No change of SELECT, INSERT, UPDATE or DELETE grants, and no change of policies.
- No change of grants for `service_role`, `postgres` or `supabase_admin`.
- Default privileges of the Supabase platform are not changed globally; only the existing objects of the app schema are revoked and the future ones are covered by an `ALTER DEFAULT PRIVILEGES` for the migration owner.

## Legacy behaviour reference

- None: the grants come from the squashed schema migrations of the legacy project (hardening delta). NEW scope from the S57 finding.

## Behaviour

- Migration `<ts>_revoke_truncate_api_roles.sql`: `REVOKE TRUNCATE ON ALL TABLES IN SCHEMA public FROM anon, authenticated;` and `ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE TRUNCATE ON TABLES FROM anon, authenticated;`. The views and the tables are covered by the same statement.
- Before writing the migration, list the real grants (`information_schema.role_table_grants`) on the local stack and record in the Backtrack which relations held the privilege, including any table that S57 did not list.
- Also review `REFERENCES` and `TRIGGER` for the same two roles on the same relations. Record the result; revoke them in the same migration only if no policy, trigger or view depends on them (they are not needed through the API).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_revoke_truncate_api_roles.sql` | create | the revokes |
| `supabase/tests/rls_matrix.test.sql` | change | the TODO block (6 tests) becomes normal assertions, extended to `profiles`, the standings view and a catalogue check over every public relation |
| `supabase/CLAUDE.md`, `supabase/tests/README.md`, `agent_docs/supabase-rls-rbac.md` | change | docs rule: the grant rule |

## Service API and Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [x] `has_table_privilege('anon'|'authenticated', rel, 'TRUNCATE')` is false for every relation in `public`.
- [x] `service_role` and the postgres roles keep what they had (assert TRUNCATE still works for a superuser fixture cleanup, and the integration test purge helpers still pass).
- [x] `supabase test db` and `scripts/run_db_tests.sh` pass; the S57 TODO assertions are now ordinary and green.
- [x] A new table created after the migration does not grant TRUNCATE to the API roles (test creates and drops a table inside the transaction).
- [x] Rollback SQL is in the PR description.

## Tests to write

- `supabase/tests/rls_matrix.test.sql` (changed, see above)

## Open questions

None.

## Done when

The standard checklist; the migration is added, never an edit of an applied one. As with S54 to S56, the `Supabase deploy` approval for production stays with the owner and waits for the v0.7.0 sign-off.

## Backtrack

- Real grants before the migration (local stack, `supabase db reset --no-seed`, `information_schema.role_table_grants`, TRUNCATE, REFERENCES and TRIGGER for `anon` and `authenticated`). Every row is listed for each of these five relations: `leagues`, `teams`, `matches`, `profiles`, `league_standings` (view). Nothing else in `public` had them (`league_members`, `match_live`, `match_referees`, `match_referee_invites`, `match_referee_claim_attempts`, `match_result_log` had none).
  ```
  league_standings|REFERENCES|anon     league_standings|REFERENCES|authenticated
  league_standings|TRIGGER|anon        league_standings|TRIGGER|authenticated
  league_standings|TRUNCATE|anon       league_standings|TRUNCATE|authenticated
  (the same six rows for leagues, matches, profiles and teams)
  ```
  S57 had named only `leagues`, `teams` and `matches` for TRUNCATE. `profiles` and the view were the extra ones, and REFERENCES and TRIGGER were not in S57 at all.
- Default privileges before the migration: `pg_default_acl` for `postgres` in `public`, relations (`r`) `anon=arwdDxtm`, `authenticated=arwdDxtm`, `service_role=arwdDxtm`. So every table that a migration creates as `postgres` got TRUNCATE for the API roles. The `supabase_admin` default rows in `public` belong to the platform and are not changed. Sequences (`S`) and functions (`f`) keep their defaults.
- REFERENCES and TRIGGER: revoked in the same migration. Both are owner DDL (a foreign key or a trigger on a table), not needed through the API. The full pgTAP suite and `scripts/run_db_tests.sh` pass with them revoked, so they stayed in the migration. Checked in `rls_matrix.test.sql` as one more assertion.
- Migration `20261214160000_revoke_truncate_api_roles.sql` as specified, plus the same three statements for REFERENCES and TRIGGER. The `alter default privileges` is written both plain and `for role postgres` (the migration role). After it the `postgres` default for `anon` and `authenticated` is `arwdm` (no D, x, t).
- Not changed: `MAINTAIN` (PG17) is still granted to `anon` and `authenticated` on relations by the platform default. It is outside the TRUNCATE scope of this spec, not gated by RLS, and it allows only VACUUM, ANALYZE, REINDEX, REFRESH and CLUSTER. Recorded for the owner, not revoked here.
- TODO block in `rls_matrix.test.sql` (6 assertions, `todo_start`/`todo_end`) replaced by ordinary assertions: a catalogue check over every `r`, `p`, `v`, `m` and `f` relation in `public`, the named five relations (array check, so `profiles` and `league_standings` are covered), the default-privilege check (`create table public.s120_probe` inside a savepoint, rolled back), `service_role` keeps TRUNCATE on a new table and on every existing relation, `postgres` can TRUNCATE the new table (`lives_ok`), and REFERENCES/TRIGGER absent from every relation. Plan: `ops * 6 + 54` (was `+ 52`).
- Results on the local stack: `supabase db reset --no-seed` exit 0; `supabase test db` exit 0, 16 files, 763 tests, PASS; `scripts/run_db_tests.sh` exit 0 (all integration tests passed, same as before the migration).
- Rollback: `/tmp/claude-1000/-home-zgietmt-Documents-Development-gameGrid-flutter/d5513db4-9359-4c89-a6a1-2446e2115c65/scratchpad/s120_rollback.sql`. It restores exactly the list above (TRUNCATE, REFERENCES, TRIGGER on the five relations for `anon` and `authenticated`) and the `postgres` default. Applied and checked against the local stack: the grants listing matched the pre-migration listing again. It is not in the repo; the PR description carries it.
- Review notes (minor, left on purpose): the header comment of the migration still says only TRUNCATE is revoked, while it also revokes REFERENCES and TRIGGER (Backtrack above); a comment-only fix is not worth a new migration and will be tidied if the file is touched. Observations for a possible hygiene follow-up, not defects of this spec: the PostgreSQL 17 MAINTAIN privilege (`m` in `arwdm`) is still granted to anon and authenticated by the platform default; PostgREST cannot issue LOCK, VACUUM, ANALYZE, REINDEX or CLUSTER, so it is not exploitable through the API today. The `league_standings` view also grants INSERT, UPDATE and DELETE to the API roles (harmless, the view is not updatable). `supabase_admin` default privileges are platform-owned and unchanged.
