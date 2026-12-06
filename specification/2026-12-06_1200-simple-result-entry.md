# S37 Simple (score-only) result entry (optional)

**Status:** Draft | **Release:** v0.5.0 Results & Standings | **ID:** S37

**Depends on:** `2026-12-06_1150-match-result-service.md`, `2026-12-06_1155-set-by-set-result-dialog.md`

## TLDR

Optional second mode in the result dialog: choose one of the six valid final scores without set details. The old API supported it (and an e2e test covers it) but the old UI never offered it.

## Goal

Allow fast entry when set scores are unknown.

## Non-goals

- No migration of existing matches.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- API-MATCH-PATCH (set_scores optional), e2e `set-scoring.spec.ts` 'simple mode (backward compatibility)', DLG-ADD-RESULT note about no simple mode.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/league/add_result_dialog.dart` | change | segmented control 'Set by set' / 'Final score only' |
| `lib/controllers/simple_result_controller.dart` | create | six-option state + submit |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `resultModeSets` | Set by set | Set po secie |
| `resultModeFinal` | Final score only | Tylko wynik końcowy |
| `resultModeLocked` | This match has set scores; edit them set by set. | Ten mecz ma wyniki setów; edytuj je set po secie. |

## Design notes

**Decision (2026-12-06, owner):** simple (score-only) result entry stays in scope. Record: `docs/decisions/0006-optional-extras-scope.md`.

## Acceptance criteria

- [ ] Only the six valid scores are selectable; no free text.
- [ ] Submit omits `set_scores`; the schedule row shows `H:A` without set chips.
- [ ] Editing a match that already has set scores in simple mode is blocked (DB trigger would reject mismatching set_scores) with an explanatory message.

## Tests to write

- `test/controllers/simple_result_controller_test.dart`: each of six scores; payload has no set_scores

## Open questions

None. Resolved 2026-12-06: stays in scope for v0.5.0.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
