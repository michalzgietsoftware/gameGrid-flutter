# S98 League side: add team with search, and link requests

**Status:** Done | **Release:** v0.8.1 Teams core | **ID:** S98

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

- [x] No search call for 0-2 characters; one call per pause of 300 ms; a slow older response never replaces a newer one (fake with delays).
- [x] Picking a suggestion creates the entry (S27 rules, duplicate name check) and a pending request when the team has a manager (badge: pending), or links at once when it has none (S90 D2, `teamLinkedNoManager`).
- [x] Manager accepts: the entry shows "linked" after refresh; declining leaves it unlinked.
- [x] Only owner/admin see revoke and unlink; viewers see badges only.
- [x] Unlinked entries behave exactly as before (S27 tests unchanged and green).
- [x] The accept dialog shows `linkRequestAcceptNote` when the league is public.

## Tests to write

- `test/controllers/team_search_controller_test.dart`
- `test/controllers/team_form_controller_test.dart` (extend)
- `test/controllers/link_requests_controller_test.dart`
- `test/pages/league/team_dialog_test.dart` (extend or create)
- `test/services/supabase/supabase_team_link_service_test.dart`

## Open questions

None beyond S90.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant `CLAUDE.md` maps updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations made in slice 1 (service layer, date 2026-12-17; `lib/services/team_link_service.dart`, `lib/services/supabase/supabase_team_link_service.dart`, `lib/models/team_link_request.dart`, `lib/models/team_profile_suggestion.dart`, `lib/models/team.dart`, `lib/domain/app_error.dart`, `lib/services/error_mapper.dart`):

- `requestLink` returns `Result<TeamLinkResult>` (a small type with `requestId`, `status` and `isLinked`), not `Result<TeamLinkRequest>`. The RPC `request_team_link` returns `(request_id, status)` (S94 Backtrack), not a request row, so the sketch's return type could not be filled. `accepted` means linked at once (team without managers).
- Extra method `pendingForLeague(String leagueId)`: pending requests of the entries of one league, newest first. The Teams tab needs "request pending" on each entry (acceptance criteria), and `incomingRequests` only lists the caller's managed teams. It reads `teams!inner(name, league_id)` and `team_profiles(name)`, filtered by `teams.league_id`.
- `incomingRequests` embeds `teams(name, leagues(name, season_name, is_public))` and `team_profiles!inner(name, team_managers!inner(user_id))`, filtered on the caller's `team_managers.user_id`. The filter is needed: RLS on `team_link_requests` also lists rows for league owners and admins, who are not the inbox's audience. A manager of the profile sees the league name, season and public flag only when RLS returns the `leagues` embed. For a private league the embed may be null (or the manager cannot read the league at all), so `TeamLinkRequest` keeps every league field nullable and the inbox must not depend on them.
- `respond`, `revoke` and `unlink` return `Result<void>` as in the sketch; the RPC values (`request_id`, `status`) are ignored. The `team_link_requests` and `respond_team_link` answers are not needed by the slice-1 callers.
- `TeamLinkStatus` enum (pending, accepted, declined, revoked) and `TeamLinkRequest.status` use it; `TeamLinkRequest` also carries `teamName`, `profileName`, `leagueName`, `season`, `leagueIsPublic` and `createdAt` as nullable display fields.
- Team select: `SupabaseTeamService` keeps `select()` (which is `*`, so `teams.team_profile_id` is read without a change in the query). The sketch asked for an explicit list; an explicit list would have changed every existing select assertion for no behaviour change. `Team` reads `team_profile_id` (nullable) and writes it in `toJson`.
- `search` does not check the 3-character minimum itself. The database returns no rows below 3 trimmed characters (S94), and the controller (slice 2) does not call below 3.
- ConflictKinds added: `teamAlreadyLinked`, `linkRequestPending`, `linkRequestNotPending`, `teamNotLinked`, `teamProfileNotFound`. The `appErrorMessage` switch has one text per new kind (l10n keys `appErrorTeamAlreadyLinked`, `appErrorLinkRequestPending`, `appErrorLinkRequestNotPending`, `appErrorTeamNotLinked`, `appErrorTeamProfileNotFound`, EN and PL). These are error texts; the sketch's `l10n keys` table (dialog and inbox texts) is for slices 2 and 3.
- The service `SupabaseTeamLinkService` takes `currentUserId` (`String? Function()`) like the sibling services; no user gives Unauthenticated with no request.
- Slice 1 scope: the controllers, dialog, Teams tab, inbox page and their tests are not in this slice. The fake (`test/fakes/fake_team_link_service.dart`) is ready for them.

Deviations made in slice 2 (controllers, 2026-12-17; `lib/controllers/team_search_controller.dart`, `lib/controllers/team_form_controller.dart`, `lib/controllers/teams_controller.dart`, `lib/controllers/link_requests_controller.dart` and their tests):

- `TeamFormController` and `TeamsController` take the link service as a public named field `links` (`{TeamLinkService? links}`), not a private `_links` set in the initializer: `prefer_initializing_formals` rejects the private form for a named parameter.
- `TeamFormController.submit` takes `suggestion` as an optional named argument. The outcome enum is `TeamLinkOutcome { linkedNow, pending, failed }` (no "none": `linkOutcome` is null without a suggestion). A new submit clears the previous link outcome.
- `TeamsController.pendingByTeam` is kept on a failed pending read (the last value, empty on the first load), not cleared. The read is ignored, as the sketch says; the stale badge until the next successful read is accepted.
- `TeamsController.revokeRequest(team)` looks up the pending request in `pendingByTeam`: no entry gives `Conflict(linkRequestNotPending)` with no call, without `links` it gives `Conflict(businessRuleViolation)`. The second call for a team in flight is refused with `businessRuleViolation`, as `remove()` does. `unlink(team)` uses the same guards.
- `TeamSearchController` sends the trimmed query with `limit: 10`. `loading` is true while the search call is awaited, not during the debounce; the list of the previous query stays until the new answer.
- `LinkRequestsController.respond` also notifies when the answer starts (`isResponding` flips for the busy indicator). A second answer for the same request in flight returns `Conflict(businessRuleViolation)` with no call, as the other controllers do.
- Tests use real short timers (debounce 10 to 30 ms) and one real 300 ms wait for the default debounce: `fake_async` is not a declared dev dependency and the sketch allowed the debounce parameter.

Deviations made in slice 3 (league UI and l10n, 2026-12-17; `lib/pages/league/team_dialog.dart`, `lib/pages/league/team_suggestions.dart`, `lib/pages/league/team_card.dart`, `lib/pages/league/teams_tab.dart`, `lib/pages/league/team_link_actions.dart`, `lib/pages/league/league_detail_page.dart`, `lib/app_dependencies.dart`, `lib/app_bootstrap.dart`, `lib/components/snackbar_service.dart`, `lib/domain/league_rules.dart`, ARB files):

- The snackbars are shown inside `showTeamDialog`, not by the caller. The dialog keeps `Future<bool>` (its signature stays backward compatible for S27); its form pops a private result with the link outcome and the failure text, and the function shows teamLinkedNoManager (linked at once), teamAdded or teamUpdated, or an error snackbar (`teamLinkRequestFailed` followed by the reason). `SnackbarService.showErrorOn(messenger, message)` is new for the error case.
- `canManageLink` (owner and admin) comes from a new `LeagueRules.canManageTeamLinksAsRole(role)` (`_canEditAsRole`, not blocked by the league status). The sketch said `canManageMembersAsRole`, which is owner only, and the acceptance criteria say owner and admin.
- `AppDependencies.teamLinks` is optional (`TeamLinkService?`), like the other late-added services (`leagueMembers`, `teamRoster`). `bootstrapApp` passes the Supabase one; the test helpers pass `FakeTeamLinkService` by default.
- Keys added beyond the sketch table: `teamUnlinkNote`, `teamUnlinked`, `teamLinkRevoked` and `teamLinkRequestFailed` (snackbars and the unlink dialog note), and `linkRequestTextUnknownLeague` (requested). The unlink confirm uses `teamUnlink` as its title and its confirm button label, so no separate title key exists. The inbox keys (`linkRequestsTitle`, `linkRequestText`, `linkRequestAccept`, `linkRequestDecline`, `linkRequestAcceptNote`) are in both ARB files now and are used by slice 4.
- The suggestion list is open while the name is being typed (and at first, where it shows the hint). It closes after a pick or the new-team row and reopens on the next edit. The sketch's "hint when fewer than 3 characters" is the list's content in that state, not a separate widget. The list has up to 10 suggestions from the server plus the new-team row, so 11 rows at most.
- The new-team row is shown from 3 trimmed characters; a pick clears the search, so the list does not come back for the picked name until the user edits it.
- Link state of a card: `teamLinkStateOf(team, pendingByTeam)` in `team_card.dart`; linked (a team profile id) wins over pending. The badge is a `Chip` with an icon. `TeamLinkState.none` builds the same tree as before S98 (no badge widget, no extra spacing).
- Revoke and unlink live in `lib/pages/league/team_link_actions.dart` (`revokeTeamLink`, `showUnlinkTeamDialog`), so `league_detail_page.dart` stays one file (it was over the 400 soft limit before this slice; 494 lines after the wiring, below the 500 CI warning).
- Test helper `test/helpers/team_dialog_helpers.dart` takes `links` (S98 search) as an optional parameter; the S27 tests are unchanged and green.
- (Superseded in slice 4: the fake now removes the request on revoke and respond.)

Deviations made in slice 4 (manager inbox, 2026-12-17; `lib/pages/teams/link_requests_section.dart`, `lib/pages/teams/my_teams_page.dart`, `test/fakes/fake_team_link_service.dart`, `test/services/supabase/supabase_team_link_inbox_test.dart`, ARB files):

- The section reads `Dependencies.teamLinks` itself (no constructor argument). With no service it builds nothing. `MyTeamsPage` always includes `LinkRequestsSection()`, placed above the team list.
- The accept confirm is a private `AlertDialog` in the section (not `showConfirmDialog`), because `showConfirmDialog` takes a plain message and this one shows the request text plus the public-league note.
- The request text uses the unknown-league text when the league name or the season is null (the sketch said the league name only). A league with a readable name and no season would otherwise read "(…) wants to add". The team is `profileName`, falling back to `teamName`.
- Snackbars `linkRequestAccepted` and `linkRequestDeclined` are new keys (EN and PL). A refused answer goes through `teamErrorMessage`. The item stays on a refusal, including `link_request_not_pending`, as the sketch says.
- The load error shows `appErrorMessage` with a Retry text button in the section's place; the section shows nothing while loading.
- The fake's `respond` and `revoke` remove a successful request from `requests` (the cleanup from review), so tests can assert server state. The cancel test in the teams tab tests still asserts the call and the snackbar only, and stays green.
- `supabase_team_link_service_test.dart` (542 lines) is split: the `incomingRequests` and `pendingForLeague` groups moved to `supabase_team_link_inbox_test.dart`, which has its own setUp and helpers. No test was dropped or changed.
- The null-dependency case has no widget test: the test helper always supplies a `FakeTeamLinkService` (`testAppDependencies` uses `?? FakeTeamLinkService()`), so a null `teamLinks` is only reachable by building `AppDependencies` directly. The code path is one `if` in `didChangeDependencies`.

Deviations made in the verifier fix (iteration 2, 2026-12-17; `lib/controllers/teams_controller.dart`, `lib/controllers/team_form_controller.dart`, `test/fakes/fake_team_service.dart`, `test/fakes/fake_team_link_service.dart`, `test/controllers/team_form_controller_test.dart`, `test/controllers/team_form_controller_refresh_test.dart` (new, split for the LOC gate), `test/controllers/teams_controller_test.dart`, `test/pages/league/team_dialog_from_tab_test.dart`):

- Finding: after a suggestion pick, the add refreshed the list before the link request, so the new entry showed neither the pending nor the linked badge until a reload, and cancelling right after the pick found no pending request (`linkRequestNotPending`).
- `TeamsController.refresh()` is a new public method: the quiet re-read of the list and the pending map (the same `_refresh` as after a mutation, no loading state, a failure goes to `refreshError` and is never thrown).
- `TeamFormController._requestLink` calls `_teams.refresh()` after `requestLink`, for Ok and Err alike. A plain add (no suggestion) makes no extra read.
- `FakeTeamLinkService` now follows the server: a pending `requestLink` adds a pending request to `requests`, an accepted one sets the entry's `teamProfileId` through the new optional `teams` field. Both fakes take an optional shared `CallRecorder`, so tests can assert call order across the two services. `FakeTeamService.update` keeps `teamProfileId`, and `linkProfile` is its helper for the accepted case.
- Tests: controller tests for the refresh after pending, linked-at-once, failed request, revoke right after the pick and a plain add; a widget test on the real Teams tab shows the pending and the linked badge without a reload. The `list` and `pendingForLeague` calls are checked after `requestLink`. Removing the refresh makes 6 of these tests fail.
- The league page also re-reads the standings after the save (revision bump), so the widget test checks the two calls right after `requestLink` and not the total count.

Known limit (verifier minor 2): the accept note shows only when `leagueIsPublic == true`; a manager who cannot read a private league gets a null embed and sees no note and the generic text (`linkRequestTextUnknownLeague`). Showing league name and season to such managers needs a backend change (an RPC or a policy), not part of S98.
