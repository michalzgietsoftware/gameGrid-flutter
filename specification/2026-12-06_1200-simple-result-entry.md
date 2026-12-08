# S37 Simple (score-only) result entry (optional)

**Status:** Done | **Release:** v0.5.0 Results & Standings | **ID:** S37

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
| `lib/pages/league/add_result_simple.dart` | create | mode selector, six score chips, locked note, dialog header (split from the dialog to stay under 400 LOC) |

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

- [x] Only the six valid scores are selectable; no free text.
- [x] Submit omits `set_scores`; the schedule row shows `H:A` without set chips.
- [x] Editing a match that already has set scores in simple mode is blocked (DB trigger would reject mismatching set_scores) with an explanatory message.

## Tests to write

- `test/controllers/simple_result_controller_test.dart`: each of six scores; payload has no set_scores
- `test/pages/league/add_result_dialog_test.dart` (group `final score only (S37)`): mode switch, choose a score and save, locked message for a match with sets, Polish labels, 320 dp at text scale 2 with the options and buttons reachable
- Double submit guard and locked-with-sets are covered in the controller test

## Open questions

None. Resolved 2026-12-06: stays in scope for v0.5.0.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One PR for this spec only

## Backtrack

Recorded during implementation (S37, round 1):

- Controller API: `SimpleResultController(MatchService, leagueId, Match)` with `selected`, `select(FinalScore)`, `locked`, `canSave`, `isSubmitting`, `submit()`. `FinalScore` is an enum of the six scores (`home`, `away`). The spec left the API open ("None in this spec").
- `locked` is `match.setScores` non-empty. A locked `submit()` makes no call and returns `Err(Validation({}, 'setScoresPresent'))`; a submit without a selection returns `Err(Validation({}, 'noFinalScore'))`. These are machine codes, not shown to users.
- File split: the mode selector, the six choice chips, the locked note and the dialog header are in `lib/pages/league/add_result_simple.dart` (`ResultEntryMode`, `AddResultModeSelector`, `AddResultFinalScores`, `AddResultNote`, `AddResultHeader`). The set-by-set body stays in the dialog, which would otherwise pass 400 LOC.
- Default mode is always set by set, also for a match with set scores; the final-score segment is disabled and explained by `resultModeLocked` instead.
- Options are labelled with their score text (`3:0` and so on), with no extra accessible-label key; the spec's l10n table has no key for it.
- Switching modes unfocuses the focused set field first, so its row autofills before the rows leave the tree.
- Widget tests are added to `test/pages/league/add_result_dialog_test.dart` as planned (the file is near 500 LOC).
