# S56 RLS policies rewrite on league_members

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S56

**Depends on:** `2026-12-06_1330-role-helper-functions.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. Replace `user_id`-based policies on `leagues`, `teams`, `matches` with role-based ones; keep public read for `is_public`. Also fix pending hardening: ownership check inside `generate_league_schedule` (Q-07), `security_invoker` on `league_standings` (Q-06), DB-side lifecycle enforcement on team writes (S22 open question).

## Goal

Authorization is data-driven by membership instead of a single owner column.

## Non-goals

- No UI.
- No new roles beyond S54.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DB-RLS visibility matrix, Q-06, Q-07, Q-12.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_rls_league_members.sql` | create | drop old policies by exact names, create new; permission matrix: owner = all incl. delete/archive; admin = teams, schedule, results, not delete/archive/members-owner; viewer = read private league |
| `supabase/migrations/<ts>_harden_schedule_rpc.sql` | create | `generate_league_schedule` checks `has_league_role(p_league_id, '{owner,admin}')` |
| `supabase/migrations/<ts>_standings_view_invoker.sql` | create | `alter view league_standings set (security_invoker = true)` |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] No policy relies on `leagues.user_id` after this migration (exceptions: `leagues_insert` and the creator clause of `leagues_select`, see Backtrack).
- [x] Public read behaviour for anonymous users is unchanged (is_public).
- [x] Team insert/update/delete requires league status `PLANNED` (DB enforced).
- [x] A rollback migration exists in the PR description.

## Tests to write

- `supabase/tests/*.sql`: pgTAP suite (S57)

## Open questions

- Is archiving allowed for admins? Recommended: owner only.
- 2026-12-09 (S90, S94): the DB-side lifecycle guard on team writes must allow a change of `teams.team_profile_id` alone in every league status (link and unlink are metadata; that column is written only by the S94/S99 RPCs behind the `app.team_link_rpc` flag). S94 calls `has_league_role` and therefore waits for this spec.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One PR for this spec only

## Backtrack

- Migrations: `20261214140000_rls_league_members.sql` (policies and guards) and `20261214140100_harden_league_rpcs.sql` (RPCs). Policy names are unchanged. Tests: `rls_league_members.test.sql`, `rls_league_rpcs.test.sql`; four old test files adjusted (admin now reads league_members; a refused RPC now raises 42501).
- `leagues_select` also admits `user_id = auth.uid()`: `insert ... returning` is checked against the select policy before the AFTER INSERT owner trigger writes the membership row, so a private league could not be created otherwise (a BEFORE trigger and a deferred FK did not help). `user_id` is immutable (trigger `leagues_guard_owner_fields`), so this adds no access. `leagues_insert` keeps `auth.uid() = user_id`.
- Decisions (docs/rbac.md defaults): admin edits settings, status, visibility, teams, schedule, results and may create referee invites and abort live matches; only the owner archives (`archived_at`) or deletes. Open question "archive for admins": owner only.
- The `user_id` bypass of the guard needs `app.archiving_profile = on` AND a non-client `current_user` (security review).
- Team lifecycle: trigger `teams_guard_league_planned` refuses insert, update and delete unless the league is PLANNED (42501 `league_not_planned`; league_id cannot move). S94 must allow a change of `team_profile_id` alone in every status; that column does not exist yet and the flag `app.team_link_rpc` was never created.
- `league_standings` was already `security_invoker = true`, so the planned `standings_view_invoker` migration was not needed. The harden RPC migration is `20261214140100_harden_league_rpcs.sql` and also covers `transition_league_status_safe`, `anonymize_team`, `abort_live_match` and `create_referee_invite`.
- The three INVOKER RPCs raise 42501 `not_league_admin` (before, `generate_league_schedule` returned success=false and a stranger could get success=true with a null version from `transition_league_status_safe`). The Dart schedule service maps the 42501 to Forbidden; the `row-level security` branch in `_mapResult` is now dead but harmless.
- Not fixed, found on the way: `transition_league_status_safe` to FINISHED with the default `p_finished_at` violates `leagues_dates_logical` for a league that starts in the future; `COMMENT ON FUNCTION` of `create_referee_invite` and `abort_live_match` still says "League owner". The archive guard also refuses `archived_at` changes by service_role (no `auth.uid()`); nothing does that today.
- Rollback SQL is in the PR description.
