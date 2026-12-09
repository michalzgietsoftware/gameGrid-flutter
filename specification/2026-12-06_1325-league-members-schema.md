# S54 league_members table, enum and backfill

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S54

**Depends on:** `2026-12-06_1320-cutover-deploy-and-rollback.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. Create `league_role` enum and `league_members(league_id, user_id, role, created_at, created_by)`, backfill one `owner` row per existing league from `leagues.user_id`, and add an insert trigger on `leagues` that creates the owner row. `leagues.user_id` stays as creator (legacy) in this release.

## Goal

Schema only. No policy or client change.

## Non-goals

- No RLS rewrite (S56), no helper functions (S55), no UI.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DB-RLS visibility matrix, `league` ownership via `user_id`, DB trigger `trigger_handle_profile_deletion` (archive user).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_league_members.sql` | create | enum `league_role ('owner','admin','viewer')` (`referee` is NOT a league role: it is scoped to a single match in S63), table, PK `(league_id, user_id)`, FKs with cascade, index on `user_id`, backfill, trigger |
| `docs/rbac.md` | create | role definitions and permission matrix draft |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Every existing league has exactly one `owner` member equal to `leagues.user_id` after migration (verification query in migration comments).
- [ ] New leagues get the owner row via trigger within the same transaction.
- [ ] Profile deletion handler (`handle_profile_deletion`) also reassigns membership to the archive user or removes it (decision in open question).
- [ ] Migration is idempotent-safe on a fresh `supabase db reset`.

## Tests to write

- `supabase/tests/league_members_schema.test.sql`: pgTAP: backfill count equals leagues count, trigger creates owner row

## Open questions

- Role set for v0.8.0: owner, admin, viewer (viewer only matters for private leagues). 'team_manager' from the old plan is out of scope. Confirm.
- Keep `leagues.user_id` forever or deprecate? Recommended: keep as creator, never use for authorization after S56.
- 2026-12-09 (S90): team managers are NOT a league role. They live in the team-scoped table `team_managers` (S92, v0.10.0); the `league_role` enum stays `owner`, `admin`, `viewer` (decision 0008). No change to this spec.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
