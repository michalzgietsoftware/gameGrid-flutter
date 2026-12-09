# S63 match_referees table, referee role and RLS

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S63

**Depends on:** `2026-12-06_1335-rls-policies-rewrite.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. The `referee` role is scoped to a single match (decision 2026-12-06, `docs/decisions/0008-roles.md`): it is NOT a `league_members` role. Table `match_referees(match_id, referee_user_id, assigned_by, assigned_at)` and RLS: owner/admin manage, a referee reads their own assignments and exactly the matches they are assigned to (even in private leagues), and nothing else of the league.

## Goal

Data model for 'who referees which match'.

## Non-goals

- No UI, no result submission.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-MATCH QR payload (the referee app scans match/league ids), `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md` (`match_referees` draft, superseded).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_match_referees.sql` | create | table, RLS, helper `is_assigned_referee(match_id)` (no change to `league_role`) |
| `supabase/tests/match_referees.test.sql` | create | pgTAP |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] A referee sees only assigned matches in private leagues; admins/owners see all.
- [ ] Unique `(match_id, referee_user_id)`.
- [ ] Assignment needs only a registered user (no `league_members` row); assigning does not grant access to any other match or league data.

## Tests to write

- `supabase/tests/match_referees.test.sql`: matrix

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

Recorded during implementation (S86, slices A1a, A1b and A3, 2026-12-08 and 2026-12-09):
- The `match_referees` table is created as specified here (`20261208140000_referee_link_schema.sql`). The assignment is made by the QR claim (`claim_match_referee`, source `qr_claim`), not by an owner UI; the owner UI is S64.
- Helper functions `is_match_referee` and `is_match_owner` back the RLS policies (see S86 Backtrack, A1a item 1). The `matches_select_assigned` policy is S86's narrow read.
- One active referee per match by default (Q-S86-6); the table allows more rows for later line judges.
- The contract for the referee app is `docs/referee-app-contract.md`.
