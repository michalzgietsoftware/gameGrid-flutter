# S120 Revoke TRUNCATE from the API roles

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S120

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

- [ ] `has_table_privilege('anon'|'authenticated', rel, 'TRUNCATE')` is false for every relation in `public`.
- [ ] `service_role` and the postgres roles keep what they had (assert TRUNCATE still works for a superuser fixture cleanup, and the integration test purge helpers still pass).
- [ ] `supabase test db` and `scripts/run_db_tests.sh` pass; the S57 TODO assertions are now ordinary and green.
- [ ] A new table created after the migration does not grant TRUNCATE to the API roles (test creates and drops a table inside the transaction).
- [ ] Rollback SQL is in the PR description.

## Tests to write

- `supabase/tests/rls_matrix.test.sql` (changed, see above)

## Open questions

None.

## Done when

The standard checklist; the migration is added, never an edit of an applied one. As with S54 to S56, the `Supabase deploy` approval for production stays with the owner and waits for the v0.7.0 sign-off.
