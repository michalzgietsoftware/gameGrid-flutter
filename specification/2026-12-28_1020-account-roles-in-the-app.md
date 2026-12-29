# S138 Account roles in the app: service, state and buttons

**Status:** Done | **Release:** v0.9.1 Team editor polish and account roles | **ID:** S138

**Depends on:** `2026-12-28_1010-account-roles-schema-and-gates.md`, `2026-12-06_1415-referee-assignment-ui.md`, `2026-12-09_1335-my-teams-and-team-editor-ui.md`

## TLDR

The app reads the account roles of the signed-in user once (`my_account_roles`, S137) and keeps them in one `AccountRolesController`, refreshed on sign-in, sign-out and app resume. Buttons follow the roles: "Create league" needs `organizer`, "Create team" needs `team_owner`, "My refereeing" needs `referee`. The profile's "I am a referee" switch becomes a read-only status with a "withdraw" action, because only the platform owner grants the role now (decision 0023). The database stays the boundary; the UI only mirrors it.

## Goal

A user sees only the actions their account roles allow, and a refused action that slips through (stale state) shows a clear message.

## Non-goals

- The dashboard layout (S139).
- Any way to request or grant a role in the app.
- Scoped role checks (league owner/admin, team manager) stay where they are (`LeagueRules`, team controllers).

## Legacy behaviour reference

NEW (decision 0023). Changes S64 (profile referee switch), S19 (create league button), S97 (create team button), S106 (menu entry).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/account_role.dart` | create | `enum AccountRole { organizer, teamOwner, referee, statistician }` with `wire`, unknown values skipped |
| `lib/services/account_role_service.dart` | create | interface |
| `lib/services/supabase/supabase_account_role_service.dart` | create | `rpc('my_account_roles')` |
| `lib/controllers/account_roles_controller.dart` | create | the roles of the session user, `has(role)`, `refresh()` |
| `lib/app_dependencies.dart`, `lib/main.dart` (wiring) | change | inject the service and one controller for the app |
| `lib/services/error_mapper.dart`, `lib/domain/app_error.dart` | change | new `ConflictKind.accountRoleRequired`: `role_granted_by_admin` and an RLS refusal (42501) on a league or team insert map to it |
| `lib/pages/dashboard/dashboard_page.dart` | change | "Create league" only with `organizer` |
| `lib/pages/teams/my_teams_page.dart` | change | "Create team" only with `team_owner`; without it a short note instead |
| `lib/components/user_menu.dart` | change | "My refereeing" from the controller instead of its own `hasRefereeCapability` read |
| `lib/pages/profile/referee_section.dart`, `lib/controllers/referee_capability_controller.dart` | change | read-only status; "Withdraw referee role" with a confirmation when held; "Ask the administrator" text when not |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/fakes/fake_account_role_service.dart` | create | fake |
| tests listed below | create / change | |

## Service API

```dart
abstract interface class AccountRoleService {
  /// The account roles of the signed-in user (`my_account_roles`, S137); empty when none.
  Future<Result<Set<AccountRole>>> myRoles();
}
```

## Controller API

```dart
class AccountRolesController extends ChangeNotifier {
  AccountRolesController(AccountRoleService service, SessionController session);
  Set<AccountRole> get roles;            // empty while signed out or before the first read
  bool get loaded;                       // true after the first answer for this session
  bool has(AccountRole role);
  Future<void> refresh();                // on sign-in, on app resume, after a Conflict(accountRoleRequired)
}
```

A failed read keeps the previous set and `loaded` stays as it was; buttons stay hidden until the first successful read (safe default).

## l10n keys

| Key | EN | PL |
|---|---|---|
| `accountRoleRequired` | You do not have the role for this action. Ask the administrator. | Nie masz roli potrzebnej do tej akcji. Poproś administratora. |
| `myTeamsNoTeamOwnerRole` | Creating teams needs the team owner role. Ask the administrator. | Tworzenie drużyn wymaga roli właściciela drużyny. Poproś administratora. |
| `profileRefereeHeld` | You are a referee. | Jesteś sędzią. |
| `profileRefereeNotHeld` | You are not a referee. The administrator grants this role. | Nie jesteś sędzią. Tę rolę nadaje administrator. |
| `profileRefereeWithdraw` | Withdraw referee role | Zrezygnuj z roli sędziego |
| `profileRefereeWithdrawConfirm` | Withdraw the referee role? Your open assignments will be declined. Only the administrator can give it back. | Zrezygnować z roli sędziego? Twoje otwarte przydziały zostaną odrzucone. Przywrócić ją może tylko administrator. |

The switch keys of S64 that no longer appear are removed from both ARB files.

## Acceptance criteria

- [x] `AccountRolesController` reads the roles after sign-in, clears them on sign-out and reads again on resume (controller test with the fake service and session).
- [x] Without `organizer` the dashboard has no "Create league" button; with it the button is there (widget test).
- [x] Without `team_owner` "My teams" shows `myTeamsNoTeamOwnerRole` instead of "Create team"; with it the button follows the limit as before (widget test).
- [x] "My refereeing" in the user menu follows `referee` from the controller (widget test).
- [x] The profile shows the referee status, no switch; "Withdraw" calls `setRefereeCapability(false)` after the confirmation and refreshes the roles (widget and controller tests).
- [x] A league or team insert refused by RLS and `role_granted_by_admin` map to `Conflict(ConflictKind.accountRoleRequired)` and show `accountRoleRequired` (mapper test).
- [x] Both ARB files carry the keys; `flutter gen-l10n` committed.

## Tests to write

- `test/controllers/account_roles_controller_test.dart`
- `test/services/supabase/supabase_account_role_service_test.dart`
- `test/services/error_mapper_test.dart` (extended)
- `test/pages/dashboard/dashboard_page_test.dart` (extended)
- `test/pages/teams/my_teams_page_test.dart` (extended)
- `test/components/user_menu_test.dart` (extended)
- `test/pages/profile/referee_section_test.dart` (new; the S64 switch tests move here from the profile page test)

## Open questions

1. Who is "the administrator" for the user (an e-mail address or a contact page)? Default: the plain text above, no address, until the owner gives one.

## Done when

The standard checklist; on the test site an account without roles sees no "Create league" and no "Create team", and after the owner grants `team_owner` and the user reloads, "Create team" appears.

## Backtrack

Slice A (service, controller, mapper, wiring):

- Resume refresh needs a lifecycle hook, which the file list did not name. `ConnectivityFrame` (`lib/components/offline_banner.dart`) takes an optional `onResumed`, its existing lifecycle observer calls it on every resume, `GameGridApp` (`lib/app.dart`) passes it through, and `lib/main.dart` sets it to `accountRoles.refresh()`. The controller API is unchanged.
- `AppDependencies` holds the one `AccountRolesController` (`accountRoles`, required, slice B), not the service: pages read the controller, and the service is built in `bootstrapApp` and passed to the controller.
- The league insert refusal needs a call site outside the file list: `mapAccountRoleInsertError` (new in `lib/services/error_mapper.dart`) is used by `SupabaseLeagueService.create`, the insert gated by `leagues_insert` (S137). The team profile insert is not mapped there (see slice B).
- `role_granted_by_admin` is read in `mapMatchRefereeRpcError`, because `set_referee_capability` is mapped there (S64).
- Slice A adds the `accountRoleRequired` ARB key (needed by the exhaustive `ConflictKind` switch in `app_error_message.dart`).
- `test/components/offline_banner_test.dart` gets one extra test for `onResumed` (not in the test list).

Slice B (dashboard, my teams, user menu, referee section):

- Team profile insert and unconfirmed e-mail: `team_profiles_insert` also requires a confirmed e-mail (`current_user_email_confirmed()`, S92), and before S138 a refused team insert was a plain Forbidden with no message of its own. So `mapAccountRoleInsertError` is not used for the team profile insert: `SupabaseTeamProfileService.create` keeps `mapError` (Forbidden). `MyTeamsController` (new optional `accountRoles`) maps a Forbidden to `Conflict(accountRoleRequired)` only while the loaded roles lack `team_owner`, and reads the roles again. With the role held, Forbidden stays (the unconfirmed e-mail case keeps its previous mapping). Before the roles load, Forbidden stays too.
- The app no longer turns the referee role on. `MatchRefereeService.setRefereeCapability(bool)` and `hasRefereeCapability()` are replaced by `withdrawRefereeCapability()` (`set_referee_capability(false)`), since nothing else read the status through the service (the status now comes from the account roles). `SupabaseMatchRefereeService` loses its `currentUserId` parameter with the read it served.
- `RefereeCapabilityController` takes the `AccountRolesController` and is read-only (`held`, `loaded`, `withdraw()`); its `load` and `setEnabled` are gone. It forwards the roles' notifications, so the section rebuilds when the roles change.
- `AppDependencies.accountRoles` is required (was optional in slice A), so the pages read it without null handling. Test constructions of `AppDependencies` pass a signed-in controller: `signedInAccountRoles` in `test/helpers/test_dependencies.dart` (its own started session, so the app session and the router are not changed). The default test account holds organizer, team owner and referee.
- The user menu reads the referee role from the controller when the menu is built, so `matchReferees` is no longer read there.
- The dashboard hides "Create league" (app bar and empty-state action) unless the loaded roles hold `organizer`. The empty-state body text is unchanged (its layout is S139).
- The S64 switch key `profileIAmReferee` is removed from both ARB files; the slice B keys of the spec's table are added.
- A league create refused with `accountRoleRequired` reads the account roles again: `CreateLeagueController` takes the optional `accountRoles` (S138 controller API: refresh after the refusal), and the create dialog passes `Dependencies.accountRoles` down. Found by the verifier in iteration 2.
- No profile page test held the S64 switch, so `test/pages/profile/referee_section_test.dart` is a new file.
