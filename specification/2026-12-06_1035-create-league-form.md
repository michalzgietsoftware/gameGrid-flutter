# S20 Create league form

**Status:** Draft | **Release:** v0.3.0 Leagues | **ID:** S20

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

- [ ] Rules: name and season required (trimmed) and <= 100 chars; start date required and not before today 00:00 local.
- [ ] Chosen date is converted to 18:00 local and sent as a UTC ISO string (same instant the old UI produced).
- [ ] Submit disabled while saving; on success the dashboard reloads and the dialog closes; API failure shows a banner.
- [ ] Form resets when closed.

## Tests to write

- `test/domain/league_validators_test.dart`: empty, 100/101 chars, today ok, yesterday rejected (with injected `now`)
- `test/controllers/create_league_controller_test.dart`: success, failure, 18:00 conversion

## Open questions

- Time zone: old UI used the browser's zone for 18:00 and the scheduler later uses 18:00 UTC (Q-04). Keep as is for parity.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
