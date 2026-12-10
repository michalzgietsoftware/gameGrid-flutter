# S20 Create league form

**Status:** Done | **Release:** v0.3.0 Leagues | **ID:** S20

**Depends on:** `2026-12-06_1030-dashboard-league-list-by-status.md`

## TLDR

Dialog/sheet to create a league: name, season, start date (default today, past days disabled, time fixed to 18:00 local), public checkbox. Pure validator in domain.

## Goal

Parity with DLG-CREATE-LEAGUE.

## Non-goals

- No editing of existing leagues (roadmap Backlog).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DLG-CREATE-LEAGUE, RULE-STR, RULE-START, API-LEAGUE-CREATE.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/validators/league_validators.dart` | create | `validateCreateLeague(CreateLeagueDraft, {DateTime now})` -> `Map<field, ValidationCode>` |
| `lib/pages/dashboard/create_league_dialog.dart` | create | responsive: dialog on wide screens, bottom sheet on narrow |
| `lib/controllers/create_league_controller.dart` | create | form state + submit |

## Service API

None in this spec.

## Controller API

```dart
class CreateLeagueController extends ChangeNotifier {
  CreateLeagueController(this._leagues, this._clock);
  Map<String,String> fieldErrors; String? bannerError; bool isSubmitting;
  DateTime startDate; bool isPublic;
  Future<League?> submit({required String name, required String season});
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `createLeagueTitle` | Create New League | Nowa liga |
| `createLeagueDescription` | Enter the details of your volleyball league. You can add teams after creating it. | Podaj dane ligi siatkówki. Drużyny dodasz po jej utworzeniu. |
| `createLeagueName` | League Name | Nazwa ligi |
| `createLeagueSeason` | Season Name | Nazwa sezonu |
| `createLeagueStartDate` | Start Date | Data startu |
| `createLeaguePublic` | Public League | Liga publiczna |
| `createLeaguePublicHint` | Public leagues can be viewed by anyone. Private leagues are only visible to you. | Ligi publiczne może oglądać każdy. Ligi prywatne widzisz tylko Ty. |
| `createLeagueSubmit` | Create League | Utwórz ligę |
| `validationStartDatePast` | Start date cannot be in the past | Data startu nie może być w przeszłości |
| `validationMaxLength100` | {field} cannot exceed 100 characters | {field} nie może przekraczać 100 znaków |

## Acceptance criteria

- [x] Rules: name and season required (trimmed) and <= 100 chars; start date required and not before today 00:00 local.
- [x] Chosen date is converted to 18:00 local and sent as a UTC ISO string (same instant the old UI produced).
- [x] Submit disabled while saving; on success the dashboard reloads and the dialog closes; API failure shows a banner.
- [x] Form resets when closed.

## Tests to write

- `test/domain/league_validators_test.dart`: empty, 100/101 chars, today ok, yesterday rejected (with injected `now`)
- `test/controllers/create_league_controller_test.dart`: success, failure, 18:00 conversion

## Open questions

- Time zone: old UI used the browser's zone for 18:00 and the scheduler later uses 18:00 UTC (Q-04). Keep as is for parity.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

1. **Typed field errors, not `Map<String,String>`.** `CreateLeagueController.fieldErrors` is a `CreateLeagueErrors` (one `LeagueFieldCode?` per field: `name`, `seasonName`, `startDate`), and `bannerError` is an `AppError?`. Pages map both to localised text, as the auth controllers do. The domain never returns display strings.
2. **Validator shape.** Not a top-level `validateCreateLeague`: `LeagueValidators.createLeague(CreateLeagueDraft, {required DateTime now})` and `LeagueValidators.leagueStartInstant(DateTime)` are static members of `abstract final class LeagueValidators` in `lib/domain/validators/league_validators.dart`. `CreateLeagueDraft` (name, seasonName, `DateTime? startDate`) and the `LeagueFieldCode` enum (`required`, `tooLong`, `startDatePast`) are in the same file. The draft has no `isPublic`, because nothing validates it.
3. **Length rule.** The 100-character limit counts `String.length` of the trimmed value (UTF-16 units), as the legacy zod `max(100)` did. The database column is plain `text` with no limit.
4. **Controller constructor and clock.** `CreateLeagueController(LeagueService, DateTime Function())` as in the spec. The default start date is the clock's day at local midnight. `setStartDate` keeps only the calendar day. `reset()` is added (the spec only said the form resets when closed; the dialog gets that by disposing the controller).
5. **Form owns the controller.** The spec said the controller is created when the form opens. `_CreateLeagueForm` (a State inside the dialog or sheet) creates it in `initState` and disposes it with the text fields, so closing the form drops everything.
6. **Optional clock on `showCreateLeague`.** Signature is `showCreateLeague(BuildContext, {DateTime Function()? now})`. The optional parameter is a test seam, so the date picker and past-day checks run against a fixed day. Production callers use `DateTime.now`.
7. **Start date is a field, not a button.** An `InkWell` around an `InputDecorator` shows the localised date (`DateFormat.yMMMd`) with a calendar icon and the field error. `showDatePicker` has `firstDate` today and `initialDate` clamped to today, because the picker asserts `initialDate >= firstDate` (the chosen day can be stale after midnight).
8. **Extra l10n key `createLeagueSuccess`.** EN "League created", PL "Liga utworzona", used by the success snackbar on the dashboard. The other 10 spec keys are added as listed, with `@` descriptions in `app_en.arb`. `validationMaxLength100` takes a `{field}` placeholder.
9. **Dialog actions.** Submit and Cancel are stacked full width in both layouts (not a right-aligned action row), so the same column fits 320 dp. Cancel and submit are disabled while saving, and `PopScope(canPop: !isSubmitting)` blocks the back button and barrier dismiss (the confirm dialog pattern). A drag-dismiss of the sheet is blocked by that same `PopScope`.
10. **Reuse of `AuthErrorBanner`.** The banner is imported from `pages/auth/auth_error_banner.dart` (it is a generic live-region banner); it was not in the file table.
11. **Wide and narrow.** `isWide(context)` picks the layout. Dialog content is capped at 480 dp width and scrolls. The sheet uses `isScrollControlled`, `useSafeArea`, `showDragHandle`, and bottom padding from `MediaQuery.viewInsetsOf` so the focused field stays above the keyboard.
12. **Dashboard wiring.** Header button and empty-state CTA both call `_createLeague`. On a non-null league it calls `_controller.refresh()` (background reload, not awaited) and shows the success snackbar through `SnackbarService.showSuccess`, after a `mounted` check. The S19 test asserting the disabled state now asserts enabled, and the dashboard integration tests cover the header, the CTA, and a created league appearing with the snackbar.
13. **Status and roadmap not changed.** Per the task, the header Status stays Draft and the roadmap row is not touched. The Done-when items for the roadmap and the one-PR rule are not ticked.
14. **Tests beyond the list.** Dialog tests use a `_GatedLeagueService` (a `FakeLeagueService` subclass) for the saving state. The controller test has its own gated subclass. The reset-on-close test reopens the form and checks the name field is empty.
15. **Dismissal while saving (verifier finding, supersedes item 9 for the sheet).** `PopScope(canPop: !isSubmitting)` was first evaluated once in the State's build, so it did not follow the save. It now sits inside the `ListenableBuilder`, so `canPop` follows `isSubmitting`. The dialog keeps its barrier (barrier tap goes through `maybePop`, which PopScope honours; tested). The bottom sheet is `enableDrag: false` and `isDismissible: false`, because the drag and barrier of a modal sheet do not go through PopScope in every Flutter version and their flags are fixed when the sheet opens. A sheet is therefore closed by Cancel (idle only), by the back button (blocked while saving), or by a successful save. Defensive path: the form reports the created league through an `onCreated` callback before it pops, and `showCreateLeague` returns that league even if the route closed without a pop value, so the dashboard still refreshes. Tests: `test/pages/dashboard/create_league_dialog_test.dart` group "dismiss while saving" (dialog barrier and back button, sheet drag, barrier and back button, each with a gated fake; the form stays open until the save completes).

