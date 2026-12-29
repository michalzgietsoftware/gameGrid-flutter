# S140 Team invitation to a league: cancel removes the entry, decline marks it

**Status:** Done | **Release:** v0.9.1 Team editor polish and account roles | **ID:** S140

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

- [x] `add_team_with_link_request` creates the entry with `added_for_link` and a pending request in one call, and a refused request leaves no entry (pgTAP).
- [x] Cancel in a `PLANNED` league removes the entry (pgTAP).
- [x] Decline sets `link_declined_at` and keeps the entry; renew clears it and creates a pending request (pgTAP).
- [x] A declined entry is not counted by `league_start_conditions_met`, is refused in `generate_league_schedule` with `team_declined`, and is deleted when the schedule is generated (pgTAP).
- [x] When the league leaves `PLANNED` (cron, match trigger or manual transition), its declined entries are deleted, and the other entries are not touched (pgTAP).
- [x] An entry typed by name, and an entry of a league that is not `PLANNED`, keep the old behaviour on cancel and decline (pgTAP).
- [x] Clients cannot write `added_for_link` or `link_declined_at` (pgTAP column privileges).
- [x] The Teams tab shows a declined entry red with `teamLinkDeclinedNote`. Owner and admin see "Renew invitation"; a viewer sees the note only (widget test).
- [x] Schedule generation in the app and the start readiness ignore declined entries (controller and domain tests).
- [x] Both ARB files carry the keys.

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

## Backtrack

Slice A (backend SQL, migration `20261228120000_team_invitation_entry.sql`, pgTAP `team_invitation_entry.test.sql`):

- **Declined entries that a match uses are kept.** Design notes say the declined entries are deleted when the schedule is generated or the league leaves `PLANNED`. The match foreign keys have no `ON DELETE` action (`matches.home_team_id`, `away_team_id`), so a delete of such an entry would raise and abort the whole transition (cron, match trigger, manual). Both the generator and the status trigger therefore delete only the declined entries that no match references. A declined entry that a match still uses stays declined, and its league can still start (pgTAP section 6, "eight").
- **Name rules and the duplicate check run in SQL.** Design notes say `add_team_with_link_request` applies "the same checks as adding an entry (name rules, duplicate name)". Before this change those checks lived only in the client (`validateTeamName`, `SupabaseTeamService.add`). The RPC is now the only write path of the entry with its request, so it checks the trimmed name (1 to 100 characters, as `maxTeamNameLength`) and an exact name match in the league itself. Error codes: `team_name_required`, `team_name_too_long`, `duplicate_team_name` (P0001), `league_not_planned` (42501), `league_not_found` (P0002). Slice B maps them.
- **Renew checks the profile.** `request_team_link` on a declined entry raises `team_profile_mismatch` (P0001) when the passed profile is not the profile of the entry's declined request (latest `declined` row). The design says "for the same profile"; the check makes it enforced in SQL. pgTAP: a renew with another profile is refused and the decline mark stays.
- **Cancel removes the request row too.** The entry's `team_link_requests` rows go with it (`team_id on delete cascade`), so the `revoked` status returned by `revoke_team_link_request` is not kept after an added entry is removed.
- **Column privileges are column lists, not "no grant".** The table-level insert and update grants of `anon` and `authenticated` are replaced by a column list that has every column except `added_for_link` and `link_declined_at` (`team_profile_id` stays as it was, guarded by its own trigger). The same list is given to both roles so that an RLS-filtered write keeps its outcome (the S57 matrix depends on it). Clients get 42501 for the two new columns.
- **The status trigger is security definer.** The delete must not depend on the caller's RLS (a manual transition by an owner or a match write by a referee). `search_path` is empty and every name qualified.
- **Helper grants.** `team_is_declined(teams)` is executable by `authenticated` and `service_role` only (`league_start_conditions_met` and the generator call it as invoker).

Slice B (Dart: model, services, controllers, pages, l10n, fakes, tests):

- **`TeamLinkService.declinedForLeague(leagueId)` added.** The renewal needs the profile of the declined request, and the `Team` row carries none (a declined entry is unlinked). The Teams tab reads the declined requests of the league (`team_link_requests`, status `declined`, RLS: owner and admin) next to the pending ones. Not in the spec's service API.
- **The failed-link path is gone.** A suggestion pick is one `addTeamWithLinkRequest` call, so a refused request saves nothing. `TeamLinkOutcome.failed`, `TeamFormController.linkError`, the dialog's link-failure text and the `teamLinkRequestFailed` key (both ARB files) are removed as dead code. A refused pick shows the banner error (or the duplicate name error) and keeps the form open.
- **The team count is passed in, the domain is unchanged.** `StartReadiness` and `LeagueRules.startReadiness` keep their `teamCount` argument. The pages pass `TeamsController.activeTeamCount` (teams without a declined invitation) to the start readiness, the schedule section and the schedule options. `lib/domain/start_readiness.dart` and `test/domain/league_rules_start_date_test.dart` are not changed; the count is tested in `teams_controller_test.dart`.
- **`test/fakes/fake_schedule_service.dart` is not changed.** The fake receives no team list; the declined filter is in `SupabaseScheduleService._teamIds`, tested in `supabase_schedule_service_test.dart`.
- **Cancel of an added entry asks first.** The spec says the cancel confirmation says the team will be removed. It is a confirm dialog (`teamLinkRevokeRemoveConfirm`) for entries with `addedForLink`; other pending entries are cancelled at once, as before.
- **Error mapping by message.** `team_name_required` and `team_name_too_long` map to `Validation({name: required|tooLong})`, `duplicate_team_name` to `Conflict(duplicateTeamName)`, `league_not_planned` to `Conflict(leagueStateForbidsTeamChange)` (it was a plain Forbidden before), `team_declined` and `team_profile_mismatch` to `Conflict(businessRuleViolation)`. `league_not_found` keeps the existing P0002 mapping (NotFound).

Iteration 2 (verifier fixes, migration `20261228120000_team_invitation_entry.sql` edited in place, not applied anywhere yet):

- **The generator's declined rule is a PLANNED rule.** `generate_league_schedule` checks `team_declined` and deletes the declined entries only while the league is PLANNED. In a STARTED or FINISHED league it neither refuses a declined team the client sends nor deletes declined entries. Without this, regenerating a started league whose declined entry only a SCHEDULED match used failed: the replaced matches left the entry unreferenced, and the delete hit the PLANNED guard (`league_not_planned`), which the handler turned into `success = false`. The Dart side leaves declined entries out of the pairs, so the client never sends one in practice. pgTAP: regenerate a STARTED league succeeds; a declined team sent in a STARTED league is scheduled, not refused; the entry stays.
- **An accepted entry loses its invitation flag.** `respond_team_link` with `p_accept = true` clears `added_for_link` in the same RPC write as `team_profile_id` (not only the no-manager path). Otherwise a later unlink and re-request would make a cancel delete the entry and a decline mark it declined. pgTAP: accept in a PLANNED and in a STARTED league clears the flag; after an unlink and a new request, cancel keeps the entry.
- **`guard_team_league_planned` exempts the flag.** The S94 link-only exemption now compares every column except `team_profile_id` and `added_for_link`, so the accept (one RPC write, flag on) passes in every league status, as the accept always did. Clients still cannot write the flag (column grants), and the exemption still needs the RPC flag or the profile cascade.
