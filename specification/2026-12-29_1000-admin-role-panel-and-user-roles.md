# S143 Admin role, admin panel, user search and account roles

**Status:** Done | **Release:** v0.9.2 Admin panel | **ID:** S143

**Depends on:** `2026-12-28_1010-account-roles-schema-and-gates.md`, `2026-12-28_1020-account-roles-in-the-app.md`

## TLDR

Decision 0024: a new account role `platform_admin`, granted only in the SQL editor. An admin sees "Admin panel" in the user menu and opens `/admin`, a page with tabs. The Users tab searches the registered accounts by e-mail or name, shows one account (e-mail, name, confirmed, created, last sign-in, roles) and grants or revokes `organizer`, `team_owner` and `referee`. The Activity tab lists the admin audit log. The database checks the role in every admin RPC and writes the log.

## Goal

The platform owner manages account roles in the app instead of the SQL editor, and every change is logged.

## Non-goals

- Password reset link, name and e-mail change: S144.
- Granting `platform_admin` from the app (SQL only, decision 0024).
- Deleting or suspending accounts, a password reset request queue, editing scoped roles (league members, team managers).
- Pagination beyond "load more" (the first version lists at most 50 matches per page).

## Legacy behaviour reference

NEW (owner request 2026-12-29, decision 0024). Builds on S137 (`user_capabilities`, `admin_set_account_role`, `my_account_roles`) and S138 (`AccountRole`, `AccountRolesController`).

## Design notes

- **Enum.** `alter type user_capability add value 'platform_admin'` in its own migration (a new value cannot be used in the transaction that adds it).
- **Helper.** `public.is_platform_admin() returns boolean`, security definer, `search_path = ''`, stable: `has_capability(auth.uid(), 'platform_admin')`. Execute for `authenticated`.
- **Audit log.** Table `public.admin_audit_log`:
  - columns `id uuid pk default gen_random_uuid()`, `actor_id uuid not null references auth.users on delete set null` (nullable after a deleted actor), `action text not null`, `target_user_id uuid references auth.users on delete set null`, `details jsonb not null default '{}'`, `created_at timestamptz not null default now()`;
  - RLS on; select policy `is_platform_admin()`; no insert, update or delete grant for `anon` and `authenticated`;
  - written only by security definer functions through an internal `public.admin_log(p_action text, p_target uuid, p_details jsonb)` with no API execute;
  - index on `created_at desc`.
- **`admin_search_users(p_query text, p_limit int default 50, p_offset int default 0)`** returns `user_id, email, full_name, email_confirmed, created_at, last_sign_in_at, roles text[]`. Security definer, `search_path = ''`. Raises `not_admin` (42501) unless `is_platform_admin()`. Matches `p_query` (trimmed; empty lists everyone) case-insensitively against the e-mail and `profiles.full_name`, ordered by e-mail; `p_limit` capped at 100. Roles are the stored account roles of the user, sorted. Never returns password hashes, tokens or metadata beyond these columns. Execute for `authenticated`.
- **`admin_set_user_role(p_user_id uuid, p_role user_capability, p_on boolean) returns text`**, security definer, `search_path = ''`, execute for `authenticated`:
  - `not_admin` (42501) unless `is_platform_admin()`;
  - refuses `platform_admin` with `role_not_assignable` (P0001), so the panel cannot create admins;
  - `no_user` for an unknown id; otherwise the same effect as `admin_set_account_role` (insert with `source = 'granted'` or delete; revoking `referee` declines the open assignments through `decline_open_referee_assignments`), returning `granted`, `revoked` or `unchanged`;
  - the shared body moves into an internal function used by both `admin_set_account_role` (SQL-only, signature, grants and results unchanged) and `admin_set_user_role`, so the two cannot drift;
  - logs `role_granted` or `role_revoked` with `{"role": ...}`; `unchanged` is not logged.
- **`admin_audit_entries(p_limit int default 50, p_offset int default 0)`** returns `id, created_at, actor_email, action, target_email, details`, newest first; `not_admin` otherwise. Security definer, `search_path = ''`, execute for `authenticated`.
- **`my_account_roles()`** already returns every stored role, so it returns `platform_admin` without a change; the Dart `AccountRole` enum gains `platformAdmin` (`platform_admin`).
- **Route.** `/admin` (`Routes.admin`), signed-in only. The page waits for `AccountRolesController.loaded`; without `platformAdmin` it shows the existing not-found view (no hint that the page exists). The RPCs refuse anyway.
- **Page.** `AdminPage` with a `TabBar`: Users, Activity (S144 adds no tab). Users: a search field (debounced 300 ms), the result list (e-mail, name, role chips), "Load more" when a page is full; tapping a row opens the account details as a side panel on wide screens and a full-screen route-less sheet on narrow ones, with one switch per assignable role. A switch change asks for confirmation when it revokes `referee` (open assignments are declined). Activity: the log list with date, actor, action text, target and the role.
- **Menu.** "Admin panel" in the user menu, only with `platformAdmin`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_platform_admin_value.sql` | create | the enum value only |
| `supabase/migrations/<ts+1>_admin_panel.sql` | create | `is_platform_admin`, `admin_audit_log`, `admin_log`, the shared role function, `admin_set_account_role` (same contract), `admin_set_user_role`, `admin_search_users`, `admin_audit_entries` |
| `supabase/tests/admin_panel.test.sql` | create | pgTAP below |
| `lib/models/account_role.dart` | change | `platformAdmin` |
| `lib/models/admin_user.dart`, `lib/models/admin_audit_entry.dart` | create | models |
| `lib/services/admin_service.dart`, `lib/services/supabase/supabase_admin_service.dart` | create | `searchUsers`, `setUserRole`, `auditEntries` |
| `lib/services/error_mapper.dart`, `lib/domain/app_error.dart` | change | `not_admin` -> `Forbidden`; `role_not_assignable` -> `Conflict(ConflictKind.roleNotAssignable)` |
| `lib/controllers/admin_users_controller.dart`, `lib/controllers/admin_audit_controller.dart` | create | search with debounce and paging, details, role toggles with per-role busy state; log paging |
| `lib/pages/admin/admin_page.dart`, `lib/pages/admin/admin_users_tab.dart`, `lib/pages/admin/admin_user_details.dart`, `lib/pages/admin/admin_activity_tab.dart` | create | the page and tabs |
| `lib/router/routes.dart`, `lib/router/app_router.dart` | change | `/admin` |
| `lib/components/user_menu.dart` | change | "Admin panel" for `platformAdmin` |
| `lib/app_dependencies.dart`, `lib/app_bootstrap.dart` | change | wire `AdminService` |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/fakes/fake_admin_service.dart` | create | fake |
| `docs/rbac.md`, `agent_docs/supabase-rls-rbac.md`, `agent_docs/error-codes.md` | change | `platform_admin`, the admin RPCs, the new error keys |
| `hitl-todo.md` | change | grant `platform_admin` to the owner per hosted project |
| folder `CLAUDE.md` maps | change | new files |

## Service API

```dart
abstract class AdminService {
  Future<Result<List<AdminUser>>> searchUsers(String query, {int limit = 50, int offset = 0});
  Future<Result<RoleChange>> setUserRole(String userId, AccountRole role, {required bool on});
  Future<Result<List<AdminAuditEntry>>> auditEntries({int limit = 50, int offset = 0});
}
enum RoleChange { granted, revoked, unchanged }
```

## Controller API

```dart
class AdminUsersController extends ChangeNotifier with LoadableController {
  AdminUsersController(AdminService service);
  void setQuery(String query);            // debounced search, first page
  Future<void> loadMore();
  List<AdminUser> get users; bool get hasMore;
  AdminUser? get selected; void select(AdminUser? user);
  bool isBusy(AccountRole role);
  Future<Result<RoleChange>> setRole(AccountRole role, {required bool on}); // updates the row on success
}
class AdminAuditController extends ChangeNotifier with LoadableController {
  AdminAuditController(AdminService service);
  Future<void> load(); Future<void> loadMore();
  List<AdminAuditEntry> get entries; bool get hasMore;
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `adminPanel` | Admin panel | Panel administratora |
| `adminTabUsers` | Users | Użytkownicy |
| `adminTabActivity` | Activity | Aktywność |
| `adminSearchHint` | Search by e-mail or name | Szukaj po e-mailu lub imieniu i nazwisku |
| `adminNoUsers` | No accounts match. | Brak pasujących kont. |
| `adminLoadMore` | Load more | Pokaż więcej |
| `adminEmailConfirmed` | E-mail confirmed | E-mail potwierdzony |
| `adminEmailNotConfirmed` | E-mail not confirmed | E-mail niepotwierdzony |
| `adminCreatedAt` | Registered {date} | Zarejestrowano {date} |
| `adminLastSignIn` | Last sign-in {date} | Ostatnie logowanie {date} |
| `adminLastSignInNever` | Never signed in | Nigdy się nie zalogował(a) |
| `adminRoles` | Account roles | Role konta |
| `adminRoleOrganizer` | Organizer | Organizator |
| `adminRoleTeamOwner` | Team owner | Właściciel drużyny |
| `adminRoleReferee` | Referee | Sędzia |
| `adminRoleAdmin` | Administrator | Administrator |
| `adminRevokeRefereeConfirm` | Revoke the referee role? The user's open assignments will be declined. | Odebrać rolę sędziego? Otwarte przydziały użytkownika zostaną odrzucone. |
| `adminRoleGranted` | Role granted. | Rola nadana. |
| `adminRoleRevoked` | Role revoked. | Rola odebrana. |
| `adminNoActivity` | No admin activity yet. | Brak działań administratora. |
| `adminActionRoleGranted` | {actor} granted {role} to {target} | {actor} nadał(a) rolę {role} użytkownikowi {target} |
| `adminActionRoleRevoked` | {actor} revoked {role} from {target} | {actor} odebrał(a) rolę {role} użytkownikowi {target} |
| `roleNotAssignable` | This role can only be granted in the database. | Tę rolę można nadać tylko w bazie danych. |

## Acceptance criteria

- [x] Without `platform_admin`, `admin_search_users`, `admin_set_user_role` and `admin_audit_entries` raise `not_admin`, and `admin_audit_log` returns no rows (pgTAP).
- [x] An admin finds accounts by part of the e-mail or the name, case-insensitively, with the stored roles; the result never has more than 100 rows (pgTAP).
- [x] `admin_set_user_role` grants and revokes `organizer`, `team_owner` and `referee`, refuses `platform_admin` with `role_not_assignable`, answers `no_user`, declines open assignments when `referee` is revoked, and logs each grant and revoke (pgTAP).
- [x] `admin_set_account_role` keeps its results and grants (pgTAP, the S137 tests still pass).
- [x] Clients cannot insert, update or delete `admin_audit_log`, and `admin_log` has no API execute (pgTAP privileges).
- [x] The user menu shows "Admin panel" only with `platformAdmin`; `/admin` without it shows the not-found view (widget and router tests).
- [x] The Users tab searches with a debounce, pages with "Load more", and a role switch calls the service and updates the row; revoking `referee` asks first; a refusal keeps the switch and shows the message (controller and widget tests).
- [x] The Activity tab lists the log newest first with "Load more" (controller and widget tests).
- [x] Both ARB files carry the keys; `flutter gen-l10n` committed.

## Tests to write

- `supabase/tests/admin_panel.test.sql`
- `test/services/supabase/supabase_admin_service_test.dart`
- `test/services/error_mapper_test.dart` (extended)
- `test/controllers/admin_users_controller_test.dart`, `test/controllers/admin_audit_controller_test.dart`
- `test/pages/admin/admin_page_test.dart`, `test/pages/admin/admin_users_tab_test.dart`, `test/pages/admin/admin_activity_tab_test.dart`
- `test/components/user_menu_test.dart`, `test/router/app_router_test.dart` (extended)

## Open questions

1. Should the user list show accounts without a confirmed e-mail? Default: yes, marked "E-mail not confirmed".
2. Should the admin see the scoped roles (league memberships, managed teams) in the details? Default: no, account roles only; a later tab can add them.

## Done when

The standard checklist; on the test site the owner, after granting themself `platform_admin` in the SQL editor, opens the Admin panel, finds a test account, grants it `team_owner`, and sees the change in Activity; another account sees no menu entry and gets the not-found view at `/admin`.

## Backtrack

Deviations found while implementing (S143, iteration 1):

- **Shared function name.** The internal function of the design notes is `public.apply_account_role(p_uid uuid, p_role, p_on)` (grant or revoke by user id, no API execute). `admin_set_account_role` looks up the confirmed user by e-mail and calls it; `admin_set_user_role` checks the admin, refuses `platform_admin`, checks that the user exists and calls it.
- **`admin_audit_log.actor_id`** is nullable (`on delete set null`), as the design notes' remark about a deleted actor requires; the table text "not null" contradicted it.
- **`admin_set_user_role` also refuses revoking `platform_admin`** with `role_not_assignable` (the panel never changes that role in either direction). A null user id, role or switch raises `invalid_argument` (22023); an unknown id answers `no_user`.
- **S137 test updated.** `supabase/tests/account_roles.test.sql` asserted the enum range `{referee,organizer,team_owner}`; with the new value it reads `{referee,organizer,team_owner,platform_admin}`. Nothing else of the S137 tests changed.
- **Controller API additions.** `AdminUsersController` also has `load()` (the first read and the retry, no debounce), `loadingMore`, `loadMoreError`, `query`, and constructor parameters `debounce` (default 300 ms) and `pageSize` (default 50); `AdminAuditController` has `loadingMore`, `loadMoreError` and `pageSize`. A new search clears the selection. A page is "full" (so `hasMore`) when it holds `pageSize` rows.
- **Error mapping.** `error_mapper.dart` gets `mapAdminRpcError` (the service uses it); `not_admin` (42501) reaches `Forbidden` through the generic mapper. `no_user` is a returned value, mapped by the service to `NotFound`.
- **Router.** `/admin` is added to the protected paths of `auth_guard.dart` (signed in only). The not-found view comes from `AdminPage` itself once the roles are loaded, not from a router redirect.
- **Dependencies.** `AppDependencies.admin` is an optional `AdminService?` (like the other later services); `bootstrapApp` passes the Supabase one and the test helper passes `FakeAdminService`.
- **Page details.** `roleLabel` (in `admin_users_tab.dart`) names the roles for the whole panel; `statistician` (never stored, never returned by the search) reuses `teamRoleStatistician`. The referee revoke dialog uses `adminRoleReferee` as title and the existing `commonConfirm` and `commonCancel`. A held `platform_admin` shows as an "Administrator" line in the details, not as a switch.
- **Extra test file.** `test/pages/admin/admin_test_support.dart` (shared fixtures and `pumpAdminPage`) is not in the spec's test list.
- **Open questions** took their defaults: unconfirmed accounts are listed and marked; the details show account roles only.
- **Hidden system accounts (owner request, 2026-12-29).** `admin_search_users` never returns the system and archive accounts (`00000000-...-0001` and `-0002`); migration `20261229100200_admin_search_hide_system_users.sql` replaces the function with the same signature and grants. Criterion c10, pgTAP in `admin_panel.test.sql`.
- **Role change refuses them too (S144 iteration 2).** `admin_set_user_role` returns `no_user` for the system and archive ids; migration `20261229120000_admin_account_actions_hardening.sql` replaces the function (same signature and grants).
