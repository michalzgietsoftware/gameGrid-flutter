# Parity checklist

Living checklist for the migration contract. Every id of [`legacy/behaviour-inventory.md`](legacy/behaviour-inventory.md) appears exactly once in the table below. Spec files are named by S-number and file name under `specification/`; test files are paths from the repository root.

State of `dev` when written (2026-12-09). Checked by `scripts/check_parity.sh`: every id present once, no unknown id, status values valid, every test path exists, `deviation` rows carry a link.

## Legend

- **done**: the covering spec is `Done` in its file and a test file for the behaviour exists (path checked by `scripts/check_parity.sh`).
- **partial**: implemented, but the covering spec is not `Done` yet, or a cutover or device check is still pending.
- **deviation**: the Flutter behaviour differs from the legacy app on purpose. The notes link an owner decision (`docs/decisions/NNNN-*.md`), a spec Backtrack, or a Q-id.
- **deferred**: postponed to a later release or to the Backlog; the notes name the spec or roadmap item.
- **unverified**: needs an owner or manual check (for example a sign-in on the production build). No automated test can prove it.

## Summary

| Status | Count |
|---|---|
| done | 37 |
| partial | 9 |
| deviation | 19 |
| deferred | 2 |
| unverified | 6 |
| **Total inventory ids** | **73** |

`scripts/check_parity.sh` checks the id total and the status values; the per-status split is a snapshot at the date above.

## Checklist

| inventory id | covered by spec | test file | status | notes |
|---|---|---|---|---|
| SCR-LANDING | S17 `2026-12-06_1020-landing-and-top-bar-user-menu.md` | `test/pages/landing_page_test.dart` | done | Hero, Get Started and Sign In CTAs. |
| SCR-TOPBAR | S17 `2026-12-06_1020-landing-and-top-bar-user-menu.md`; S51 `2026-12-06_1310-responsive-accessibility-polish.md` (extra layout work) | `test/components/app_top_bar_test.dart`, `test/components/user_menu_test.dart` | done | Sign In and Sign Up when signed out; user menu with Profile and Logout when signed in. |
| SCR-LOGIN | S12 `2026-12-06_0955-login-screen.md` | `test/pages/auth/login_page_test.dart`, `test/controllers/login_controller_test.dart` | deviation | No minimum password length on login (Q-10). Decision `docs/decisions/0005-auth-login-and-redirects.md`. Sign-in with a real legacy account is API-AUTH-LOGIN (unverified). |
| SCR-REGISTER | S13 `2026-12-06_1000-register-screen.md` | `test/pages/auth/register_page_test.dart`, `test/controllers/register_controller_test.dart` | unverified | Duplicate-email message depends on Supabase behaviour (open question of S10 and S13: check against the live project, see Open questions). |
| SCR-RESET | S14 `2026-12-06_1005-reset-password-request-screen.md` | `test/controllers/reset_password_controller_test.dart`, `test/pages/auth/reset_password_page_test.dart` | done | Reset request by email. |
| SCR-UPDATE-PW | S15 `2026-12-06_1010-update-password-screen-and-auth-deeplinks.md` | `test/pages/auth/update_password_page_test.dart`, `test/controllers/update_password_controller_test.dart` | deviation | After success the user stays signed in and goes to `/dashboard` (legacy: auto-redirect to `/login`). Owner confirmed 2026-12-07 (S15 Open questions). |
| SCR-AUTH-CALLBACK | S15 `2026-12-06_1010-update-password-screen-and-auth-deeplinks.md` | `test/pages/auth/auth_callback_page_test.dart`, `test/controllers/auth_callback_controller_test.dart`, `test/services/supabase_auth_redirect_test.dart` | partial | Web callback and redirect targets are tested. Device deep-link check and acceptance of the redirect URLs by the hosted project are S53 items (S15 "still to check"). |
| SCR-PROFILE | S16 `2026-12-06_1015-profile-screen-and-change-password.md` | `test/pages/profile/profile_page_test.dart`, `test/controllers/change_password_controller_test.dart` | deviation | Change password signs out and redirects to `/login` at once, with no 3 s wait and no "Redirect now" action. Owner accepted 2026-12-07 (S16 Backtrack 1, `specification/2026-12-06_1015-profile-screen-and-change-password.md`). |
| SCR-DASHBOARD | S19 `2026-12-06_1030-dashboard-league-list-by-status.md`; S20, S23, S87 (see those rows) | `test/pages/dashboard/dashboard_page_test.dart`, `test/controllers/dashboard_controller_test.dart`, `test/pages/dashboard/league_card_actions_test.dart` | deviation | Status grouping and badges always on. Legacy production had `league.lifecycle` off (flat grid). Decision `docs/decisions/0003-feature-flags-default-on.md`. Archived leagues are not listed, as in legacy (Backlog: archived view and restore). |
| DLG-CREATE-LEAGUE | S20 `2026-12-06_1035-create-league-form.md`; S87 `2026-12-08_1100-league-visibility-toggle.md` | `test/pages/dashboard/create_league_dialog_test.dart`, `test/controllers/create_league_controller_test.dart`, `test/controllers/league_visibility_controller_test.dart` | done | Start date 18:00 local, past days blocked, Public League checkbox. Visibility toggle after creation is S87 (extra). |
| DLG-DELETE-LEAGUE | S23 `2026-12-06_1050-archive-and-delete-league.md` | `test/controllers/league_actions_controller_test.dart`, `test/pages/dashboard/league_card_actions_test.dart` | done | Delete only in PLANNED. |
| DLG-ARCHIVE-LEAGUE | S23 `2026-12-06_1050-archive-and-delete-league.md` | `test/controllers/league_actions_controller_test.dart`, `test/pages/dashboard/league_card_actions_test.dart` | done | Archive only in STARTED and FINISHED. No UI to list or restore archived leagues (same as legacy). |
| SCR-LEAGUE | S21 `2026-12-06_1040-league-detail-shell-and-tabs.md`; S18, S22 | `test/pages/league/league_detail_page_test.dart`, `test/controllers/league_detail_controller_test.dart`, `test/pages/league/league_header_visibility_test.dart` | deviation | Status badge and start and finished dates always shown (legacy production: flag off). Decision `docs/decisions/0003-feature-flags-default-on.md`. |
| TAB-TEAMS | S26 `2026-12-06_1105-team-list-tab.md`; S27, S28, S32 | `test/pages/league/teams_tab_test.dart`, `test/controllers/teams_controller_test.dart`, `test/pages/league/teams_tab_schedule_button_test.dart` | deviation | Frozen states (add, edit, delete, generate) apply in every environment. Legacy production allowed team edits in any status. Decision `docs/decisions/0003-feature-flags-default-on.md`. |
| DLG-ADD-TEAM | S27 `2026-12-06_1110-team-create-edit-dialogs.md` | `test/pages/league/team_dialog_test.dart`, `test/controllers/team_form_controller_test.dart`, `test/pages/league/team_dialog_states_test.dart` | done | Name required, max 100, logo URL optional. No image upload in legacy; upload is deferred (S29). Duplicate name shows the field error. |
| DLG-EDIT-TEAM | S27 `2026-12-06_1110-team-create-edit-dialogs.md` | `test/pages/league/team_dialog_test.dart`, `test/controllers/team_form_controller_test.dart`, `test/pages/league/team_dialog_states_test.dart` | done | Same dialog as DLG-ADD-TEAM in edit mode. |
| DLG-DELETE-TEAM | S28 `2026-12-06_1115-team-delete-anonymize.md` | `test/pages/league/delete_team_dialog_test.dart`, `test/controllers/teams_controller_delete_test.dart` | deviation | Hard delete instead of anonymising (rename). Owner decision 2026-12-08, recorded in S28 Backtrack. A team that has matches cannot be deleted (FK). |
| TAB-SCHEDULE | S33 `2026-12-06_1140-match-model-and-schedule-list.md`; S36 (row tap) | `test/pages/league/schedule_tab_test.dart`, `test/pages/league/match_row_test.dart`, `test/controllers/schedule_list_controller_test.dart` | deviation | Date-range filters, rows, legend and empty states as legacy. The arrow to the match page is shown in every environment (legacy production: `match.detailPages` off). Decision `docs/decisions/0003-feature-flags-default-on.md`. |
| DLG-ADD-RESULT | S36 `2026-12-06_1155-set-by-set-result-dialog.md`; S35 `2026-12-06_1150-match-result-service.md`; S70 `2026-12-06_1147-match-result-audit-log.md` | `test/pages/league/add_result_dialog_test.dart`, `test/controllers/set_entry_controller_test.dart`, `test/domain/scoring/autofill_test.dart` | done | Five set rows, autofill, lock after three sets. Overwrite allowed and every overwrite logged (Q-05, decision `docs/decisions/0002-results-overwrite-policy.md`). Score-only entry (S37) is an extra, not parity. |
| TAB-STANDINGS | S40 `2026-12-06_1215-standings-table-ui.md`; S39, S41 | `test/pages/league/standings_tab_test.dart`, `test/controllers/standings_controller_test.dart`, `test/components/standings_table_test.dart` | done | Table, states and refresh after results (revision-based, S41). Equality with the SQL view is checked under API-STANDINGS. |
| SCR-MATCH | S43 `2026-12-06_1230-public-match-page.md`; S42 `2026-12-06_1225-public-match-service-and-anon-access.md`; S44 `2026-12-06_1235-match-qr-code.md`; S88 `2026-12-08_1110-two-match-qr-codes.md` | `test/pages/match/match_page_test.dart`, `test/pages/match/match_page_qr_test.dart`, `test/controllers/match_detail_controller_test.dart`, `test/domain/match_qr_payload_test.dart` | deviation | Owner-only QR codes as legacy. The referee code is now the v2 URL (decision `docs/decisions/0015-referee-qr-v2-link-and-claim-token.md`, Q-S86-3), not the legacy JSON. The spectator code is owner-only, as in S88 and the code (decision 0015 text aligned with S88 on 2026-12-09). Private league gives 404 for non-owners. |
| SCR-POLICY | S67 `2026-12-06_1245a-static-policy-pages.md`; S47 `2026-12-06_1250-public-hosting-and-seo-decision.md` | `test/web/policy_pages_test.dart`, `test/pages/policy/policy_redirect_page_test.dart` | partial | Static EN and PL pages with tests. The URLs on the production host are checked at cutover (S53, Draft). |
| RULE-STR | S20 `2026-12-06_1035-create-league-form.md`; S27 `2026-12-06_1110-team-create-edit-dialogs.md` | `test/domain/league_validators_test.dart`, `test/domain/team_validators_test.dart` | done | Required after trim, max 100. |
| RULE-PW | S12 `2026-12-06_0955-login-screen.md`; S13, S15, S16 | `test/domain/validators/auth_validators_test.dart` | deviation | Minimum 8 on register, reset, update and change; none on login. Decision `docs/decisions/0005-auth-login-and-redirects.md`. |
| RULE-EMAIL | S12 `2026-12-06_0955-login-screen.md`; S13 `2026-12-06_1000-register-screen.md`; S14 `2026-12-06_1005-reset-password-request-screen.md` | `test/domain/validators/auth_validators_test.dart` | done | Email format on login, register and reset. |
| RULE-LOGO | S27 `2026-12-06_1110-team-create-edit-dialogs.md` | `test/domain/team_validators_test.dart` | done | Absolute http or https URL, or empty (stored as null). |
| RULE-START | S20 `2026-12-06_1035-create-league-form.md` | `test/domain/league_validators_test.dart` | done | Not before today. Device local midnight; legacy used server-local midnight (same in practice). |
| RULE-SCORE | S34 `2026-12-06_1145-volleyball-score-validation-domain.md` | `test/domain/scoring/match_validation_test.dart` | done | Exactly the six legal final scores, in display order. |
| RULE-SETS | S34 `2026-12-06_1145-volleyball-score-validation-domain.md`; S36 | `test/domain/scoring/set_rules_test.dart`, `test/domain/scoring/match_validation_test.dart`, `test/domain/scoring/set_draft_test.dart`, `supabase/tests/rls_matches.test.sql` | done | Per-set rules in Dart. The DB trigger rejects invalid set_scores (pgTAP in `rls_matches.test.sql`). |
| RULE-POINTS | S38 `2026-12-06_1205-standings-domain-calc-and-sort.md` | `test/domain/scoring/match_points_test.dart`, `test/domain/standings/compute_standings_test.dart` | done | 3, 2, 1, 0 points as legacy. |
| RULE-SORT | S38 `2026-12-06_1205-standings-domain-calc-and-sort.md` | `test/domain/standings/sort_standings_test.dart` | unverified | Name tie-break uses case-insensitive code-unit comparison, not `localeCompare` (Q-13; decided in S38 Open questions). Deviation from legacy; no owner decision record yet. Owner confirmation pending (`hitl-todo.md`, `docs/cutover-signoff.md` section 2). |
| RULE-LIFECYCLE | S22 `2026-12-06_1045-league-lifecycle-rules-domain.md`; S71 `2026-12-06_1146-lifecycle-trigger-edge-cases.md` | `test/domain/league_rules_status_test.dart`, `test/domain/league_rules_test.dart`, `supabase/tests/lifecycle.test.sql` | deviation | Rules as legacy, with the UI gates always on (decision `docs/decisions/0003-feature-flags-default-on.md`). The daily cron and the `transition-league-status` function are backend and unchanged. |
| RULE-SCHEDULE | S30 `2026-12-06_1125-schedule-generator-domain.md` | `test/domain/schedule/round_robin_test.dart`, `test/domain/schedule/schedule_30_teams_test.dart` | done | Circle method, home and away swap in the second leg; 4 teams give 12 matches, 6 give 30. |
| RULE-DATES | S83 `2026-12-08_0900-schedule-window-dates-domain.md`; S30 (base) | `test/domain/schedule/schedule_dates_test.dart`, `test/domain/schedule/schedule_window_test.dart` | deviation | One match per week kept (Q-04). Dates are device-local 18:00 (and the chosen slot), not UTC 18:00. S83 Backtrack, owner decision 2026-12-08. |
| API-AUTH-LOGIN | S10 `2026-12-06_0945-auth-service-and-session-controller.md`; S12 | `test/services/supabase_auth_service_test.dart`, `test/controllers/login_controller_test.dart` | unverified | Unit tests cover the call. The legacy account check was dropped on 2026-12-09 (no legacy users, decision 0016); a real sign-in on the production build is an owner check (`docs/cutover-runbook.md` step 13). |
| API-AUTH-REGISTER | S13 `2026-12-06_1000-register-screen.md`; S10 | `test/services/supabase_auth_service_test.dart`, `test/controllers/register_controller_test.dart` | unverified | Same open question as SCR-REGISTER (duplicate email with confirmation on): check on the live project. |
| API-AUTH-RESET | S14 `2026-12-06_1005-reset-password-request-screen.md`; S10 | `test/services/supabase_auth_service_test.dart`, `test/controllers/reset_password_controller_test.dart` | done | `resetPasswordForEmail` with the callback redirect. |
| API-AUTH-UPDATE | S15 `2026-12-06_1010-update-password-screen-and-auth-deeplinks.md`; S16 `2026-12-06_1015-profile-screen-and-change-password.md` | `test/controllers/update_password_controller_test.dart`, `test/controllers/change_password_controller_test.dart`, `test/services/supabase_auth_service_test.dart` | done | Recovery update and change password (re-check of the old password, then sign-out). |
| API-AUTH-LOGOUT | S10 `2026-12-06_0945-auth-service-and-session-controller.md`; S17 | `test/services/supabase_auth_service_test.dart`, `test/components/user_menu_test.dart` | done | `signOut` from the user menu. |
| API-AUTH-CALLBACK | S15 `2026-12-06_1010-update-password-screen-and-auth-deeplinks.md` | `test/pages/auth/auth_callback_page_test.dart`, `test/controllers/auth_callback_controller_test.dart`, `test/services/supabase_auth_redirect_test.dart` | partial | As SCR-AUTH-CALLBACK: device and hosted-project checks are S53. |
| API-AUTH-EXTERNAL | none (not ported; roadmap header and decision `docs/decisions/0010-referee-app-identity-complete-switch.md`) | none | deviation | Not ported: `X-API-Key` and the Bearer middleware are gone. The endpoints go away with the Astro site. Owner confirmed on 2026-12-09 that the VolleyRef app does not call `externalLogin`, the Bearer path or `MOBILE_API_KEY` (decision `docs/decisions/0016-greenfield-production-deploy.md`; was `unverified` until then). |
| API-LEAGUE-LIST | S18 `2026-12-06_1025-league-model-and-service.md`; S19 | `test/services/supabase_league_service_test.dart`, `test/controllers/dashboard_controller_test.dart` | done | Owner filter (`user_id`) and `archived_at is null` asserted in the service test. |
| API-LEAGUE-CREATE | S18 `2026-12-06_1025-league-model-and-service.md`; S20 | `test/services/supabase_league_service_test.dart`, `test/controllers/create_league_controller_test.dart` | done | Status defaults to PLANNED in the database. |
| API-LEAGUE-GET | S18 `2026-12-06_1025-league-model-and-service.md`; S21; S45 `2026-12-06_1240-public-league-page.md` | `test/services/supabase_league_service_test.dart`, `test/services/supabase_league_public_test.dart` | done | Owner read as legacy. A public read of `is_public` leagues exists for the public page (S45, extra; Q-02). |
| API-LEAGUE-DELETE | S23 `2026-12-06_1050-archive-and-delete-league.md` | `test/services/supabase_league_service_test.dart`, `test/controllers/league_actions_controller_test.dart` | done | State check before the delete; cascade in the database. |
| API-LEAGUE-ARCHIVE | S23 `2026-12-06_1050-archive-and-delete-league.md` | `test/services/supabase_league_service_test.dart`, `test/controllers/league_actions_controller_test.dart` | done | Sets `archived_at`. |
| API-TEAM-LIST | S25 `2026-12-06_1100-team-model-and-service.md`; S26 | `test/services/supabase_team_service_test.dart`, `test/controllers/teams_controller_test.dart` | done | Ordered by name. |
| API-TEAM-ADD | S25 `2026-12-06_1100-team-model-and-service.md`; S27 | `test/services/supabase_team_service_test.dart`, `test/controllers/team_form_controller_test.dart` | done | Duplicate check is app-side, no unique index (Q-08, deferred). |
| API-TEAM-PATCH | S25 `2026-12-06_1100-team-model-and-service.md`; S27 | `test/services/supabase_team_service_test.dart`, `test/controllers/team_form_controller_test.dart` | done | State check and duplicate check excluding the team itself. |
| API-TEAM-DELETE | S28 `2026-12-06_1115-team-delete-anonymize.md` | `test/services/supabase_team_service_test.dart`, `test/controllers/teams_controller_delete_test.dart` | deviation | Hard delete (owner decision 2026-12-08, S28 Backtrack); no anonymised teams are created. |
| API-SCHEDULE-GENERATE | S31 `2026-12-06_1130-schedule-generation-service-and-controller.md`; S84 `2026-12-08_0910-schedule-options-dialog.md`; S83 | `test/services/supabase_schedule_service_test.dart`, `test/controllers/schedule_options_controller_test.dart` | deviation | Team rules (4 to 30) and the atomic RPC kept. The request now carries the schedule window (dates, weekdays, slot) and device-local start times (S83 Backtrack). |
| API-MATCH-LIST | S33 `2026-12-06_1140-match-model-and-schedule-list.md` | `test/services/supabase_match_service_test.dart`, `test/controllers/schedule_list_controller_test.dart` | done | Ordered by `scheduled_at`, embedded teams. |
| API-MATCH-PATCH | S35 `2026-12-06_1150-match-result-service.md`; S34; S70 | `test/services/supabase_match_service_submit_test.dart`, `test/services/match_result_policy_test.dart`, `supabase/tests/match_result_log.test.sql` | done | Overwrite allowed with an audit log (decision `docs/decisions/0002-results-overwrite-policy.md`, Q-05). One-time entry is S69 (v0.8.0, Draft). |
| API-MATCH-GET | S42 `2026-12-06_1225-public-match-service-and-anon-access.md` | `test/services/supabase_match_detail_test.dart`, `test/controllers/match_detail_controller_test.dart` | done | Anonymous read through RLS and the public visibility rule. Link previews: S68 (see extras). |
| API-STANDINGS | S39 `2026-12-06_1210-standings-controller-and-data-source.md`; S38; S49 `2026-12-06_1300-rls-visibility-integration-tests.md` | `test/services/standings_view_service_test.dart`, `test/controllers/standings_controller_test.dart`, `integration_test_db/standings_parity_test.dart` | partial | Standings are computed in Dart from matches, not read from the view. Equality with the SQL view is the S49 parity test, and S49 is Approved, not Done. |
| DB-RLS | S49 `2026-12-06_1300-rls-visibility-integration-tests.md`; S42; S45 | `integration_test_db/rls_matrix_test.dart`, `supabase/tests/rls_leagues.test.sql`, `supabase/tests/rls_matches.test.sql` | partial | Visibility matrix tests exist on dev (commit 2915e37). S49 is Approved, not Done. Run only with the local stack (`scripts/run_db_tests.sh`). |
| Q-01 | S08 `2026-12-06_0935-feature-flags-and-env-name.md` | `test/domain/feature_flags_test.dart` | deviation | Production runs with the lifecycle and detail flags on. Decision `docs/decisions/0003-feature-flags-default-on.md`. |
| Q-02 | S45 `2026-12-06_1240-public-league-page.md` | `test/pages/public/public_league_page_test.dart`, `test/controllers/public_league_controller_test.dart` | done | No legacy page existed. Public league page added in scope (decision `docs/decisions/0004-public-league-page-in-scope.md`). |
| Q-03 | S24 `2026-12-06_1055-league-version-concurrency.md` | none | deferred | Optimistic concurrency deferred to v0.8.0 (S24, Draft; co-editors). The old app never used `version`. |
| Q-04 | S83 `2026-12-08_0900-schedule-window-dates-domain.md`; S30 | `test/domain/schedule/schedule_dates_test.dart` | deviation | One match per week kept for parity. Time zone changed from UTC to device local (S83 Backtrack, 2026-12-08). Any change of the one-per-week rule is Backlog. |
| Q-05 | S35 `2026-12-06_1150-match-result-service.md`; S70 `2026-12-06_1147-match-result-audit-log.md` | `test/services/match_result_policy_test.dart`, `supabase/tests/match_result_log.test.sql` | done | Step 1 of decision `docs/decisions/0002-results-overwrite-policy.md`. One-time entry and owner correction: S69 (v0.8.0). |
| Q-06 | S49 `2026-12-06_1300-rls-visibility-integration-tests.md`; decision `docs/decisions/0007-security-gaps-closed-by-squashed-migrations.md` | `supabase/tests/rls_leagues.test.sql`, `integration_test_db/rls_matrix_test.dart` | partial | The squashed migration sets `security_invoker = true` on `league_standings`. The pinning test is S49, Approved, not Done. |
| Q-07 | S31 `2026-12-06_1130-schedule-generation-service-and-controller.md`; decision `docs/decisions/0007-security-gaps-closed-by-squashed-migrations.md` | `supabase/tests/schedule_generation.test.sql` | done | RPC is SECURITY INVOKER with a pinned `search_path`; RLS enforces ownership. |
| Q-08 | S25 open question (team name uniqueness); roadmap Backlog "Unique team name per league" | none | deferred | No unique index. Needs a production data check first (Backlog). |
| Q-09 | S28 `2026-12-06_1115-team-delete-anonymize.md` | `test/controllers/teams_controller_delete_test.dart` | done | State conflicts map to a friendly message, not a 500. |
| Q-10 | S12 `2026-12-06_0955-login-screen.md`; decision `docs/decisions/0005-auth-login-and-redirects.md` | `test/domain/validators/auth_validators_test.dart` | deviation | No minimum password length on login, so legacy accounts with short passwords can sign in. Decision `docs/decisions/0005-auth-login-and-redirects.md`. |
| Q-11 | S11 `2026-12-06_0950-route-guard-and-redirects.md`; decision `docs/decisions/0005-auth-login-and-redirects.md` | `test/router/safe_redirect_test.dart`, `test/router/auth_guard_test.dart` | deviation | Signed-out users go to `/login?redirect=<safe path>`, not to the landing page. Decision `docs/decisions/0005-auth-login-and-redirects.md`. |
| Q-12 | S49 `2026-12-06_1300-rls-visibility-integration-tests.md` | `supabase/tests/rls_leagues.test.sql` | partial | Overlapping SELECT policies on `leagues` are pinned by pgTAP in S49 (Approved). |
| Q-13 | S38 `2026-12-06_1205-standings-domain-calc-and-sort.md` (Open questions, decision) | `test/domain/standings/sort_standings_test.dart` | unverified | Plain lowercase comparison (Polish letters sort after `z`). Recorded in S38 only; no owner decision record yet. Owner confirmation pending (`hitl-todo.md`, `docs/cutover-signoff.md` section 2). |
| Q-14 | none (legacy README marks the items obsolete: `docs/legacy/README.md`) | none | unverified | Dead code not ported: `anonymize_team`, `api-test`, paged `getLeaguesForUser`, `externalLogin`, Bearer middleware. Owner to confirm the list. |
| Q-15 | S02 `2026-12-06_0905-l10n-en-pl-and-locale-controller.md` | `test/l10n/arb_sync_test.dart` | done | All user-facing text through ARB keys; dates through `intl`. |
| Q-16 | S10 `2026-12-06_0945-auth-service-and-session-controller.md`; S15; `docs/auth-redirect-urls.md` | `test/services/supabase_auth_redirect_test.dart` | partial | Redirect URLs are in code and in `docs/auth-redirect-urls.md`. Adding them to the hosted Supabase project is an owner step (`hitl-todo.md`, verified in S53). |
| Q-17 | S67 `2026-12-06_1245a-static-policy-pages.md`; S47 | `test/web/policy_pages_test.dart` | partial | Pages exist at the same paths. The production URLs are verified at cutover (S53). |

## Extra: features with no legacy inventory id

These exist in the Flutter app but are not in the legacy inventory. They are additions, not a parity concern. Status is the covering spec's status in its file.

| Feature | Spec (status) | Test file | Note |
|---|---|---|---|
| Simple score-only result entry | S37 `2026-12-06_1200-simple-result-entry.md` (Done) | `test/controllers/simple_result_controller_test.dart` | Legacy had no such mode (DLG-ADD-RESULT note). In scope by decision `docs/decisions/0006-optional-extras-scope.md`. |
| Public league page (standings and schedule) | S45 `2026-12-06_1240-public-league-page.md` (Done) | `test/pages/public/public_league_page_test.dart` | Q-02; decision 0004. |
| League visibility toggle | S87 `2026-12-08_1100-league-visibility-toggle.md` (Done) | `test/controllers/league_visibility_controller_test.dart`, `test/services/supabase_league_set_public_test.dart` | Owner feedback 2026-12-08. Confirmation on going public is an open question. |
| Two QR codes on the match page (spectator URL and referee v2 link) | S88 `2026-12-08_1110-two-match-qr-codes.md` (Done); S86 `2026-12-08_0950-referee-app-link-contract.md` (Approved) | `test/contract/referee_link_contract_test.dart`, `test/controllers/match_live_controller_test.dart`, `supabase/tests/referee_link_schema.test.sql`, `supabase/tests/referee_link_rpcs.test.sql` | Referee link contract. Device test with VolleyRef is S85. |
| Referee app local run and hand-off | S85 `2026-12-08_1000-referee-app-qr-handoff.md` (Draft) | `test/scripts/run_referee_local_test.dart` | Dev tooling. Device procedure not verified. |
| Responsive layout and accessibility sweep | S51 `2026-12-06_1310-responsive-accessibility-polish.md` (Draft) | `test/a11y/semantics_test.dart`, `test/a11y/overflow_sweep_test.dart`, `test/a11y/dialog_keyboard_test.dart` | Code on dev (commit dd868ba). Spec still Draft. |
| Offline banner, session expiry, request timeout | S52 `2026-12-06_1315-error-handling-offline-session-expiry.md` (Draft) | `test/components/offline_banner_test.dart`, `test/controllers/connectivity_controller_test.dart`, `test/controllers/session_controller_test.dart`, `test/services/timed_http_client_test.dart`, `test/controllers/reconnect_refetch_test.dart` | Code on dev (commit 6433665). Spec still Draft. |
| Link-preview meta by Netlify edge function | S68 `2026-12-06_1255a-netlify-edge-meta-injection.md` (Draft) | `netlify/edge-functions/lib/meta_builder.test.ts` | Deno test, not run by `flutter test`. Code on dev (commit 25bb8d9). Spec still Draft. |
| Revision-based standings refresh | S41 `2026-12-06_1220-standings-refresh-after-results.md` (Done) | `test/controllers/league_revision_test.dart`, `test/pages/league/league_revision_refresh_test.dart` | Replaces legacy cache invalidation; realtime is Backlog. |
| Schedule window options (weekdays, end date, slot length) | S83, S84 (Done) | `test/domain/schedule/schedule_options_window_test.dart`, `test/pages/league/schedule_options_dialog_test.dart` | Option set beyond legacy; the time-zone change is under RULE-DATES. |
| Language selector in profile | S16 `2026-12-06_1015-profile-screen-and-change-password.md` (Done) | `test/controllers/locale_controller_test.dart` | Legacy had no i18n (Q-15). |
| Back overlay on content pages | S17 (Done) | `test/components/app_top_bar_test.dart` | UI addition. |
| Version footer from the git tag | S81 `2026-12-07_1100-version-footer-from-git-tag.md` (Done) | `test/components/version_footer_test.dart`, `test/scripts/version_sh_test.dart` | Build information. |
| Dev component gallery and demo data | S79, S82 (Done) | `test/pages/dev_gallery_page_test.dart`, `test/scripts/demo_data_test.dart` | Dev only. |
| VolleyRef launcher icon and favicon, palette | S77, S80 (Done) | `test/branding/launcher_icons_test.dart`, `test/design/palette_test.dart` | Branding. |

Cross-cutting specs that are not in the table above: S07, S09, S02, S03, S04, S05, S06, S08 (infrastructure) and S48 (e2e smoke tests, Draft; `test/` has no e2e files yet, see its open questions).

## Discrepancies found while building this checklist

1. Resolved (2026-12-09): decision `docs/decisions/0015-referee-qr-v2-link-and-claim-token.md` said that the follow QR stays on all match pages, which was a text error. The text now says the follow QR is on the owner's match page, as S88 (Behaviour) and the code (`test/pages/match/match_page_qr_test.dart`) have it. Not an owner product question.
2. Spec statuses lag the code on `dev`: S49 (Approved), S51, S52, S68 (Draft), S86 (Approved) have commits but are not `Done`. The rows above are `partial` or `done` with that note, not `done` only on code presence.
3. `docs/legacy/behaviour-inventory.md` section 7 says the view `league_standings` lacks `security_invoker`. The squashed migration `supabase/migrations/20260101000100_functions_triggers_views.sql` sets it. Recorded as closed under Q-06.

## Open questions (all specs)

Every spec file with an `## Open questions` section. Status: **resolved** (decision in the spec or a record), **deferred** (named spec or Backlog item), or **owner** (owner check at sign-off, listed in [`cutover-signoff.md`](cutover-signoff.md)). Specs whose section is empty or says "None" are listed after the table.

| Spec | Open question (short) | Status and pointer |
|---|---|---|
| S72 `2026-12-06_0910a-system-users-bootstrap-and-dev-seed.md` | Reconcile migration history with production (`supabase migration repair`) | resolved: obsolete, the hosted database is recreated from zero (decision `docs/decisions/0016-greenfield-production-deploy.md`, 2026-12-09) |
| S04 `2026-12-06_0915-result-and-app-error-types.md` | Trigger exceptions returned HTTP 500 | resolved: `P0001` maps to `businessRuleViolation` (owner decision recorded in S04) |
| S06 `2026-12-06_0925-router-skeleton-and-route-table.md` | Catch-all rewrite on the host for path URLs | deferred to S53 (`netlify.toml` has the SPA redirect; verify at cutover) |
| S07 `2026-12-06_0930-feedback-components.md` | Conflict-kind messages | resolved: added by the specs that introduce each kind |
| S09 `2026-12-06_0940-ci-analyze-test-web-build.md` | Keep the old Claude code-review workflows | resolved: decision `docs/decisions/0013-no-claude-code-review-workflows.md` |
| S10 `2026-12-06_0945-auth-service-and-session-controller.md` | Duplicate email may return an obfuscated success when confirmation is on | owner: check against the live project (SCR-REGISTER, API-AUTH-REGISTER) |
| S13 `2026-12-06_1000-register-screen.md` | Same as S10 | owner (as S10) |
| S15 `2026-12-06_1010-update-password-screen-and-auth-deeplinks.md` | Redirect after a password update (dashboard or login) | resolved: owner, 2026-12-07 (stay signed in, go to `/dashboard`) |
| S18 `2026-12-06_1025-league-model-and-service.md` | `created_by` and `updated_by` set both by the app and the audit trigger | deferred to S53 (verify on the live schema) |
| S20 `2026-12-06_1035-create-league-form.md` | Time zone of the 18:00 start time | resolved: device local time; Q-04 noted in S83 |
| S22 `2026-12-06_1045-league-lifecycle-rules-domain.md` | RLS and the schedule API do not check league status for team writes | deferred: Backlog "DB-side lifecycle enforcement for team writes" (S56 unless dropped) |
| S24 `2026-12-06_1055-league-version-concurrency.md` | Adopt optimistic concurrency now? | deferred to v0.8.0 (S24, Draft) |
| S25 `2026-12-06_1100-team-model-and-service.md` | Duplicate team check is not atomic | deferred: Backlog "Unique team name per league" (Q-08; needs a production data check) |
| S28 `2026-12-06_1115-team-delete-anonymize.md` | Anonymised teams count in standings | resolved: owner 2026-12-07, then superseded by hard delete (owner 2026-12-08, S28 Backtrack) |
| S29 `2026-12-06_1120-team-logo-upload-storage.md` | Logo upload | resolved: deferred to Backlog (S29 Deferred) |
| S30 `2026-12-06_1125-schedule-generator-domain.md` | One match per week (Q-04); pairing by team id | deferred: Backlog "One round per week scheduling" (parity kept); pairing order kept |
| S31 `2026-12-06_1130-schedule-generation-service-and-controller.md` | Q-07 hardening; confirm dialog before regenerating | resolved: Q-07 by the migrations (decision 0007); no extra confirmation (S84, 2026-12-08) |
| S32 `2026-12-06_1135-generate-schedule-button-and-locked-states.md` | Block generation once the first match date has passed | deferred: default not enforced (parity with the visible button) |
| S34 `2026-12-06_1145-volleyball-score-validation-domain.md` | Keep the 0 to 99 clamp | resolved: kept in UI (S36) and trigger |
| S71 `2026-12-06_1146-lifecycle-trigger-edge-cases.md` | Future `start_date` with the first result | owner: default applied (keep `start_date`, `finished_at = greatest(now(), start_date)`) |
| S36 `2026-12-06_1155-set-by-set-result-dialog.md` | Fifth-set rule when the match is already decided | resolved: same as legacy (cannot happen once disabled) |
| S38 `2026-12-06_1205-standings-domain-calc-and-sort.md` | Q-13 collation | resolved: plain lowercase compare (RULE-SORT, Q-13); owner confirmation pending (both `unverified`) |
| S41 `2026-12-06_1220-standings-refresh-after-results.md` | Realtime standings | resolved: Backlog "Realtime standings" |
| S42 `2026-12-06_1225-public-match-service-and-anon-access.md` | Q-06 and Q-12 depend on RLS | deferred to S49 (Approved, not Done) |
| S43 `2026-12-06_1230-public-match-page.md` | Schedule arrow hidden in production | resolved: decision `docs/decisions/0003-feature-flags-default-on.md` |
| S44 `2026-12-06_1235-match-qr-code.md` | Does VolleyRef scan the legacy JSON payload | resolved for the match page (v1 no longer rendered, decision 0015); device check deferred to S85 |
| S46 `2026-12-06_1245-volleyref-policy-pages.md` | Superseded | resolved: replaced by S67 |
| S67 `2026-12-06_1245a-static-policy-pages.md` | Move the policy text to the referee app site | deferred: Backlog (separate decision) |
| S48 `2026-12-06_1255-e2e-smoke-web.md` | Playwright or `integration_test`; which Supabase target | deferred to S48 (Draft) |
| S68 `2026-12-06_1255a-netlify-edge-meta-injection.md` | Previews for the owner route `/leagues/:id` | owner: default is no previews for owner routes |
| S50 `2026-12-06_1305-parity-checklist-and-data-verification.md` | Who signs off | owner: `docs/cutover-signoff.md` |
| S53 `2026-12-06_1320-cutover-deploy-and-rollback.md` | Does the referee app call `externalLogin` or the Bearer path | resolved: decision `docs/decisions/0016-greenfield-production-deploy.md` (Astro site unused and wiped); owner confirmed 2026-12-09 that VolleyRef does not call them; row API-AUTH-EXTERNAL is `deviation` |
| S54 `2026-12-06_1325-league-members-schema.md` | Role set; keep `leagues.user_id` | resolved for roles: decision `docs/decisions/0008-roles.md`; `user_id` deferred to S56 |
| S56 `2026-12-06_1335-rls-policies-rewrite.md` | Can admins archive? | deferred to S56 (recommended: owner only) |
| S59 `2026-12-06_1350-invitations-schema.md` | Invitee's auth email must equal the invited email | deferred to S59 (recommended: yes) |
| S60 `2026-12-06_1355-invite-edge-function-and-smtp.md` | Production email provider and sender domain | deferred: Backlog; decision `docs/decisions/0009-transactional-email-provider-open.md` |
| S65 `2026-12-06_1420-referee-result-submission.md` | Owner approval before referee results count | deferred to S65 (default: no) |
| S76 `2026-12-06_1423-auth-config-for-referee-app.md` | Referee app deep-link scheme and package ids | deferred: referee-app Backlog thread (decision 0010) |
| S66 `2026-12-06_1425-referee-app-integration-contract.md` | Referee backends and identity (none for this repo) | deferred: referee-app Backlog thread |
| S80 `2026-12-07_1000-referee-design-system-port.md` | Re-sync the palette with referee v0.6.0; meaning of "twins" | owner: `hitl-todo.md` |
| S84 `2026-12-08_0910-schedule-options-dialog.md` | Past start date in the service | deferred: default (the dialog is the only check) |
| S83 `2026-12-08_0900-schedule-window-dates-domain.md` | Slot length, time zone, playing days | resolved (2026-12-08; recorded in S83 Backtrack) |
| S86 `2026-12-08_0950-referee-app-link-contract.md` | Q-S86-1 to Q-S86-11 | resolved: Q-S86-1 and -2 answered yes; -3 by decision 0015; -4 to -11 defaults applied |
| S86 (same file) | Q-S86-12 universal link host; Q-S86-13 store URLs and iOS | owner: `hitl-todo.md` (S86 A3) |
| S85 `2026-12-08_1000-referee-app-qr-handoff.md` | Q-S85-1 to Q-S85-3: meaning of "start", data source, scanner package | deferred: referee-app owner decisions |
| S87 `2026-12-08_1100-league-visibility-toggle.md` | Confirmation when a league goes public | owner: recommended yes for public |
| S88 `2026-12-08_1110-two-match-qr-codes.md` | "Not started" rule for the referee code | resolved: `started_at` is the start state (S86, Backtrack A2) |

Specs with an empty section or "None" (resolved or nothing open): S01, S02, S03, S05, S08, S11, S12, S14, S16, S17, S19, S21, S23, S26, S27, S33, S35, S37, S39, S40, S45, S47, S49, S51, S52, S55, S57, S58, S61, S62, S63, S64, S69, S70, S73, S75, S77, S78, S79, S81, S82. Other open items that are not spec questions (for example the Backlog and hitl-todo items) are listed in `specification/roadmap.md` and `hitl-todo.md`.

## Owner-only items

Sign-off steps and the first deploy results are in [`cutover-signoff.md`](cutover-signoff.md). Owner TODOs are in [`../hitl-todo.md`](../hitl-todo.md).
