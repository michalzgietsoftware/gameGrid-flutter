# S98 League side: add team with search, and link requests

**Status:** Draft | **Release:** v0.8.1 Teams core | **ID:** S98

**Depends on:** `2026-12-09_1320-team-search-and-league-links.md`, `2026-12-09_1335-my-teams-and-team-editor-ui.md`, `2026-12-06_1345-league-members-flutter-service.md`

## TLDR

The add-team dialog of the league Teams tab (S27) gets type-ahead suggestions: after 3 typed characters (debounce 300 ms) it lists up to 10 matching teams (name, city, logo). Choosing one creates the league entry with that name and sends a link request; typing a new name keeps today's flow. The Teams tab shows "linked" or "request pending" on entries and lets owner/admin revoke or unlink. Managers see incoming requests on `/teams` and accept or decline them.

## Goal

League admins can attach existing teams; managers keep control over which leagues show their team.

## Non-goals

- No claim links (S100), no public team page (S102).
- No name sync (snapshot at link time).

## Legacy behaviour reference

TAB-TEAMS, DLG-TEAM (S26, S27): unchanged for unlinked entries, including the duplicate-name check and the `PLANNED` rule for adding entries.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/services/team_link_service.dart` | create | interface |
| `lib/services/supabase/supabase_team_link_service.dart` | create | RPC calls (S94) |
| `test/fakes/fake_team_link_service.dart` | create | fake |
| `lib/models/team_link_request.dart`, `lib/models/team_profile_suggestion.dart` | create | models |
| `lib/controllers/team_search_controller.dart` | create | debounce, minimum length, stale-response drop |
| `lib/controllers/team_form_controller.dart` | change | add with an optional selected suggestion: add entry, then `requestLink` |
| `lib/pages/league/team_dialog.dart` (S27 dialog) | change | `Autocomplete`-style suggestion list |
| `lib/pages/league/teams_tab.dart`, `lib/pages/league/team_card.dart` (S26) | change | link badge, revoke / unlink actions for owner/admin (role from S58) |
| `lib/controllers/link_requests_controller.dart`, `lib/pages/teams/link_requests_section.dart` | create | manager inbox on `/teams` |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
abstract class TeamLinkService {
  /// Server returns nothing for fewer than 3 trimmed characters; the controller does not call it then.
  Future<Result<List<TeamProfileSuggestion>>> search(String query, {int limit = 10});
  Future<Result<TeamLinkRequest>> requestLink({required String teamId, required String teamProfileId});
  Future<Result<List<TeamLinkRequest>>> incomingRequests(); // pending, for teams I manage
  Future<Result<void>> respond(String requestId, {required bool accept});
  Future<Result<void>> revoke(String requestId);
  Future<Result<void>> unlink(String teamId);
}
```

## Controller API

```dart
class TeamSearchController extends ChangeNotifier {
  TeamSearchController(TeamLinkService links, {Duration debounce = const Duration(milliseconds: 300)});
  ValueListenable<List<TeamProfileSuggestion>> get suggestions; bool get loading;
  void onQueryChanged(String text); // < 3 trimmed chars clears suggestions, no call
}
```

Only the response for the latest query is applied (sequence number). Errors clear the list silently and keep manual entry possible.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `teamSearchHint` | Type at least 3 letters to find a team | Wpisz co najmniej 3 litery, aby znaleźć drużynę |
| `teamSearchNewTeam` | Add "{name}" as a new team | Dodaj „{name}” jako nową drużynę |
| `teamLinkedBadge` | Linked team | Powiązana drużyna |
| `teamLinkPendingBadge` | Waiting for the team manager | Czeka na menedżera drużyny |
| `teamLinkRevoke` | Cancel request | Anuluj prośbę |
| `teamUnlink` | Unlink team | Odłącz drużynę |
| `linkRequestsTitle` | League requests | Prośby lig |
| `linkRequestText` | {league} ({season}) wants to add {team}. Confirm only if your team really takes part in this league. | {league} ({season}) chce dodać drużynę {team}. Potwierdź tylko, jeśli Twoja drużyna naprawdę gra w tej lidze. |
| `teamLinkedNoManager` | Linked. The team has no manager yet; you can invite one. | Powiązano. Drużyna nie ma jeszcze menedżera; możesz go zaprosić. |
| `linkRequestAccept` | Accept | Akceptuj |
| `linkRequestDecline` | Decline | Odrzuć |
| `linkRequestAcceptNote` | If the league is public, your team page becomes public. | Jeśli liga jest publiczna, strona drużyny stanie się publiczna. |

## Acceptance criteria

- [ ] No search call for 0-2 characters; one call per pause of 300 ms; a slow older response never replaces a newer one (fake with delays).
- [ ] Picking a suggestion creates the entry (S27 rules, duplicate name check) and a pending request when the team has a manager (badge: pending), or links at once when it has none (S90 D2, `teamLinkedNoManager`).
- [ ] Manager accepts: the entry shows "linked" after refresh; declining leaves it unlinked.
- [ ] Only owner/admin see revoke and unlink; viewers see badges only.
- [ ] Unlinked entries behave exactly as before (S27 tests unchanged and green).
- [ ] The accept dialog shows `linkRequestAcceptNote` when the league is public.

## Tests to write

- `test/controllers/team_search_controller_test.dart`
- `test/controllers/team_form_controller_test.dart` (extend)
- `test/controllers/link_requests_controller_test.dart`
- `test/pages/league/team_dialog_test.dart` (extend or create)
- `test/services/supabase/supabase_team_link_service_test.dart`

## Open questions

None beyond S90.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
