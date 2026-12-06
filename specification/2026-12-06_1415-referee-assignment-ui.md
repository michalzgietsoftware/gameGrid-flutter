# S64 Assign referee to match (UI)

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S64

**Depends on:** `2026-12-06_1410-match-referee-assignment-schema.md`, `2026-12-06_1345-league-members-flutter-service.md`, `2026-12-06_1140-match-model-and-schedule-list.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. In the schedule row/match page, owner/admin picks a registered user (by email, or invites them) and assigns/unassigns them as the referee of that match; assigned referee name is shown on the row and match page.

## Goal

Operational UI for referee assignment.

## Non-goals

- No availability/scheduling optimisation.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- TAB-SCHEDULE, SCR-MATCH.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/services/match_referee_service.dart` | create | `assign`, `unassign`, `listForLeague` |
| `lib/controllers/match_referee_controller.dart` | create | state |
| `lib/pages/league/assign_referee_sheet.dart` | create | picker |
| `lib/pages/league/match_row.dart` | change | referee chip |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Only owner/admin see the control.
- [ ] Removing a referee role member clears their future assignments (service handles or DB cascade, documented).
- [ ] Strings in both ARB files.

## Tests to write

- `test/controllers/match_referee_controller_test.dart`: assign/unassign

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
