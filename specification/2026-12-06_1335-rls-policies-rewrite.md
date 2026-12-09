# S56 RLS policies rewrite on league_members

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S56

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

- [ ] No policy relies on `leagues.user_id` after this migration.
- [ ] Public read behaviour for anonymous users is unchanged (is_public).
- [ ] Team insert/update/delete requires league status `PLANNED` (DB enforced).
- [ ] A rollback migration exists in the PR description.

## Tests to write

- `supabase/tests/*.sql`: pgTAP suite (S57)

## Open questions

- Is archiving allowed for admins? Recommended: owner only.
- 2026-12-09 (S90, S94): the DB-side lifecycle guard on team writes must allow a change of `teams.team_profile_id` alone in every league status (link and unlink are metadata; that column is written only by the S94/S99 RPCs behind the `app.team_link_rpc` flag). S94 calls `has_league_role` and therefore waits for this spec.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
