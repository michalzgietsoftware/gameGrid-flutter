# S144 Admin account actions: password reset link, name and e-mail change

**Status:** Done | **Release:** v0.9.2 Admin panel | **ID:** S144

**Depends on:** `2026-12-29_1000-admin-role-panel-and-user-roles.md`, `2026-12-17_1000-smyle-account-web-flows.md`

## TLDR

Decision 0024: in the account details of the admin panel (S143) the admin can send the user a password reset link, change the user's full name and change the user's e-mail address. The admin never sets or sees a password. The name change is an RPC; the reset link and the e-mail change run in a new Edge Function `admin-account`, which checks `platform_admin` for the caller before it uses the service-role key on the server. Every action is written to the admin audit log.

## Goal

The owner helps a user who forgot their password or needs a corrected name or e-mail, without the Supabase dashboard.

## Non-goals

- Setting a password for a user, or any view of a password.
- A queue of password reset requests from users (owner decision 2026-12-29: the admin sends the link).
- Deleting, suspending or impersonating an account; changing an admin's own `platform_admin`.
- Custom e-mail templates: the reset mail is the Supabase Auth recovery mail the app already uses (S15).

## Legacy behaviour reference

NEW (owner request 2026-12-29, decision 0024). Reuses the recovery flow of S15 (`/update-password`), the Edge Function layout of S134 (`delete-account`: `index.ts`, `clients.ts`, `cors.ts`, a pure handler with Deno tests).

## Design notes

- **Name.** `admin_update_full_name(p_user_id uuid, p_full_name text) returns void`, security definer, `search_path = ''`, execute for `authenticated`: `not_admin` (42501) unless `is_platform_admin()`; `no_user`; the name is trimmed, 1 to 100 characters (`full_name_required`, `full_name_too_long`, P0001); updates `profiles.full_name`, `updated_at` and `updated_by`; logs `full_name_changed` with `{"from": ..., "to": ...}`.
- **Edge Function `admin-account`** (new, `verify_jwt` on), `POST {"action": "send_password_reset" | "change_email", "user_id": uuid, "email"?: string}` with the caller's access token:
  1. verifies the caller with Supabase Auth (`missing_token`, `invalid_token`, 401);
  2. calls `is_platform_admin()` with the caller's token (anon key client); `not_admin` (403) otherwise;
  3. reads the target with the service-role client (`auth.admin.getUserById`); `no_user` (404);
  4. `send_password_reset`: `auth.resetPasswordForEmail(target.email, { redirectTo: SITE_URL + "/update-password" })` (the S15 redirect, already on the allow-list); `no_email` (409) for an account without an e-mail;
  5. `change_email`: the new address is trimmed and lower-cased and must look like an e-mail (`invalid_email`, 400) and differ from the current one (`same_email`, 409); `auth.admin.updateUserById(id, { email, email_confirm: true })`; an address in use answers `email_taken` (409); then `auth.admin.signOut(id, "global")` ends the user's sessions so the next sign-in uses the new address;
  6. writes the log through `admin_log` with the service-role client: `password_reset_sent` (`{}`), `email_changed` (`{"from": ..., "to": ...}`);
  7. answers 204; 405 for another method, 400 `invalid_body`, 429 `rate_limited` (10 actions per admin per minute, through a small counter like `note_account_deletion_attempt`), 500 `internal` / `not_configured`. Logs carry outcome codes only, never e-mail addresses.
  `admin_log` gets execute for `service_role` only (S143 keeps it from `anon` and `authenticated`).
- **CORS** as in S134 (`SITE_URL`, `CORS_ALLOWED_ORIGINS`).
- **App.** `AdminService` gains `sendPasswordReset(userId)`, `changeEmail(userId, email)` (Edge Function through `functions.invoke`) and `updateFullName(userId, name)` (RPC). The account details (S143) get an "Account" block: the name with an edit action (a dialog with validation), the e-mail with a change action (a dialog: new e-mail, a confirmation that the user is signed out everywhere), and "Send password reset link" with a confirmation. Each action has its own busy state; success shows a snackbar and refreshes the row; the log tab shows the entries.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_admin_account_actions.sql` | create | `admin_update_full_name`, the rate counter, `admin_log` execute for `service_role` |
| `supabase/tests/admin_account_actions.test.sql` | create | pgTAP |
| `supabase/functions/admin-account/index.ts`, `account.ts`, `clients.ts`, `cors.ts`, `index.test.ts` | create | the function, a pure handler with injected clients, Deno tests |
| `supabase/config.toml` | change | `[functions.admin-account]` with `verify_jwt = true` |
| `supabase/functions/README.md` | change | the new function |
| `lib/services/admin_service.dart`, `lib/services/supabase/supabase_admin_service.dart` | change | the three methods |
| `lib/services/error_mapper.dart`, `lib/domain/app_error.dart` | change | `email_taken`, `same_email`, `invalid_email`, `no_email`, `full_name_*` mapped (Conflict or Validation) |
| `lib/controllers/admin_users_controller.dart` | change | `sendPasswordReset`, `changeEmail`, `updateFullName` with per-action busy state |
| `lib/pages/admin/admin_user_details.dart`, `lib/pages/admin/admin_account_dialogs.dart` | change / create | the Account block and the two dialogs |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/fakes/fake_admin_service.dart` | change | fake |
| `agent_docs/error-codes.md`, `docs/rbac.md` | change | the function's answers, the admin actions |
| `hitl-todo.md` | change | deploy `admin-account` per hosted project; the reset mail needs Auth mail (built-in mailer limits until SMTP, S104) |
| folder `CLAUDE.md` maps | change | new files |

## Service API

```dart
Future<Result<void>> sendPasswordReset(String userId);
Future<Result<void>> changeEmail(String userId, String email);
Future<Result<void>> updateFullName(String userId, String fullName);
```

## Controller API

`AdminUsersController.sendPasswordReset()`, `changeEmail(String email)`, `updateFullName(String name)` act on `selected`, each `Future<Result<void>>`, with `isActionBusy(AdminAction action)`.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `adminAccount` | Account | Konto |
| `adminFullName` | Full name | Imię i nazwisko |
| `adminEditFullName` | Change name | Zmień imię i nazwisko |
| `adminChangeEmail` | Change e-mail | Zmień e-mail |
| `adminNewEmail` | New e-mail address | Nowy adres e-mail |
| `adminChangeEmailNote` | The user is signed out on every device and signs in with the new address. | Użytkownik zostanie wylogowany na wszystkich urządzeniach i zaloguje się nowym adresem. |
| `adminSendReset` | Send password reset link | Wyślij link do zmiany hasła |
| `adminSendResetConfirm` | Send a password reset link to {email}? | Wysłać link do zmiany hasła na adres {email}? |
| `adminResetSent` | Reset link sent. | Link wysłany. |
| `adminEmailChanged` | E-mail changed. | E-mail zmieniony. |
| `adminFullNameChanged` | Name changed. | Imię i nazwisko zmienione. |
| `adminEmailTaken` | This e-mail address is already used by another account. | Ten adres e-mail ma już inne konto. |
| `adminSameEmail` | This is the current address. | To jest obecny adres. |
| `adminActionPasswordResetSent` | {actor} sent a password reset link to {target} | {actor} wysłał(a) link do zmiany hasła użytkownikowi {target} |
| `adminActionEmailChanged` | {actor} changed the e-mail of {target} | {actor} zmienił(a) e-mail użytkownika {target} |
| `adminActionFullNameChanged` | {actor} changed the name of {target} | {actor} zmienił(a) imię i nazwisko użytkownika {target} |

Existing validation keys are reused for a required or too long name and an invalid e-mail.

## Acceptance criteria

- [x] `admin_update_full_name` refuses a non-admin with `not_admin`, validates the name, updates the profile and logs the change (pgTAP).
- [x] `admin_log` is executable by `service_role` only (pgTAP privileges).
- [x] The Edge Function refuses a missing or invalid token (401) and a non-admin (403) before any service-role call, answers `no_user`, `invalid_email`, `same_email`, `email_taken`, `no_email`, `rate_limited`, sends the reset with the S15 redirect, changes the e-mail with `email_confirm` and a global sign-out, and logs both actions without e-mail addresses in its own logs (Deno tests with fake clients).
- [x] The account details show the Account block; each action asks first, shows its busy state, refreshes the row on success and keeps the dialog open with the message on a refusal (controller and widget tests).
- [x] The Activity tab shows the three new actions with their texts (widget test).
- [x] Both ARB files carry the keys; `flutter gen-l10n` committed.

## Tests to write

- `supabase/tests/admin_account_actions.test.sql`
- `supabase/functions/admin-account/index.test.ts`
- `test/services/supabase/supabase_admin_service_test.dart` (extended)
- `test/controllers/admin_users_controller_test.dart` (extended)
- `test/pages/admin/admin_user_details_test.dart`, `test/pages/admin/admin_activity_tab_test.dart` (extended)

## Open questions

1. Should the e-mail change ask the new address to confirm (a confirmation mail) instead of `email_confirm: true`? Default: no, the admin's change is trusted and confirmed at once, and the user is signed out everywhere; it needs no mail, which matters while there is no SMTP.
2. May the admin change their own e-mail here? Default: yes, like any account; their own sessions end too.

## Done when

The standard checklist; on the test site the owner sends a reset link to a test account and the mail arrives (within the built-in mailer limits), changes a test account's name and e-mail, the test user signs in with the new address, and Activity lists the three actions.

## Backtrack

Recorded by the S144 implementation (iteration 1).

- **`admin_log` signature.** The spec grants `admin_log(text, uuid, jsonb)` to `service_role`, but the function takes the actor from `auth.uid()`, which is null for the service role, so the Edge Function could not name the admin. The migration `20261229110000_admin_account_actions.sql` drops the 3-argument form and creates `admin_log(p_action, p_target, p_details, p_actor uuid default null)` (actor = `p_actor`, else `auth.uid()`), executable by `service_role` only. The S143 pgTAP privilege test (`admin_panel.test.sql`) now names the 4-argument form and checks `anon` and `authenticated` only; the S144 pgTAP test checks `service_role`.
- **Migration and test file names.** `20261229110000_admin_account_actions.sql` and `supabase/tests/admin_account_actions.test.sql`, as listed. The migration also holds the extra functions below.
- **Global sign-out.** The spec says `auth.admin.signOut(id, "global")`; supabase-js and the Auth API sign out by the user's own access token, which the function does not hold. The function calls the new service-role RPC `admin_end_user_sessions(user)`, which deletes the user's `auth.sessions` rows (refresh tokens follow by cascade). An access token already issued stays valid until it expires, as with the Auth sign-out.
- **Reset redirect.** The spec names `SITE_URL + "/update-password"`; the S15 redirect that the Auth allow-list holds (`docs/auth-redirect-urls.md`) and that the app's own reset mail uses is `<SITE_URL>/auth/callback`, which opens the recovery flow. The function uses that. `SITE_URL` is therefore also required config (without it: 500 `not_configured`).
- **Order of the last steps of `change_email`.** After the address is changed the function ends the sessions and writes the log even when the sign-out fails, then answers 500; a failed log write also answers 500 `internal`. This keeps the audit trail for a change that happened.
- **Rate limit placement.** The limit is counted after the caller is a verified admin and the body is valid, and before the target is read (10 per admin per minute, table `admin_action_attempts`, `note_admin_action_attempt`).
- **Errors in the app.** New `ConflictKind.emailTaken` and `ConflictKind.sameEmail` (texts `adminEmailTaken`, `adminSameEmail`); `no_email` is `Conflict(businessRuleViolation)` (generic text, the spec lists no key for it); the 429 of the function is `Conflict(rateLimited)`. `mapAdminAccountFunctionError` in `error_mapper.dart` maps the function; `mapAdminRpcError` also maps `full_name_required` and `full_name_too_long` to `Validation({'fullName': ...})`.
- **Extra files and types.** `AdminAction` enum in `admin_users_controller.dart`; `AdminUser.withFullName` and `withEmail`; `test/pages/admin/admin_user_details_test.dart` is new (the spec lists it as "extended").

Recorded by the S144 implementation (iteration 2, review findings; the owner accepted the deviations above on 2026-12-29).

- **Plain fetch.** `supabase/functions/admin-account/clients.ts` calls Auth and PostgREST over plain `fetch`, not supabase-js: `auth.admin.getUserById` is `GET /auth/v1/admin/users/<id>`, `auth.resetPasswordForEmail` is `POST /auth/v1/recover?redirect_to=`, `auth.admin.updateUserById` is `PUT /auth/v1/admin/users/<id>`, `auth.getUser` is `GET /auth/v1/user`, and the RPCs are `POST /rest/v1/rpc/<name>`. Same reason as `delete-account` (S134): no supabase-js import, so the Deno tests need no network.
- **Extra files changed.** `lib/components/app_error_message.dart` (texts of the two new conflict kinds and `noEmail`), `lib/pages/admin/admin_activity_tab.dart` (the three new actions), `lib/models/admin_audit_entry.dart` (comment), `agent_docs/supabase-rls-rbac.md`, `agent_docs/error-codes.md`, `docs/rbac.md`, `test/services/error_mapper_test.dart`, `supabase/tests/admin_panel.test.sql` (4-argument `admin_log`), `supabase/tests/README.md`, `supabase/functions/README.md`, `supabase/config.toml`, and the folder `CLAUDE.md` maps plus the root `CLAUDE.md` deno line.
- **Second migration.** `20261229120000_admin_account_actions_hardening.sql` (the first one is applied locally; a new file, as the migration rule says): `is_system_user(uuid)`, a new body of `admin_update_full_name` and of `admin_set_user_role` (S143), and `admin_email_in_use(email, except)`. pgTAP rows are in `admin_account_actions.test.sql` (section 7).
- **An address in use (behaviour F1).** The local Auth answers a duplicate on `PUT /admin/users/<id>` with 500 `unexpected_failure` (unique constraint), not 422 `email_exists`. `change_email` therefore asks the service-role RPC `admin_email_in_use` first and answers 409 `email_taken`; the 409 and the 422 `email_exists` answers of Auth stay mapped too (other Auth versions). A race between the check and the update still ends in 500 `internal`.
- **Invalid address from Auth (behaviour F5).** A 400, or a 422 other than `email_exists`, of the Auth update is `invalid_email` (400), for example `x@b-.com`, which the shared e-mail rule lets through. The free-text heuristic on the Auth message was dropped.
- **System and archive accounts (behaviour F8).** `admin_update_full_name`, the function (both actions, answered `no_user` without reading the account) and the S143 `admin_set_user_role` (returns `no_user`) refuse the ids `00000000-...-0001` and `-0002`, as the search hides them.
- **Name trimming (behaviour F7).** `admin_update_full_name` trims every leading and trailing white space (`[[:space:]]` and U+00A0), not only U+0020, and reads the profile once (no separate `auth.users` probe; the order not_admin, no_user, name is kept).
- **`no_email` text (behaviour F10).** New `ConflictKind.noEmail` with the text `adminNoEmail` (EN and PL), instead of the generic conflict text.
- **Dead branch removed.** `SupabaseAdminService._invoke` no longer checks the status of a successful answer: `functions.invoke` throws a `FunctionException` for every non-2xx answer.

