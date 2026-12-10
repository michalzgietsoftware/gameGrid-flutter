# S64 Assign referee to match (UI)

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S64

**Depends on:** `2026-12-06_1410-match-referee-assignment-schema.md`, `2026-12-06_1410a-favourite-referees-and-picker.md`, `2026-12-06_1345-league-members-flutter-service.md`, `2026-12-06_1140-match-model-and-schedule-list.md`

## TLDR

Updated 2026-12-09 (owner requirements A and E). On the schedule row and the match page, owner/admin opens a referee picker: the league's favourite referees first (S105), then search results among users with the referee role (3+ characters). Picking assigns the referee as `pending` (S63); the referee avatar next to the match is greyed out until the referee confirms, normal when confirmed, and replaced by a "declined" / "no answer" chip otherwise. Owner/admin can unassign and star a referee as a favourite from the picker. Every user gets an "I am a referee" switch in the profile (`set_referee_capability`); it is the only way to get the referee role (owner decision 2026-12-09).

## Goal

Operational UI for assigning referees and seeing at a glance whether they confirmed.

## Non-goals

- No availability schedules (Backlog, owner requirement B).
- No confirm/decline UI for the referee (S106 in GameGrid, VolleyRef through S75/S111).

## Legacy behaviour reference

TAB-SCHEDULE, SCR-MATCH.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/match_referee.dart` | create | `MatchReferee(matchId, userId, displayName, avatarUrl, status)`, `RefereeStatus` enum |
| `lib/services/match_referee_service.dart` (+ Supabase implementation, fake) | create | `listForLeague`, `assign`, `unassign`, `setRefereeCapability`, `hasRefereeCapability` |
| `lib/controllers/match_referee_controller.dart` | create | per-league assignments state |
| `lib/pages/league/assign_referee_sheet.dart` | create | picker: favourites, search, star toggle |
| `lib/components/referee_avatar.dart` | create | avatar with greyed (pending), normal (confirmed) and chip variants |
| `lib/pages/league/match_row.dart`, `lib/pages/match/match_owner_section.dart` | change | avatar and picker entry |
| `lib/pages/profile/` (profile page) | change | "I am a referee" switch |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
abstract class MatchRefereeService {
  Future<Result<List<MatchReferee>>> listForLeague(String leagueId); // active and last inactive row per match
  Future<Result<MatchReferee>> assign(String matchId, String refereeUserId); // pending
  Future<Result<void>> unassign(String matchId);
  Future<Result<bool>> hasRefereeCapability();
  Future<Result<void>> setRefereeCapability(bool on);
}
```

Error codes from S63 map to `Conflict` kinds (`notAReferee`, `matchAlreadyHasReferee`, `matchIsLive`).

## Controller API

```dart
class MatchRefereeController extends BaseController {
  MatchRefereeController(String leagueId, MatchRefereeService referees, FavouriteRefereeService favourites);
  MatchReferee? refereeFor(String matchId);
  Future<void> load();
  Future<Result<void>> assign(String matchId, String userId);
  Future<Result<void>> unassign(String matchId);
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `refereeAssign` | Assign referee | Przypisz sędziego |
| `refereeUnassign` | Remove referee | Usuń sędziego |
| `refereeFavourites` | Favourite referees | Ulubieni sędziowie |
| `refereeSearchHint` | Type at least 3 letters or an email | Wpisz co najmniej 3 litery lub e-mail |
| `refereePending` | Waiting for confirmation | Czeka na potwierdzenie |
| `refereeConfirmed` | Confirmed | Potwierdzony |
| `refereeDeclined` | Declined | Odmówił |
| `refereeExpired` | No answer | Brak odpowiedzi |
| `refereeNotAReferee` | This person has not turned on the referee role. | Ta osoba nie włączyła roli sędziego. |
| `profileIAmReferee` | I am a referee (league admins can find me and assign me to matches) | Jestem sędzią (administratorzy lig mogą mnie znaleźć i przypisać do meczu) |

## Acceptance criteria

- [ ] Only owner/admin see the picker and unassign; viewers see the avatar only.
- [ ] Favourites are listed first, then search results; no search call under 3 characters.
- [ ] Pending shows a greyed avatar with `refereePending` semantics; confirmed a normal avatar; declined/expired a chip; revoked nothing.
- [ ] The profile switch calls `setRefereeCapability` and reflects the server state.
- [ ] Strings in both ARB files; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/match_referee_controller_test.dart`
- `test/components/referee_avatar_test.dart`
- `test/pages/league/assign_referee_sheet_test.dart`
- `test/services/supabase/supabase_match_referee_service_test.dart`

## Open questions

None beyond S63.

## Backtrack

- 2026-12-09 (owner requirements A, E): added favourites (S105 dependency), confirmation states and the greyed avatar, and the profile referee switch. The old criterion "removing a referee role member clears their future assignments" is now the S63 rule for switching the referee role off.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
