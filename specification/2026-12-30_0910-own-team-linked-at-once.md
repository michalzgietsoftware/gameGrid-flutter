# S165 Own team linked at once

**Status:** Done | **Release:** v0.9.3 Polish after the v0.9.2 test | **ID:** S165

**Depends on:** `2026-12-29_1500-ui-polish-after-admin-panel-review.md`

## TLDR

In the owner test of v0.9.2 (2026-12-29) the league owner added their own team "Siatkarz Ząbki" to their own league. The entry showed "Waiting for the team manager", and the same person had to accept the request in Notifications. `request_team_link` creates a pending request whenever the team profile has managers, even when the caller is one of them. With this spec the link is made at once when the caller manages the team, after the app asks the same question the acceptance asks.

## Goal

A person who runs both the league and the team links the team in one step.

## Non-goals

- Teams the caller does not manage (unchanged: pending request and mail).
- Unlinking, revoking, renewing (S98, S140 unchanged).
- Team visibility rules (S95 unchanged).

## Legacy behaviour reference

NEW. Extends S94/S140 `request_team_link` (`supabase/migrations/20261228120000_team_invitation_entry.sql`) and S98 (team dialog pick).

## Design notes

- **Database.** A new migration replaces `request_team_link`: when `auth.uid()` is in `team_managers` for `p_team_profile_id`, the status is `accepted`, `decided_by = auth.uid()`, `decided_at = now()`, the entry is linked in the same transaction (the existing link-at-once branch) and no mail is queued. Everything else is unchanged (errors, the declined-entry renewal, PLANNED only). The function comment names S165.
- **App.** When the picked suggestion is a team the user manages (the search result already says so, or `TeamLinkService` gains `managesTeam(profileId)`), Save first shows `LinkAcceptDialog` with the request text and, for a public league, the public-team note. Cancel keeps the form open; Accept saves. The success snackbar is `teamLinked` ("Team linked").
- **Result.** The team card shows the linked badge at once; nothing appears in Notifications.
- **Declined-entry renewal clears `added_for_link` (v0.9.1 review, behaviour F4; owner decision 2026-12-30).** Source: the cold review of v0.9.1 (change `v0-9-1-account-roles`, PR #113), behaviour report F4, handed over in `.ai/.tasks/v0-9-1-account-roles/outward/integration/v0.9.3-handoff.md` (git-ignored work record). `request_team_link` renews a declined entry; when the profile has no managers any more it takes the accepted path and links the entry, but never clears `teams.added_for_link` (`20261228120000_team_invitation_entry.sql`), so a later unlink and a declined request could make `generate_league_schedule` or the PLANNED exit delete a long-standing entry. The S165 migration sets `added_for_link = false` in that same update. It is the only new definition of `request_team_link` in v0.9.3 (no second redefinition).

## Files to create / change

| Path | Purpose |
|---|---|
| `supabase/migrations/<timestamp>_own_team_link_at_once.sql` | new `request_team_link` |
| `supabase/tests/team_links.test.sql` | manager caller: accepted, linked, no outbox row; non-manager: pending as before |
| `lib/services/team_link_service.dart`, `lib/services/supabase/supabase_team_link_service.dart` | only if the search result cannot tell that the user manages the team |
| `lib/pages/league/team_dialog.dart` | confirmation before saving an own team |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | `teamLinked` |

## Service API

If needed: `Future<Result<bool>> managesTeam(String teamProfileId)` on `TeamLinkService`.

## Controller API

None beyond the existing `TeamFormController.submit(suggestion:)`.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `teamLinked` | Team linked | Drużyna połączona |

## Acceptance criteria

- [x] pgTAP: a manager of the profile calling `request_team_link` gets `accepted`, the entry's `team_profile_id` is set and no `email_outbox` row is added.
- [x] pgTAP: a caller who does not manage the profile still gets `pending` and one mail per manager.
- [x] Adding one's own team asks first (with the public note for a public league), then shows the linked badge and no notification.
- [x] Cancel in that dialog saves nothing.
- [x] pgTAP: decline an entry's request, remove the profile's managers, renew it with `request_team_link`, then `teams.added_for_link` is false (behaviour F4).

## Tests to write

- `supabase/tests/team_links.test.sql` (new cases, including the F4 row: decline, remove the managers, renew, `added_for_link` false).
- `test/pages/league/team_dialog_test.dart`: own team asks, Accept saves, Cancel does not.

## Open questions

- Q-S165-1: should a team owner who is only a co-manager (`team_manager_role = manager`) also link at once? Default: yes, any row in `team_managers`.

## Done when

The standard checklist; on the test site the owner adds "Siatkarz Ząbki" to a new private league and sees it linked without a notification.

## Backtrack

- `managesTeam(profileId)` was added to `TeamLinkService` (the search result cannot tell that the user manages the team, and changing `search_team_profiles` would need a second migration). The Supabase implementation reads `team_managers` for the caller (RLS `team_managers_select`). `TeamFormController.managesSuggestion` wraps it; a failed read counts as not managed (the server decides the link either way).
- `showTeamDialog` gained an optional `league` (name, season, visibility) for the confirmation text and the public note; `league_detail_page.dart` passes it. `test/helpers/team_dialog_helpers.dart` passes it through too.
- The dialog tests are in the new `test/pages/league/team_dialog_own_team_test.dart`, not in `team_dialog_test.dart` (soft 400 LOC limit); `supabase_team_link_service_test.dart` and the fake got the matching `managesTeam` cases.
- The accepted request of a manager caller records `decided_by = auth.uid()`; `requested_by` stays the caller. The accepted-at-once path without a manager caller keeps `decided_by` null as before.
- Migration `20261230100000_own_team_link_at_once.sql`; the F4 row and the S165 rows are section 10 of `team_links.test.sql` (plan 135 after the review fix: three guard rows, a manager of other profiles requesting a profile they do not manage gets `pending`, the entry stays unlinked, one outbox row goes to that profile's manager).
- Review fix F1: `_TeamFormState._submit` sets a `_checking` flag before the own-team read; it disables the fields, Save and Cancel (without the spinner) and makes a second tap or Enter a no-op. `FakeTeamLinkService.managesDelay` was added for the widget test.
- The migration sets `teams.added_for_link = false` on every link made at once, not only on the declined-entry renewal (F4); harmless because a fresh entry already has false. The dialog shows `teamLinked` only when the server answered linked at once, not on the client-side own-team flag alone.
