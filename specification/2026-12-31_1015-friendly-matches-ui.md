# S187 Friendly matches UI: create, invite, accept and squad

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S187

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-31_1010-friendly-matches-schema.md`, `2026-12-31_1000-match-squad-ui.md`

## TLDR

UI for S186. The team panel gets a section "Friendly matches": a manager creates a friendly with date, time, place and match rules, and picks the opponent by the team search or types a name. The invited team sees the invitation in the notifications section and accepts or declines. Each friendly opens a private match page with the squad dialog of S184 and an optional result.

## Goal

Two teams agree a friendly in the app and both have the squad and the statistics for it.

## Non-goals

- No public page, no referee, no chat with the other team.

## Legacy behaviour reference

NEW. Patterns: team search and link requests (S98), match page, match rules form (S159).

## Design notes

- Section in the team editor: upcoming and past friendlies, each with opponent, time, place and the invitation state (waiting, accepted, declined, or a typed opponent).
- Create dialog: opponent (search field reusing `TeamSearchController`, or "Team without a profile" with a name), date and time, place (optional), match rules (the form of S159, default best of 3).
- Invitation: the existing link request card in the notifications section, with the text `friendlyInvitation`.
- Match page: reached only from the team panel; shows teams, time, place, rules, the squad action for the own team and, for the organiser, result entry and "Cancel the friendly".
- Members of both teams (S178) see the friendly in the list of upcoming matches.
- Plan ended: creating is disabled with the banner of S176; existing friendlies stay readable.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `lib/services/friendly_service.dart`, `lib/services/supabase/supabase_friendly_service.dart`, `test/fakes/fake_friendly_service.dart` | create | RPC wrappers of S186 |
| `lib/models/friendly_match.dart` | create | model |
| `lib/controllers/friendlies_controller.dart`, `lib/controllers/friendly_form_controller.dart` | create | section and dialog logic |
| `lib/pages/teams/friendlies_section.dart`, `lib/pages/teams/friendly_form_dialog.dart` | create | views |
| `lib/pages/teams/team_editor_page.dart`, `lib/pages/match/match_page.dart`, `lib/pages/dashboard/notifications_section.dart`, `lib/pages/teams/team_upcoming_matches_section.dart` | change | entry points, invitation text |
| `lib/domain/validators/team_validators.dart` | change | place and opponent name |
| `lib/domain/app_error.dart`, `agent_docs/error-codes.md` | change | `friendlyLimitReached`, `friendlyNotEditable` |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
abstract class FriendlyService {
  Future<Result<List<FriendlyMatch>>> myFriendlies(String teamProfileId);
  Future<Result<FriendlyMatch>> create(FriendlyDraft draft);
  Future<Result<void>> update(String matchId, FriendlyDraft draft);
  Future<Result<void>> cancel(String matchId);
  Future<Result<void>> submitResult(String matchId, List<SetScore> sets);
}
```

## Controller API

```dart
class FriendlyFormController extends ChangeNotifier {
  FriendlyFormController(String teamProfileId, FriendlyService friendlies, TeamSearchController search);
  Future<Result<FriendlyMatch>> submit();
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `friendliesTitle` | Friendly matches | Sparingi |
| `friendlyCreate` | Arrange a friendly | Umów sparing |
| `friendlyOpponent` | Opponent | Przeciwnik |
| `friendlyOpponentWithoutProfile` | Team without a profile | Drużyna bez profilu |
| `friendlyPlace` | Place (optional) | Miejsce (opcjonalnie) |
| `friendlyInvitation` | {team} invites you to a friendly on {date}. | Drużyna {team} zaprasza na sparing {date}. |
| `friendlyStateWaiting` | Waiting for the answer | Czeka na odpowiedź |
| `friendlyStateAccepted` | Accepted | Przyjęty |
| `friendlyStateDeclined` | Declined | Odrzucony |
| `friendlyCancel` | Cancel the friendly | Odwołaj sparing |
| `friendlyCancelConfirm` | The match, its squads and statistics will be deleted. | Mecz, składy i statystyki zostaną usunięte. |
| `friendliesEmpty` | No friendly matches yet. | Nie ma jeszcze sparingów. |

## Acceptance criteria

- [ ] A manager creates a friendly against a found team and against a typed name.
- [ ] The invited team's manager accepts or declines from the notifications section; the state updates in the organiser's list.
- [ ] The friendly page is not reachable without being a manager or member of one of the teams.
- [ ] The squad dialog of S184 works for the own team; the result is optional.
- [ ] With `plan_required` the create action is disabled and the banner is shown.
- [ ] S172 measures: the place field is about the match; no free text about a person is added.
- [ ] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/friendlies_controller_test.dart`
- `test/controllers/friendly_form_controller_test.dart`
- `test/services/supabase/supabase_friendly_service_test.dart`
- `test/pages/teams/friendlies_section_test.dart`
- `test/pages/teams/friendly_form_dialog_test.dart`

## Open questions

None beyond S186.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
