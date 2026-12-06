# supabase/ - backend (kept from the legacy project)

**Responsibility:** database schema, RLS, SQL functions, cron, edge functions, auth config. The Flutter app is only a client.

## File map

```
config.toml    - local Supabase config (ports, auth, storage); env(...) values come from the shell
migrations/    - consolidated set (squashed from the 13 legacy migrations, see docs/legacy/migration-squash-report.md):
                 20260101000000_schema.sql                    enums, tables, indexes, system/archive users
                 20260101000100_functions_triggers_views.sql  standings view, audit/signup/lifecycle triggers, RPCs, execute grants
                 20260101000200_rls.sql                       RLS enabled on every table + final policies
                 20260101000300_cron.sql                      pg_cron daily PLANNED -> STARTED
functions/     - edge functions (transition-league-status, plus README.md)
tests/         - pgTAP tests run by `supabase test db`: rls_leagues, rls_matches, schedule_generation, standings, lifecycle
```

(`.gitignore` inside `supabase/`, if present, is managed by the Supabase CLI.)

## Invariants

- NEVER edit an applied migration (the four files above are the baseline). Add a new timestamped file `migrations/<YYYYMMDDHHMMSS>_<snake_case_name>.sql`.
- Every table has RLS enabled and explicit policies in the same migration that creates it.
- Every new or changed policy gets a pgTAP test in `tests/` (anon, authenticated non-member, member, each role).
- `security definer` functions set `search_path` explicitly and are covered by tests.
- CI proves the chain: `supabase db reset` from zero, `supabase db lint`, `supabase test db`.
- No secrets in the repo; production values live in GitHub Environment secrets.

## Where new behaviour goes

Schema / policy change -> new migration + pgTAP test + service change in `lib/services/` in the same PR (or an ordered PR series). Planned RBAC: `agent_docs/supabase-rls-rbac.md`.

Local workflow: `supabase start`, `supabase db reset`, `supabase test db`, `supabase db push` (production only through CI).
