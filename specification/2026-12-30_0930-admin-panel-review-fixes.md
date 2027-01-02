# S169 Admin panel review fixes: no e-mail change, audit log without personal data

**Status:** Done | **Release:** v0.9.3 Polish after the v0.9.2 test | **ID:** S169

**Depends on:** `2026-12-29_1010-admin-account-actions.md`, `2026-12-30_0920-visual-consistency.md`

## TLDR

The cold reviews of the v0.9.2 integration (change `v0-9-2-admin-panel`, PR #117, 2026-12-30) approved S143/S144 with minor findings. The most important one: `change_email` in the Edge Function `admin-account` sets any account's address with `email_confirm: true` and mails nobody, and `send_password_reset` then mails the reset link to the new address, so an admin can take over any account, another `platform_admin` included. Decision 0024 claims this is avoided. The owner decided on 2026-12-30: the e-mail change is removed for everyone ("Nie pozwalamy na zmianę adresu mailowego dla nikogo, żeby uniknąć ryzyka przejęcia konta"), and the audit log keeps only which field changed, not the values ("Tylko nazwa pola"). This spec also takes the smaller review findings.

## Goal

No admin action can move an account to an address the admin controls; the audit log holds no names or e-mail addresses; the review's code-quality and test gaps are closed.

## Non-goals

- A self-service e-mail change by the user (not requested; a later spec if needed).
- Account deletion by the admin (0024: own spec).
- The owner-level findings: the open S143/S144 by-hand checks (`hitl-todo.md:102-106`), the missing S144 tag, the PR #117 body. They stay with the owner; this spec only adds nothing that hides them.

## Legacy behaviour reference

NEW. Changes S144 (`supabase/functions/admin-account/`, `lib/pages/admin/`) and S143 (`admin_audit_log`, `admin_search_users`). Review reports: `/home/zgietmt/.herdr/worktrees/gameGrid-flutter/v0.9.2-integration/.ai/.tasks/v0-9-2-admin-panel/reviews/integration/` and `/home/zgietmt/Documents/Development/gameGrid-flutter/.ai/.tasks/v0-9-2-admin-panel/reviews/integration/` (both git-ignored work records, readable).

## Design notes

- **Decision record.** A new `docs/decisions/0025-no-admin-email-change.md` (owner, 2026-12-30, amends 0024): the admin cannot change a user's e-mail address, because together with the reset link it would let the admin take over the account; the audit log stores which field changed, not the old or new value. Index row in `docs/decisions/README.md`; 0024 gets an "Amended by 0025" line in its header and its Decision bullet on account actions loses the e-mail change.
- **Edge Function.** `admin-account` accepts only `send_password_reset`; `change_email` is refused like any unknown action (400, the existing code for an unknown action). `changeEmail`, `updateEmail`, `emailInUse` and the e-mail validation leave `account.ts` and `index.ts`; `endSessions` goes if nothing else uses it. The function comment names S169. This also removes the review's partial-failure finding (architect F3, change succeeded but answered 500).
- **Database.** A new migration:
  - drops `public.admin_email_in_use(text, uuid)` (S144 hardening) if nothing else calls it;
  - `admin_update_full_name` logs `full_name_changed` with `{"fields": ["full_name"]}` instead of the old and new name;
  - scrubs existing rows: `email_changed` and `full_name_changed` rows get `details = '{"fields": [...]}'` with the field name only;
  - recreates `admin_search_users` with `not public.is_system_user(u.id)` instead of the two literal ids (clean-code F3); the Edge Function's `SYSTEM_USERS` stays, with a comment pointing at `is_system_user` as the source of truth.
  - The table comment of `admin_audit_log` states the rule: details hold field names and flags, never personal values.
- **App.** The Change e-mail button, `showChangeEmailDialog`, `AdminAction.changeEmail`, `AdminService.changeEmail` and its Supabase implementation and fakes go; the l10n keys used only by it (`adminChangeEmail`, `adminChangeEmailNote`, `adminNewEmail`, `adminEmailChanged`, `adminEmailTaken` and any other key left unused, checked with a grep) leave both ARB files. The Activity tab shows `email_changed` rows that already exist with the field list.
- **Small fixes from the reviews.**
  - `AdminUsersController.loadMore` sends the query of the search it belongs to (store it with the generation), not the live `_query` (behaviour F1).
  - `_applyRole` reuses `_replace` (clean-code F1).
  - `admin_user_details.dart`: the remaining dialog -> snackbar actions share one helper, one spinner widget instead of two copies (`admin_account_dialogs.dart:187`), and the e-mail and name are shown once (clean-code F2, nit).
  - `admin_page.dart:84` does not force-unwrap the optional admin dependency.
  - `supabase/CLAUDE.md`: rows for `20261229100000_platform_admin_value.sql`, `20261229100100_admin_panel.sql`, `20261229100200_admin_search_hide_system_users.sql` and the new migration (repo-rules F1).
  - `lib/components/CLAUDE.md:11`: the missing separator before "S143: Admin panel".
- **Tests for surviving mutants.** Deno tests for `admin-account`: `Authorization: Bearer a b` -> 401 `invalid_token` (end anchor), `Bearera` -> 401 (`\s+` not `\s*`), an upper-case UUID target is accepted (`/i` flag), `change_email` -> 400.

## Files to create / change

| Path | Purpose |
|---|---|
| `docs/decisions/0025-no-admin-email-change.md` (new), `docs/decisions/README.md`, `docs/decisions/0024-platform-admin-panel.md` | owner decision, index, amendment line |
| `supabase/functions/admin-account/account.ts`, `index.ts`, `index.test.ts` | only the reset action; mutant tests |
| `supabase/migrations/<timestamp>_admin_review_fixes.sql` (new) | name log without values, scrub, `admin_search_users` via `is_system_user`, drop `admin_email_in_use` |
| `supabase/tests/` (the S143/S144 admin pgTAP files) | log details without values, scrub, system users hidden |
| `lib/services/admin_service.dart`, `lib/services/supabase/supabase_admin_service.dart` | no `changeEmail` |
| `lib/controllers/admin_users_controller.dart` | no `changeEmail`, `loadMore` query, `_applyRole` |
| `lib/pages/admin/admin_user_details.dart`, `admin_account_dialogs.dart`, `admin_page.dart` | no e-mail change, shared helper and spinner, no force unwrap |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb`, `lib/l10n/generated/` | unused keys removed |
| `test/fakes/fake_admin_service.dart`, `test/controllers/admin_users_controller_test.dart`, `test/pages/admin/admin_user_details_test.dart`, `test/services/supabase/supabase_admin_service_test.dart` | follow the removal; `loadMore` race test |
| `supabase/CLAUDE.md`, `lib/components/CLAUDE.md`, `agent_docs/` pages that mention the e-mail change | file map, separator, docs |

## Service API

Removed: `Future<Result<void>> changeEmail(String userId, String email)` on `AdminService`.

## Controller API

Removed: `AdminUsersController.changeEmail`, `AdminAction.changeEmail`.

## l10n keys

None added; the keys used only by the e-mail change are removed from both ARB files.

## Acceptance criteria

- [x] `admin-account` answers 400 to `change_email` and changes no account (Deno test); the admin details page has no Change e-mail action (widget test).
- [x] pgTAP: after `admin_update_full_name` the new log row's `details` is `{"fields": ["full_name"]}`; after the migration no `email_changed` or `full_name_changed` row holds a name or an e-mail address.
- [x] pgTAP: `admin_search_users` hides the system users through `is_system_user` (no literal ids left in the new function).
- [x] Deno: `Bearer a b`, `Bearera` -> 401 `invalid_token`; an upper-case UUID target is accepted.
- [x] Controller test: a `loadMore` page that belongs to an older search does not mix into the new list and is sent with its own query.
- [x] Decision 0025 exists and is indexed; 0024 says it is amended.
- [x] `supabase/CLAUDE.md` lists every admin migration; `scripts/audit_claude_md.sh`, `scripts/check_specs.sh`, `flutter analyze`, `flutter test`, `deno test supabase/functions/`, `supabase test db` pass.

## Tests to write

- `supabase/functions/admin-account/index.test.ts` (change_email refused, the three mutant cases)
- the S143/S144 pgTAP files under `supabase/tests/` (details without values, scrub, `is_system_user`)
- `test/controllers/admin_users_controller_test.dart` (`loadMore` race, `_applyRole`)
- `test/pages/admin/admin_user_details_test.dart` (no e-mail action, name shown once)

## Open questions

None (owner decisions of 2026-12-30).

## Done when

The standard checklist. The new migration reaches the hosted projects only through the `supabase-deploy` workflow (no `supabase db push` by an agent); the Edge Function deploy is an owner step in `hitl-todo.md`.

## Backtrack

- Extra files: `supabase/functions/admin-account/clients.ts` (the e-mail clients `updateEmailWith`, `emailInUseWith`, `endSessionsWith` went with the action), `lib/domain/app_error.dart` (`ConflictKind.emailTaken` and `sameEmail` removed), `lib/services/error_mapper.dart` (the `email_taken`, `same_email`, `invalid_email` keys of `mapAdminAccountFunctionError` removed), `lib/components/app_error_message.dart` (the two cases), `test/services/error_mapper_test.dart`, and the docs `supabase/functions/README.md`, `agent_docs/error-codes.md`, `lib/services/CLAUDE.md`, `lib/controllers/CLAUDE.md`, `lib/pages/CLAUDE.md`, `test/CLAUDE.md`, `supabase/tests/README.md`. Reason: the removal of `changeEmail` leaves them unused or breaks the exhaustive switch.
- Extra l10n key removed: `adminSameEmail` (used only by the removed conflict kind), besides the five of the spec.
- `admin_end_user_sessions` (DB function) stays: the spec asks to drop only `admin_email_in_use`; nothing calls it now, `supabase/CLAUDE.md` says so. A later spec may drop it.
- `AdminUser.withEmail` stays in the model (not listed in the spec); the fake no longer uses it.
- New public widget `AdminButtonSpinner` in `lib/pages/admin/admin_account_dialogs.dart` (the one spinner of the dialog button and the reset button).
- Name and e-mail shown once: the header keeps the e-mail, the Account block keeps the name with its edit action (the duplicate name line of the header and the e-mail row of the Account block are gone).
- `admin_page.dart`: without the admin service the panel shows `NotFoundPage` (nullable controllers), instead of a force unwrap.
- pgTAP: the scrub section runs the same two `update` statements as the migration on freshly inserted legacy rows (the migration has already run when the test starts); "no literal ids" is checked in `admin_panel.test.sql` with `pg_get_functiondef` of `admin_search_users`. The Activity tab line of an `email_changed` row has no field list (it never showed values); no code change was needed.
- Deno: the `Bearer a b` and `Bearera` cases need no code change (the existing anchors hold); the tests pin them.
- Review fix (iteration 1): the trim of `admin_update_full_name` in `20261230110000_admin_review_fixes.sql` names U+00A0 with an `E'...\\u00a0...'` escape again (the literal character had been lost); one pgTAP row in `admin_account_actions.test.sql` (plan 49) pins it through `pg_get_functiondef`. Extra file `docs/rbac.md`: it no longer says the admin changes the e-mail.
