# S171 v0.9.1 review: guard tests, per-source notification errors, cleanups

**Status:** Done | **Release:** v0.9.3 Polish after the v0.9.2 test | **ID:** S171

**Depends on:** `2026-12-28_1100-league-invitations-in-the-app.md`, `2026-12-30_0925-match-page-and-profile-layout.md`

## TLDR

The cold review of v0.9.1 (change `v0-9-1-account-roles`, PR #113) approved it with minor findings. The owner chose on 2026-12-30 to fix them inside v0.9.3. Mutation testing showed three guards that no test pins. One failing source in the notifications hides the items the other sources loaded (behaviour F5; the owner chose to implement the fix). The rest is clean-code work and stale comments.

## Goal

The guards are pinned by tests, a failing notification source no longer hides the others, and the v0.9.1 code and its docs agree.

## Non-goals

- New notification types or layout changes beyond showing the loaded items next to the error.
- The backend docs (S170) and `request_team_link` (S165).

## Legacy behaviour reference

S138, S139, S141, S142. Review reports, git-ignored and read-only: `/home/zgietmt/Documents/Development/gameGrid-flutter/.ai/.tasks/v0-9-1-account-roles/reviews/integration/` (behaviour F1-F3, F5; clean-code F1-F7). Line numbers in the reports are at commit 56c3979; check them against this branch.

## Design notes

- **Guard tests (behaviour F1-F3).** These are tests only, unless a guard turns out to be wrong.
  - `account_roles_controller.dart` (`if (userId == _userId) return;`): a token refresh of the same user does not read the roles again.
  - `dashboard_sections_controller.dart`: `noRoles` shows only once every data section has answered; the test covers some sections answered but not all.
  - `teams_controller.dart`: a second `renewInvitation` for a team in flight makes no call.
- **Per-source errors (behaviour F5).** `NotificationsController._read` collects one result per source (`my_league_invitations`, `incomingRequests`, `myAssignments`), keeps the items that loaded and exposes the error next to them. The section shows the loaded items and an inline error with Retry. If a new l10n key is needed, it goes into both ARB files; record it in `## Backtrack`.
- **Clean code.**
  - `dashboard_page.dart`: the null path for partial test dependencies is removed in favour of complete fakes in the tests (F3), and the import order is fixed (F7).
  - One league request card is shared by `notifications_section.dart` (`_linkCard`) and `link_requests_section.dart` (`_Requests`) (F4).
  - The unused fields `MyLeagueInvitation.expiresAt` and `.leagueId` and `InvitationAnswer.accepted`, `.leagueId` and `.role` go, unless something reads them by then (F5).
- **Stale docs (clean code F1, F2, F6).**
  - `lib/controllers/CLAUDE.md`: the `team_form_controller` line drops the removed failed/linkError path.
  - `notifications_controller.dart`: the doc comments name the S142 third source.
  - `lib/pages/CLAUDE.md`: the `onAnswered(item, {accept})` signature.

## Files to create / change

| Path | Purpose |
|---|---|
| `lib/controllers/notifications_controller.dart` | per-source results; doc comments |
| `lib/pages/dashboard/notifications_section.dart`, `lib/pages/dashboard/link_requests_section.dart` (+ a shared card widget if needed) | loaded items with an error; one request card |
| `lib/pages/dashboard/dashboard_page.dart` | no partial-dependency null path; import order |
| `lib/models/` (league invitation models) | unused fields removed |
| `lib/controllers/CLAUDE.md`, `lib/pages/CLAUDE.md` | stale lines |
| `test/controllers/account_roles_controller_test.dart`, `test/controllers/dashboard_sections_controller_test.dart`, `test/controllers/teams_controller_test.dart`, `test/controllers/notifications_controller_test.dart`, `test/pages/dashboard/` | guard tests, per-source errors |

## Service API

None.

## Controller API

`NotificationsController` keeps its public items list and adds the per-source error state; the generator records the exact shape in `## Backtrack` if it differs from an `error` next to `items`.

## l10n keys

None planned; see Design notes.

## Acceptance criteria

- [x] A mutant that removes any of the three guards fails a test.
- [x] With one notification source failing, the items from the other sources show together with the error and Retry (controller and widget test).
- [x] One league request card widget serves both sections.
- [x] The listed unused fields are gone, and the two CLAUDE.md lines and the controller comments match the code.
- [x] `dart format`, `flutter analyze`, `flutter test`, `scripts/audit_claude_md.sh` and `scripts/check_specs.sh` pass.

## Tests to write

- The four controller tests listed above (new cases)
- `test/pages/dashboard/notifications_section_test.dart` (loaded items next to the error)

## Open questions

None.

## Done when

The standard checklist.

## Backtrack

- Per-source errors (F5): no new state field. `NotificationsController` keeps `error` and `state` from `LoadableController`: any failing source makes `state` `error` and `error` its first error, while `items` holds the items of the sources that answered. `DashboardSectionFrame` gained `showChildOnError` (default false) so the section shows the items above the error row with Retry. No new l10n key.
- Shared request card: a new file `lib/pages/teams/link_request_card.dart` (`LinkRequestCard(request, onAccept, onDecline)`, a null callback disables the button) serves `notifications_section.dart` and `link_requests_section.dart`; `lib/pages/CLAUDE.md` lists it.
- Unused fields: `MyLeagueInvitation.expiresAt` and `.leagueId` are gone. All three fields of `InvitationAnswer` were unread, so the class is now an empty marker (`const InvitationAnswer()`) and `fromJson` is gone; the service signature `Result<InvitationAnswer>` stays (the spec lists no service change). The tests and fakes that built or read those fields were updated.
- Guard tests: the same-user guard of `AccountRolesController` was unreachable through a plain token refresh (the session drops an unchanged user), so its test now refreshes the token with a changed user object and the same id. Mutants of all three guards fail a test (checked by hand).
- `dashboard_page.dart`: `teamLinks!` and `matchReferees!` are asserted like the other services; three tests (`login_page_test`, `profile_page_test`, `app_top_bar_test`) now give a complete set of fakes (`teamLinks`).
- Paths: the link requests section is `lib/pages/teams/link_requests_section.dart` (the Files table says `lib/pages/dashboard/`), and `lib/services/supabase/supabase_invitation_accept_service.dart` changed too: it returns `const Ok(InvitationAnswer())` now that the model has no fields (added at Finish after the repo-rules review).
