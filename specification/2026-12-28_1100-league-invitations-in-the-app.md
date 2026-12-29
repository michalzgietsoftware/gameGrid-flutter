# S142 League invitations in the app

**Status:** Done | **Release:** v0.9.1 Team editor polish and account roles | **ID:** S142

**Depends on:** `2026-12-28_1050-dashboard-notifications-section.md`, `2026-12-06_1350-invitations-schema.md`

## TLDR

A league invitation (owner or admin invites an e-mail address as admin or viewer, S59 to S62) reaches the user only as an e-mail link with a token. When the address already has an account, the user should also see the invitation in the app. This spec adds two RPCs, `my_league_invitations()` (pending, not expired invitations for the caller's confirmed e-mail) and `respond_league_invitation(id, accept)`, and shows each invitation in the dashboard Notifications section (S141) with Accept and Decline. The e-mail link keeps working.

## Goal

An invited user who is signed in answers the invitation without looking for the e-mail.

## Non-goals

- No change of the e-mail, the token flow or `accept_league_invitation(token)`.
- No invitation for an address without an account (the e-mail flow covers it).
- No notice to the inviter about a decline beyond the pending list (the invitation leaves it).

## Legacy behaviour reference

NEW (owner request 2026-12-28). Builds on S59 (`league_invitations`), S62 (accept page).

## Design notes

- **Column** `league_invitations.declined_at timestamptz null`; pending means `accepted_at`, `revoked_at` and `declined_at` all null. The one-outcome check and the pending unique index are widened to the new column; the owner's pending list (S61) filters it out.
- **`my_league_invitations()`** returns `id, league_id, league_name, season, role, invited_by_name, created_at, expires_at` for pending, not expired rows whose `email` equals the caller's JWT e-mail (lower-case, trimmed) when that e-mail is confirmed. Security definer, `search_path = ''`, execute for `authenticated`. Never returns the token hash.
- **`respond_league_invitation(p_invitation_id uuid, p_accept boolean)`** applies the same checks as `accept_league_invitation` (revoked, already accepted, expired, e-mail match) by id instead of token. Accept creates the membership exactly as the token path (shared internal function, so the two cannot drift); decline sets `declined_at`. Returns the same jsonb shape (`result` or `error`).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_league_invitations_in_app.sql` | create | column, checks, the two RPCs, shared accept function |
| `supabase/tests/league_invitations_in_app.test.sql` | create | pgTAP |
| `lib/models/my_league_invitation.dart` | create | model |
| `lib/services/invitation_accept_service.dart`, `lib/services/supabase/supabase_invitation_accept_service.dart` | change | `myInvitations()`, `respond(id, accept)` |
| `test/fakes/` (invitation accept fake) | change | fake |
| `lib/controllers/notifications_controller.dart` | change | `LeagueInvitationItem` source |
| `lib/pages/dashboard/notifications_section.dart` | change | invitation card |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
Future<Result<List<MyLeagueInvitation>>> myInvitations();
Future<Result<InvitationOutcome>> respond(String invitationId, {required bool accept});
```

## Controller API

`NotificationsController` gets the source `LeagueInvitationItem`; accepting refreshes the My leagues section.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `notificationLeagueInvitation` | {inviter} invites you to {league} ({season}) as {role}. | {inviter} zaprasza Cię do ligi {league} ({season}) jako {role}. |
| `leagueInvitationDeclined` | Invitation declined. | Zaproszenie odrzucone. |

## Acceptance criteria

- [x] `my_league_invitations` returns only the caller's pending, not expired invitations, and nothing for an unconfirmed e-mail (pgTAP).
- [x] `respond_league_invitation` accept creates the membership like the token path; decline sets `declined_at` and the invitation leaves the owner's pending list; a second answer is refused (pgTAP).
- [x] The token path still works and refuses a declined invitation (pgTAP).
- [x] A signed-in invited user sees the invitation in Notifications and, after Accept, the league in My leagues (widget test with fakes).
- [x] Both ARB files carry the keys.

## Tests to write

- `supabase/tests/league_invitations_in_app.test.sql`
- `test/services/supabase_invitation_accept_service_test.dart` (extended)
- `test/controllers/notifications_controller_test.dart` (extended)
- `test/pages/dashboard/notifications_section_test.dart` (extended)

## Open questions

1. Should the token page (S62) also offer Decline? Default: no, the page stays accept-only.

## Done when

The standard checklist; on the test site an invited user with an account sees the invitation on the dashboard and joins the league with Accept.

## Backtrack

Slice A (SQL, iteration 1). These are decisions made while writing the migration `20261228130000_league_invitations_in_app.sql`; they are the implementer's choices, not owner decisions.

- **Shared internal function added.** `league_invitation_answer(p_invitation_id, p_accept, p_caller, p_email)` holds the one accept and decline logic. `accept_league_invitation(token)` and `respond_league_invitation(id, accept)` are thin wrappers around it. It has no API execute (revoked from public, anon and authenticated).
- **Error keys.** The id path returns `not_found` for an unknown id. The declined refusal is `declined` on both paths, and it applies to a repeated decline as well as to an accept. Missing `accept` raises `decision_required` (22023), as `respond_team_link` does.
- **`create_league_invitation` changed.** Not in the file table. Its expired-pending revoke and its duplicate-pending check now skip declined rows (`declined_at is null`). Without this, a declined address could never be invited again. The body is copied from `20261215110000_create_league_invitation.sql`; nothing else changed.
- **Revoke policy and column grants.** `league_invitations_revoke` also requires `declined_at is null`, so an owner cannot revoke a declined row. `declined_at` is granted `select` to `authenticated` so the owner's pending filter can read it. Neither change is in the design notes.
- **One-outcome check.** Written as "at most one of accepted, revoked, declined is set" (explicit int sum), with the same constraint name.
- **Confirmed e-mail.** `my_league_invitations()` checks the JWT e-mail against `auth.users` (confirmed, same address). `accept_league_invitation` and `respond_league_invitation` do not check confirmation, as before (the token path never did). An unconfirmed account can still answer an invitation by id, but it cannot list the id. (Superseded: `respond_league_invitation` now requires a confirmed e-mail, see "Confirmed e-mail for respond" below; the token path is unchanged.)
- **Owner pending list (S61).** The list is a client query (`supabase_invitation_service.dart`), not an RPC. In SQL only the column grant changes. Slice B must add `declined_at is null` to the pending filter (list and revoke) and to the comment in `invitation_service.dart`.
- **E-mail worker and outbox.** Checked `supabase/functions/` (email-worker, invite-member) and the email SQL. None treats "pending" as accepted or revoked null. `invite-member` only calls `create_league_invitation`, so the change above is the only SQL place that needed it.
- **Tests.** pgTAP file `supabase/tests/league_invitations_in_app.test.sql`, 62 assertions. Fixtures: the expired invitation sits in its own league, because the pending index forbids two pending-by-index rows for one address in one league.
- **Confirmed e-mail for respond (my decision, on the coordinator's instruction).** `respond_league_invitation(id, accept)` returns `email_not_confirmed` unless the caller's account has a confirmed e-mail equal to the JWT e-mail (the rule of `my_league_invitations`). Reason: the id path proves nothing but knowing the id. The token path is unchanged. Test: 2 assertions in `league_invitations_in_app.test.sql` (plan 64).

Slice B (Dart, iteration 1). Decisions by the implementer, not owner decisions.

- **Answer type renamed.** The service returns `Result<InvitationAnswer>` (`lib/models/invitation_answer.dart`, fields `accepted`, `leagueId`, `role`), not `InvitationOutcome`. `InvitationOutcome` already names the S62 enum in `accept_invitation_controller.dart`.
- **Callback carries the decision.** `NotificationsSection.onAnswered` is `void Function(PendingItem item, {required bool accept})`, so the page refreshes My leagues (`DashboardSectionsController.refreshSection(leagues)` and the S19 list) only after an accept. Decline refreshes nothing.
- **Extra files.** Not in the file table: `lib/models/my_league_invitation.dart` (listed in the table, so it is in scope), `lib/models/invitation_answer.dart`, `lib/domain/app_error.dart` (two ConflictKinds), `lib/components/app_error_message.dart`, `lib/services/error_mapper.dart` (keys `declined`, `email_not_confirmed`), `lib/services/invitation_service.dart` (comment only), `lib/services/supabase/supabase_invitation_service.dart` (declined filter on list and revoke, `declined_at` in the column list), `lib/pages/dashboard/dashboard_page.dart` (constructor argument and the refresh on accept), `test/services/supabase_invitation_service_test.dart` (filter tests), `test/pages/invitations/accept_invitation_page_test.dart` (its inline fake implements the two new methods).
- **New test file.** `test/pages/dashboard/notifications_invitation_test.dart` holds the invitation card tests. `notifications_section_test.dart` was at 447 lines, so the cards went to a new file to stay under 500.
- **Errors.** `not_found` maps to NotFound. `declined` and `email_not_confirmed` map through `invitationConflictFor` to `ConflictKind.invitationDeclined` and `invitationEmailNotConfirmed`. `decision_required` is not reachable from the app (it always passes a boolean) and stays Unknown.
- **New messages.** `notificationLeagueInvitation`, `leagueInvitationDeclined` (both from the spec), plus `leagueInvitationUnknownInviter` (for a null inviter name, not in the spec), `invitationDeclined` and `invitationEmailNotConfirmed` (for the refused answers).
- **Role label.** The card reuses the role keys through a private `_roleLabel` in `notifications_section.dart`. Three other files already hold the same switch, and no shared helper exists; I did not refactor them.
- **Accept has no dialog.** The team-link card asks first (LinkAcceptDialog). The invitation card acts at once, since the e-mail link flow had no confirmation either. The double-tap guard is the controller's busy set, as for team links.
- **Failed read.** An error in the invitation read fails the whole notifications read, as the link and referee reads already do.
- **Page size (iteration 2, verifier minor).** `dashboard_page.dart` was 408 lines, over the 400 soft limit. The answer refresh (`_afterNotificationAnswered`) moved to a top-level function in the new `lib/pages/dashboard/notification_refresh.dart`, and the page calls it with its sections and league controllers. The page is now 398 lines. The file is listed in `lib/pages/CLAUDE.md`.
- **Error keys documented (iteration 2, verifier minor).** `agent_docs/error-codes.md` has an S142 section that maps `declined`, `email_not_confirmed`, `not_found`, `not_authenticated` and `decision_required`.
