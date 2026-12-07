# S28 Delete team (anonymise) action

**Status:** Draft | **Release:** v0.4.0 Teams & Schedule | **ID:** S28

**Depends on:** `2026-12-06_1105-team-list-tab.md`, `2026-12-06_0930-feedback-components.md`

## TLDR

Delete button -> confirm dialog -> anonymise team (rename + clear logo), snackbar, list refresh.

## Goal

Parity with DLG-DELETE-TEAM.

## Non-goals

- No hard delete; no restore.
- S26 seam: this spec must replace the no-op `onAdd` / `onEdit` / `onDelete` callbacks that `LeagueDetailPage` passes to `TeamsTab` (`lib/pages/league/teams_tab.dart`), wiring the real dialog or action.


## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DLG-DELETE-TEAM, API-TEAM-DELETE, Q-08, Q-09.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/league/teams_tab.dart` | change | delete wiring |
| `lib/controllers/teams_controller.dart` | change | `remove` uses `anonymizeDelete` |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `teamDeleteTitle` | Delete team | Usuń drużynę |
| `teamDeleteQuestion` | Are you sure you want to delete team "{name}"? | Czy na pewno usunąć drużynę "{name}"? |
| `teamDeleteNote` | The team will be anonymized, but all associated data (matches, results) will be preserved. | Drużyna zostanie zanonimizowana, ale wszystkie powiązane dane (mecze, wyniki) zostaną zachowane. |
| `teamDeleted` | Team deleted successfully! | Drużyna usunięta! |

## Acceptance criteria

- [ ] Dialog text: 'The team will be anonymized, but all associated data (matches, results) will be preserved.'
- [ ] After deletion the card shows the anonymised name `[Deleted Team] <name>` (same behaviour as old app).
- [ ] A `Conflict(leagueStateForbidsTeamChange)` is shown as a friendly message, not a generic error (fixes Q-09).

## Tests to write

- `test/controllers/teams_controller_delete_test.dart`: anonymise call, frozen league refused

## Open questions

- Anonymised teams still count towards the 4-team minimum and appear in standings. Keep (parity) or filter them? Owner decision.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
