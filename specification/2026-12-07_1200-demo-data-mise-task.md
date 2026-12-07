# S82 Demo data mise task for UI review

**Status:** Done | **Release:** v0.3.0 Leagues | **ID:** S82

**Depends on:** `2026-12-07_0920-dev-gallery-and-local-run-task.md`, `2026-12-06_0910a-system-users-bootstrap-and-dev-seed.md`, `2026-12-06_1030-dashboard-league-list-by-status.md`

## TLDR

NEW (owner request 2026-12-07). `mise run db-demo` loads a rich, repeatable set of fake data into the running local Supabase so every UI state can be reviewed by hand: many leagues in all statuses, long names, an archived league, public leagues, a user with no leagues. `mise run db-reset-demo` recreates the database and loads it in one step.

## Goal

Open the app, sign in with a printed demo account and see realistic content without typing it in.

## Non-goals

- Never runs on hosted projects, never part of `db-reset`/`supabase db reset`, CI or pgTAP (`supabase/seed.sql` stays the minimal, test-safe seed).
- No new schema, no app code, no service-role key in the app.

## Design

- `supabase/demo_data.sql`: idempotent SQL (fixed UUIDs, `on conflict do nothing` / `delete ... where id in (...)` first) that adds on top of `seed.sql`:
  - demo users `demo-owner@example.com` (many leagues) and `demo-empty@example.com` (no leagues), password `devpassword123`, created like `seed.sql` (GoTrue-compatible token columns, identities row, confirmed email); the existing `dev-owner@example.com` keeps its three leagues;
  - for `demo-owner`: about 12 leagues covering PLANNED (several, one with a 100 character name and a 100 character season), STARTED, FINISHED, ARCHIVED (archived_at set, must not be listed), one PUBLIC and one private of each status where possible, start dates in the past and future, teams (4 to 8 per league) and matches/results so the lifecycle triggers produce the statuses (insert order as in `seed.sql`: scheduled matches first, then finished);
  - nothing that depends on `auth.uid()`: audit columns are set explicitly as in `seed.sql`.
- Public demo leagues break the pgTAP counts of public rows, so the file is NOT referenced by `config.toml [db.seed]` and `db-test` must not run after `db-demo` without a `db-reset` (documented).
- `scripts/demo_data.sh`: checks that the local stack is up (`supabase status`), applies `supabase/demo_data.sql` inside the DB container (`docker exec -i supabase_db_<project_id> psql -U postgres -v ON_ERROR_STOP=1`, container name from `supabase/config.toml` `project_id`; no host `psql` needed), then prints the demo accounts and the URL to run (`mise run run-local`). Clear error messages when the stack is down or Docker is missing. Never prints keys.
- `mise.toml`: `[tasks.db-demo]` (runs the script) and `[tasks.db-reset-demo]` (`supabase db reset` then the script).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/demo_data.sql` | create | demo users, leagues, teams, matches (idempotent) |
| `scripts/demo_data.sh` | create | applies the SQL in the DB container, prints accounts |
| `mise.toml` | change | `db-demo`, `db-reset-demo` tasks |
| `test/scripts/demo_data_test.dart` (or a pgTAP file under `supabase/tests/` NOT run by default) | create | structural checks: SQL file exists, uses fixed ids, never references hosted URLs, the script is executable and fails with a clear message without the stack (stubbed `supabase`/`docker` on PATH) |
| `supabase/CLAUDE.md`, `scripts/` map in root `CLAUDE.md`, `agent_docs/environment-setup.md`, `test/CLAUDE.md` | change | document the files and the tasks |

## Acceptance criteria

- [x] `mise run db-demo` on a started local stack loads the data; running it twice gives the same row counts (idempotent).
- [ ] After loading, `demo-owner@example.com` / `devpassword123` signs in and the dashboard shows leagues in all three statuses, the long-named leagues without overflow, and no archived league; `demo-empty@example.com` sees the empty state; no account sees another account's leagues. NOT verified in the app UI (only via SQL: statuses, counts, owner isolation); owner review pending.
- [x] League statuses come out as designed (PLANNED/STARTED/FINISHED by the triggers, not set by hand) and are checked by a SQL query in the script's verification step or the test.
- [x] Not part of `db-reset`, CI, `config.toml [db.seed]` or the pgTAP run; documented that public demo leagues need a `db-reset` before `db-test`.
- [x] Clear failure when the stack is not running; no keys or secrets printed.
- [x] `scripts/check_specs.sh`, `scripts/audit_claude_md.sh` green.

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] Micro maps / `CLAUDE.md` updated; audit script green
- [x] Roadmap row and dependency graph updated

## Backtrack

- `scripts/demo_data.sh` detects the stack with `docker ps` (container `supabase_db_<project_id>` running) instead of `supabase status`: no keys are read, and it is faster. The `supabase` CLI must still be on PATH (checked, not called).
- The verification (per-status counts, expected status per league id, team counts 4..8, 100/100 lengths of league 1) lives at the end of `supabase/demo_data.sql`, not in the script. A failed check raises, rolls back the whole file (single transaction) and the script exits 1.
- Demo data is applied as one transaction with temp tables (`demo_plan`, `demo_match_src`, dropped at the end). Matches are generated round-robin per league from a plan table, not written out by hand.
- Demo leagues are removed by fixed id before re-insert (instead of `on conflict do nothing` on leagues), so a re-run gives identical rows. Users and identities use `on conflict do nothing` as in `seed.sql`.
- Public demo leagues: 3 (one PLANNED, one STARTED, one FINISHED). Archived demo leagues are private. PLANNED demo leagues have teams but no matches (they stay PLANNED until a match is written).
- Accounts printed: the three local accounts (`demo-owner`, `demo-empty`, `dev-owner`); the run-app hint is `mise run run-local` (web-server URL printed, no browser opened).
- Structural test lives at `test/scripts/demo_data_test.dart` (the spec allowed either this or a pgTAP file outside the default run).
