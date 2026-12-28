# S140 Team invitation to a league: cancel removes the entry, decline marks it

**Status:** Draft | **Release:** v0.9.1 Team editor polish and account roles | **ID:** S140

**Depends on:** `2026-12-09_1320-team-search-and-league-links.md`, `2026-12-09_1340-league-team-search-and-link-requests-ui.md`, `2026-12-16_1000-league-start-conditions.md`

## TLDR

Today, picking an existing team in the league's add-team dialog creates a plain league entry and then sends a link request (S98). "Cancel request" and the manager's "Decline" end only the request, and the entry stays in the league as an unlinked copy of the team's name. Owner decisions of 2026-12-28 change this. The entry and the request are created together in one RPC, and the entry is marked as added for the invitation. **Cancel** by the league owner or admin removes that entry (option A). **Decline** by the team manager keeps the entry, shown red with "The team's owner declined to take part" and a "Renew invitation" action. A declined entry does not count as a team: it is left out of the schedule and the start conditions, and it is removed when the schedule is generated or the league leaves `PLANNED`. Entries typed by name behave as before.

## Goal

An invited team is part of the league only through its invitation. The league owner sees a refusal clearly and can renew the invitation, and a refused team never ends up in the schedule.

## Non-goals

- No "Invited" section that keeps pending entries out of the Teams tab (option C, not chosen). A pending entry still shows with "request pending" and still counts as today.
- No change for a team without managers (linked at once, S94) or for an entry typed by name.
- No e-mail to the league admin about a decline: the red card shows it.
- Unlinking an accepted team (`unlink_team`) keeps the entry, as today.

## Legacy behaviour reference

NEW (owner decisions 2026-12-28). Changes S94 (`revoke_team_link_request`, `respond_team_link`), S98 (add with a suggestion, cancel, Teams tab) and S132 (`league_start_conditions_met`). The S27 rule stays: entries are added and removed only while the league is `PLANNED`.

## Design notes

- **Columns on `teams`:**
  - `added_for_link boolean not null default false`: the entry was created for an invitation.
  - `link_declined_at timestamptz null`: the invitation of this entry was declined and not renewed.

  Neither column is client-writable (no insert or update grant). Only the RPCs below set them.
- **Declined entry:** `added_for_link and link_declined_at is not null`. This is one SQL helper, `public.team_is_declined(teams)`, and the same rule in `Team.isDeclined` in Dart.
- **`add_team_with_link_request(p_league_id uuid, p_name text, p_team_profile_id uuid) returns table (team_id uuid, request_id uuid, status text)`**, security definer, `search_path = ''`, execute for `authenticated`. It runs in one transaction and applies the same checks as adding an entry (league owner or admin, `PLANNED`, name rules, duplicate name) and as `request_team_link`. It inserts the entry with `added_for_link = true`, then the request. For a team without managers the request is accepted at once and `added_for_link` is cleared. A refused request leaves no entry. This also closes the S98 race between the add and the request (S98 Backtrack).
- **Cancel** (`revoke_team_link_request`, same signature): after the status change, it deletes the entry when `added_for_link`, the league is `PLANNED` and no match uses the entry. Otherwise the entry stays unlinked, as today.
- **Decline** (`respond_team_link` with `p_accept = false`, same signature): it sets `link_declined_at = now()` when `added_for_link` and the league is `PLANNED`. Otherwise it behaves as today (the entry stays unlinked, no mark).
- **Renew** (`request_team_link` on a declined entry, league owner or admin, `PLANNED` only): it creates a new pending request for the same profile and clears `link_declined_at`. The one-pending-request index is unchanged.
- **Left out of the league:**
  - `league_start_conditions_met` (S132) counts teams without declined entries.
  - `generate_league_schedule` refuses a match with a declined entry (`team_declined`, P0001). It first deletes the league's declined entries, in the same transaction as the new matches.
  - The app's schedule generation (`SupabaseScheduleService`, the team count of the schedule options) uses the teams without declined entries.
- **Removal when the league leaves `PLANNED`:** a `BEFORE UPDATE OF status ON leagues` trigger deletes the declined entries when the status changes from `PLANNED`. It fires while the row is still `PLANNED`, so the S27 delete guard allows it. It covers the cron, the match trigger and the manual transition alike.
- **Delete path:** every delete goes through the existing guard `guard_team_league_planned`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_invitation_entry.sql` | create | columns, helper, `add_team_with_link_request`, the replaced revoke, respond and request RPCs, `league_start_conditions_met`, `generate_league_schedule`, the status trigger |
| `supabase/tests/team_invitation_entry.test.sql` | create | pgTAP below |
| `lib/models/team.dart` | change | `addedForLink`, `linkDeclinedAt`, `isDeclined` |
| `lib/services/team_link_service.dart`, `lib/services/supabase/supabase_team_link_service.dart` | change | `addTeamWithLinkRequest`; `requestLink` also renews |
| `lib/services/supabase/supabase_schedule_service.dart` | change | pairs only from teams that are not declined |
| `test/fakes/fake_team_link_service.dart`, `test/fakes/fake_schedule_service.dart` | change | the same rules |
| `lib/controllers/team_form_controller.dart` | change | a suggestion pick calls `addTeamWithLinkRequest` |
| `lib/controllers/teams_controller.dart` | change | `renewInvitation(team)`; the team count without declined entries |
| `lib/pages/league/team_card.dart` | change | red card (`colorScheme.errorContainer`) with `teamLinkDeclinedNote` and the "Renew invitation" action for owner and admin |
| `lib/pages/league/team_link_actions.dart` | change | the cancel confirmation says the team will be removed |
| `lib/domain/start_readiness.dart` | change | the team count without declined entries |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
/// Adds a league entry for [teamProfileId] and sends the link request in one call (S140).
Future<Result<TeamLinkResult>> addTeamWithLinkRequest({
  required String leagueId,
  required String name,
  required String teamProfileId,
});
// requestLink(teamId, teamProfileId) on a declined entry renews the invitation.
```

## Controller API

`TeamsController.renewInvitation(Team team) -> Future<Result<void>>`. `TeamFormController.save` with a suggestion uses `addTeamWithLinkRequest`. The team counts used for the schedule and the start readiness skip `isDeclined` entries.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `teamLinkRevokeRemoveConfirm` | Cancel the invitation and remove {team} from the league? | Anulować zaproszenie i usunąć {team} z ligi? |
| `teamLinkRevokedRemoved` | Invitation cancelled, team removed from the league. | Zaproszenie anulowane, drużyna usunięta z ligi. |
| `teamLinkDeclinedNote` | The team's owner declined to take part. The team is removed when the schedule is created or the league starts. | Właściciel drużyny odmówił udziału. Drużyna zostanie usunięta po utworzeniu terminarza lub starcie ligi. |
| `teamLinkRenew` | Renew invitation | Ponów zaproszenie |
| `teamLinkRenewed` | Invitation sent again. | Zaproszenie wysłane ponownie. |

## Acceptance criteria

- [ ] `add_team_with_link_request` creates the entry with `added_for_link` and a pending request in one call, and a refused request leaves no entry (pgTAP).
- [ ] Cancel in a `PLANNED` league removes the entry (pgTAP).
- [ ] Decline sets `link_declined_at` and keeps the entry; renew clears it and creates a pending request (pgTAP).
- [ ] A declined entry is not counted by `league_start_conditions_met`, is refused in `generate_league_schedule` with `team_declined`, and is deleted when the schedule is generated (pgTAP).
- [ ] When the league leaves `PLANNED` (cron, match trigger or manual transition), its declined entries are deleted, and the other entries are not touched (pgTAP).
- [ ] An entry typed by name, and an entry of a league that is not `PLANNED`, keep the old behaviour on cancel and decline (pgTAP).
- [ ] Clients cannot write `added_for_link` or `link_declined_at` (pgTAP column privileges).
- [ ] The Teams tab shows a declined entry red with `teamLinkDeclinedNote`. Owner and admin see "Renew invitation"; a viewer sees the note only (widget test).
- [ ] Schedule generation in the app and the start readiness ignore declined entries (controller and domain tests).
- [ ] Both ARB files carry the keys.

## Tests to write

- `supabase/tests/team_invitation_entry.test.sql` (new)
- `test/controllers/team_form_controller_test.dart` (extended)
- `test/controllers/teams_controller_test.dart` (extended)
- `test/pages/league/teams_tab_links_test.dart`, `test/pages/league/team_card_test.dart` (extended)
- `test/domain/league_rules_start_date_test.dart` (extended: start readiness)
- `test/services/supabase/supabase_team_link_service_test.dart`, `test/services/supabase_schedule_service_test.dart` (extended)

## Open questions

1. Can the manager who declined accept later without a renewal? Default: no. Their request is closed, and only the league owner or admin renews it.
2. Should a pending (unanswered) invitation also be left out of the schedule? Default: no, as today. If the owner wants it, it is the same rule as for a declined entry, extended to pending ones.

## Done when

The standard checklist. On the test site:

- picking a team and then "Cancel request" leaves no entry;
- a declined invitation shows a red card with "Renew invitation";
- generating the schedule removes the declined entry and builds the schedule without it.
