# S64 Assign referee to match (UI)

**Status:** Done | **Release:** v0.9.0 Referee integration | **ID:** S64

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

- [x] Only owner/admin see the picker and unassign; viewers see the avatar only.
- [x] Favourites are listed first, then search results; no search call under 3 characters.
- [x] Pending shows a greyed avatar with `refereePending` semantics; confirmed a normal avatar; declined/expired a chip; revoked nothing.
- [x] The profile switch calls `setRefereeCapability` and reflects the server state.
- [x] Strings in both ARB files; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/match_referee_controller_test.dart`
- `test/components/referee_avatar_test.dart`
- `test/pages/league/assign_referee_sheet_test.dart`
- `test/services/supabase/supabase_match_referee_service_test.dart`

## Open questions

None beyond S63.

## Backtrack

- 2026-12-09 (owner requirements A, E): added favourites (S105 dependency), confirmation states and the greyed avatar, and the profile referee switch. The old criterion "removing a referee role member clears their future assignments" is now the S63 rule for switching the referee role off.

- 2026-12-22 (S64 implementation, iteration 1): deviations from the spec as written.
  - Migration `supabase/migrations/20261222120000_list_league_match_referees.sql` and pgTAP `supabase/tests/list_league_match_referees.test.sql` (the allowed RPC). RLS does not let an owner read a referee's `profiles` row or a viewer read `match_referees`, so `list_league_match_referees(p_league_id)` is security definer: any league member reads the rows and the avatar; `display_name` is returned to owner and admin only (null for a viewer, so viewers see the avatar only).
  - Extra file `lib/controllers/referee_capability_controller.dart` (`RefereeCapabilityController(MatchRefereeService)`): the profile switch state (load, setEnabled, saveError). The spec gave no controller for it and `MatchRefereeController` is per league.
  - Extra file `lib/pages/profile/referee_section.dart`. The switch sits under the account information, not as its own rail entry (the rail label would be the long switch text).
  - `MatchRefereeController` takes the favourites service as its third constructor argument (as the spec API says) and adds the picker methods the sheet needs: `searchReferees(text)`, `toggleFavourite(candidate)`, getters `favourites`, `candidates`, `query`, `searching`, `pickerError`, `refreshError`, `isBusy(matchId)`. A 1-2 character query makes no call; the empty query reads the favourites only.
  - Extra l10n keys (both ARB files): `refereeFavouriteAdd`, `refereeFavouriteRemove` (star button tooltip and label) and `refereeNoResults` (empty search). The spec table has no text for them.
  - `ConflictKind.matchIsLive` and `ConflictKind.notAReferee` added as the spec says; `notAReferee` shows `refereeNotAReferee`, `matchIsLive` and `matchAlreadyHasReferee` show the generic conflict text (no key in the spec table). `mapMatchRefereeRpcError` added to `lib/services/error_mapper.dart`; `agent_docs/error-codes.md` has its section.
  - `RefereeStatus.isActive` on the enum (model helper). `RefereeAvatar` takes the `MatchReferee` (not the loose fields) and a `size`.
  - `AppDependencies` gets optional `matchReferees` and `favouriteReferees` (the S105 service was not wired before); `bootstrapApp` passes the Supabase ones.
  - Design token `AppComponentTokens.pendingOpacity` (0.5) in `lib/design/component_tokens.dart`.
  - Wiring: `ScheduleTab` takes `referees` and `canAssignReferee` (rows show the avatar, the picker button for owner and admin on scheduled matches); `MatchRow` takes `referee` and `onReferee`; `MatchOwnerSection` takes `referees` (avatar and picker button); `MatchPage` creates the owner's referee controller; `LeagueDetailPage` creates one controller per league for any member. The picker is shown to owner and admin through `LeagueRules.canViewMembersAsRole` (the same owner-and-admin rule as the Members tab), no new rule method.
  - Size: `lib/pages/league/league_detail_page.dart` is 518 lines after the wiring (`scripts/loc_check.sh` warns at 500; it was already close to the soft limit). Split in iteration 2 (see below).
  - Tests beyond the list: `test/fakes/fake_match_referee_service.dart`, `test/services/match_referee_error_mapper_test.dart`, `test/controllers/referee_capability_controller_test.dart`. The sheet test also covers unassign and the star.

  - Iteration 2 (verifier issues): the search early return under 3 characters now bumps the search id, so an answer still in flight for an older query is dropped (regression test in `match_referee_controller_test.dart`). `lib/pages/league/league_detail_page.dart` was 518 lines (warn at 500); the referee controller lifecycle moved to a new `lib/pages/league/league_referees.dart` (class `LeagueReferees`) and the visibility handlers to a new `lib/pages/league/league_visibility_actions.dart` (top-level `setLeagueVisibility`). Behaviour unchanged. New widget tests: `test/pages/league/match_row_referee_test.dart`, `test/pages/match/match_owner_section_referee_test.dart` (320 dp, text scale 2).

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant `CLAUDE.md` maps updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
