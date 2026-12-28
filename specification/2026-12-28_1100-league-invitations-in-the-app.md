# S142 League invitations in the app

**Status:** Draft | **Release:** v0.9.1 Team editor polish and account roles | **ID:** S142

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

- [ ] `my_league_invitations` returns only the caller's pending, not expired invitations, and nothing for an unconfirmed e-mail (pgTAP).
- [ ] `respond_league_invitation` accept creates the membership like the token path; decline sets `declined_at` and the invitation leaves the owner's pending list; a second answer is refused (pgTAP).
- [ ] The token path still works and refuses a declined invitation (pgTAP).
- [ ] A signed-in invited user sees the invitation in Notifications and, after Accept, the league in My leagues (widget test with fakes).
- [ ] Both ARB files carry the keys.

## Tests to write

- `supabase/tests/league_invitations_in_app.test.sql`
- `test/services/supabase_invitation_accept_service_test.dart` (extended)
- `test/controllers/notifications_controller_test.dart` (extended)
- `test/pages/dashboard/notifications_section_test.dart` (extended)

## Open questions

1. Should the token page (S62) also offer Decline? Default: no, the page stays accept-only.

## Done when

The standard checklist; on the test site an invited user with an account sees the invitation on the dashboard and joins the league with Accept.
