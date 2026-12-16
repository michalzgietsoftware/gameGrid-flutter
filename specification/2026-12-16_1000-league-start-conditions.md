# S132 A league starts only when its start conditions are met

**Status:** Draft | **Release:** v0.8.1 Teams core | **ID:** S132

**Depends on:** `2026-12-06_1146-lifecycle-trigger-edge-cases.md`, `2026-12-06_1045-league-lifecycle-rules-domain.md`

## TLDR

Production report (owner, 2026-12-16): a league with start date 2026-12-10 and no teams was shown as started, and teams can no longer be added (teams are frozen once the status is not PLANNED). The cause is the status logic: the daily cron `transition_planned_leagues_to_started()` and the match trigger `update_league_status_from_matches()` move PLANNED to STARTED as soon as `start_date <= current_date`, whatever the league contains. That was the legacy behaviour (kept for parity, S71). It is wrong: a league without teams and a schedule cannot start.

## Goal

1. A PLANNED league becomes STARTED only when the start date has been reached AND the start conditions are met: at least 4 teams and a generated schedule (at least one match).
2. Until it starts, the owner or an admin can change the start date. The league stays PLANNED and editable while it waits.
3. Leagues that already started without meeting the conditions go back to PLANNED, once, by migration.

## Non-goals

- No change to PLANNED to FINISHED, archive or delete rules.
- No automatic generation of a schedule.
- The S56 FINISHED future-start bug stays in its own follow-up.

## Behaviour

Database (new migration, never edit an applied one):

- Shared predicate `league_start_conditions_met(p_league_id)` (stable, `security invoker` so RLS still hides private leagues, `set search_path = ''`, REVOKE ALL from anon/authenticated then grant execute to authenticated and service_role; see Backtrack): `count(teams) >= 4 and exists (match)`. The 4 is the same constant the schedule generator uses (S30); keep one source in the SQL and name it in a comment.
- `transition_planned_leagues_to_started()` (cron) adds `and league_start_conditions_met(id)`.
- `update_league_status_from_matches()`: the PLANNED to STARTED step needs `(v_start_date <= current_date and conditions met) or v_has_finished`. Inserting the generated matches therefore starts a league whose date has already passed, in the same transaction.
- One-off repair in the same migration: `STARTED` leagues with no FINISHED match and not meeting the conditions (not archived) are set back to PLANNED (`updated_at = now()`). The number of rows is returned in a `raise notice`. FINISHED and archived leagues are untouched.
- Start date edit: owner and admin may update `start_date` only while the league is PLANNED. Today `leagues_update` allows them to update any column in any state; add a guard (trigger or the existing `leagues_guard_owner_fields` function): changing `start_date` of a non-PLANNED league raises a conflict. The guard must not block the status transitions themselves (they run as the trigger, not as a start-date edit).
- pgTAP: cron does not start a league with no teams, with 3 teams, with 4 teams and no matches; starts it with 4 teams and matches; generating the schedule on a past start date starts the league at once; repair migration case (a `STARTED` league without teams goes back to PLANNED, one with a FINISHED match stays STARTED); start date edit refused while STARTED/FINISHED, allowed while PLANNED, and refused for a viewer.

Flutter (`LeagueService`, controller, UI, l10n EN and PL):

- `LeagueService.updateStartDate(leagueId, DateTime)`: owner and admin, PLANNED only, returns the updated league; the DB guard error maps to the existing `ConflictKind.leagueStateForbidsTeamChange`-style conflict (add a dedicated kind and message if none fits).
- League header: an edit action for the start date (date picker, same validation as the create dialog: `league_validators.dart`), visible only while PLANNED and when `LeagueRules` allows it (new `canEditStartDate(league)` and `canEditStartDateAsRole`).
- League header notice while PLANNED and the start date is today or past: "Start date reached. The league starts when it has at least 4 teams and a schedule." with the missing items (teams n of 4, schedule missing). Dashboard card shows PLANNED as before (no new status).
- `LeagueRules.canGenerateSchedule` is unchanged.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_league_start_conditions.sql` | create | predicate, cron and trigger change, repair, start date guard |
| `supabase/tests/league_start_conditions.test.sql` | create | pgTAP cases above |
| `lib/domain/league_rules.dart` | change | `canEditStartDate`, role variant, start condition helper |
| `lib/services/league_service.dart`, `lib/services/supabase/supabase_league_service.dart` | change | `updateStartDate` |
| `lib/controllers/` (league detail) | change | edit flow, error mapping |
| `lib/pages/league/league_header.dart` + a small edit dialog | change/create | edit action and "waiting to start" notice |
| `lib/l10n/app_en.arb`, `app_pl.arb` | change | notice, dialog and error texts |
| `supabase/CLAUDE.md`, `lib/*/CLAUDE.md`, `test/CLAUDE.md`, `docs/rbac.md` if the matrix lists start date | change | docs rule |

## Acceptance criteria

- [x] A PLANNED league with a past start date and fewer than 4 teams or no matches stays PLANNED after the cron and after any match or team change; teams can still be added.
- [x] With 4 or more teams, generating the schedule on a past start date starts the league in the same transaction; with a future date it starts when the cron runs on that day. (pgTAP `league_start_conditions`)
- [x] The repair migration puts started-but-empty leagues back to PLANNED and leaves leagues with a FINISHED match alone (pgTAP; production check after the deploy on 2026-12-16: one league repaired, the owner's, rollback SQL in the PR).
- [x] Owner and admin change the start date while PLANNED; a viewer, and anyone after the league started, cannot (RLS or guard, pgTAP).
- [x] The header explains why a league past its start date is still PLANNED (EN and PL), and offers the date edit. (`league_start_date_page_test.dart` EN, `league_header_start_notice_pl_test.dart` PL)
- [x] Existing S71 behaviour for FINISHED and the day boundary (`start_date <= current_date`) is unchanged. (pgTAP `lifecycle`, fixtures extended, see Backtrack)

## Open points (defaults chosen, owner may change)

- Changing the start date after a schedule exists does not move the generated matches; the schedule keeps its own dates (S83/S30 window). Default: allowed, with a one-line hint in the dialog. If the owner wants the matches shifted or the edit blocked once a schedule exists, change the guard and this spec.
- `STARTED` leagues repaired to PLANNED are not announced to members (no e-mail).

## Backtrack

- Database slice (migration `20261216100000_league_start_conditions.sql`):
  - `supabase/tests/lifecycle.test.sql` (not in the Files table): its fixtures had fewer than 4 teams or no match where the old rule started a league. Added teams (L1 4 teams, L6 4 teams, L7 4 teams and a match, reset to PLANNED before the cron check so the cron is still what starts it). Assertions unchanged.
  - The start date guard raises SQLSTATE 42501 with message `league_start_date_locked`, not a new SQLSTATE. It mirrors `league_not_planned` of the team guard (same state-refusal family). The Flutter mapping matches on the message.
  - The guard is a separate trigger `leagues_guard_start_date` (BEFORE UPDATE OF start_date), not an extension of `guard_league_owner_fields`.
  - `league_start_conditions_met` is granted to `authenticated` and `service_role`, not only to what the policies need: the match trigger is SECURITY INVOKER (S71) and runs as the writer, and `generate_league_schedule` runs as the caller. PUBLIC and anon have no execute.
  - The 4-team constant lives in `LeagueRules.canGenerateSchedule` (Dart). The SQL generator `generate_league_schedule` does not check the count, so the SQL predicate is the only server-side 4. Noted in the migration comment.
  - The cron function's comment now names the conditions.
  - The repair is a DO block that prints the affected ids in a `raise notice`. The ids are not in the `Supabase deploy` log (`supabase db push` does not print server notices); after the deploy they were read from `leagues` (status PLANNED, past start date, `updated_at` after the deploy): one row, the owner's league.
  - The repair test is a copy of the migration's DO block, not a call to it (the migration runs once and has no function to call). The copy is kept identical by review; a change to one must change the other.
- Verifier follow-up (iteration 1):
  - `league_start_conditions_met` is SECURITY INVOKER, not security definer as written in Behaviour. A definer function leaked team and match counts of private leagues to any signed-in caller. Invoker keeps search_path ''; the grant to authenticated and service_role is unchanged. The cron and the repair run as postgres and see every row. The match trigger runs as the writer, who sees the league through RLS.
  - Caveat: a writer who cannot see all teams of a league gets false from the predicate. The status then stays PLANNED until the cron (it runs as postgres) starts the league. That is a delay, never a wrong start. pgTAP checks a signed-in non-member gets false for a private league with 4 teams and a match.
  - The start date guard also refuses a single UPDATE that changes status and start_date together on a PLANNED league (the new status must be PLANNED too). Status-only updates (the repair, the trigger) still pass. pgTAP checks the combined update is refused.

- Flutter slice (iteration 1):
  - The edit goes through a new `LeagueStartDateController` (`lib/controllers/league_start_date_controller.dart`), not `LeagueDetailController`, as `LeagueVisibilityController` does for `is_public`. It holds `isSaving` and returns the Result; the dialog keeps the error.
  - New `ConflictKind.leagueStateForbidsStartDateChange` with message `conflictStartDateLocked` (EN and PL). `SupabaseLeagueService.updateStartDate` matches the guard by message (42501 `league_start_date_locked`) before the generic 42501 mapping (Forbidden).
  - `updateStartDate` has no `user_id` filter (RLS `leagues_update` lets owner and admin change it). The other owner-scoped writes keep the filter. Caveat: `getMine` was owner-only, so an admin could not reach the page to edit (fixed by S133: `getMine` returns any member's league with `myRole`); the admin rule is in `LeagueRules` and the service only.
  - `LeagueRules.minTeams` (4) is the one Dart constant; `canGenerateSchedule` uses it. `StartReadiness` lives in `lib/domain/start_readiness.dart` and carries `planned` (needed by `isWaiting`, not in the listed fields).
  - "Date reached" compares the local calendar day of `start_date` with today. The database uses `current_date` (UTC on Supabase), so near midnight the notice and the cron can disagree by one day.
  - The notice uses the teams and matches the page already loads (`TeamsController`, `ScheduleListController`); it is not shown until both are ready. No new network call.
  - `LeagueDetailPage` used `SingleTickerProviderStateMixin`, but `_tabsFor` creates a second `TabController` when the tab count changes (viewer: 3 tabs, owner: 4). The page now uses `TickerProviderStateMixin`. Found by the new viewer test; the existing tests never loaded a viewer on the real page.
  - The edit icon is a plain 48 dp `IconButton` in the start date row (no height trick: a child's hit test only reaches inside its parent's bounds, so an overflowing target would not take taps near its edges). The row is therefore taller than a text line, which moves the header down and the teams tab with it.
  - a11y `textContrastGuideline` on the league page (`test/a11y/semantics_test.dart`): the taller header put the start date line and the teams-tab box on the bottom-right `AppBackdrop` swoosh, and the checker reported 1.06 and 1.22. Judged a checker false positive, not a product defect: the header text is `textSecondary` 4B5565, which is 5.78:1 on the light blend D7E2F7 the checker itself reports (the same reasoning as the S115 note on the private hint). Fix: the four league-page tab cases run on a 360x1000 surface, as the private-state case already did, so the header and the tab content sit above the swoosh. Every guideline assertion still runs for all four tabs; the fixture keeps its public league and one team. Rejected: a layout change for the edit control (any 48 dp target needs its own row, so the header grows either way) and skipping or weakening the check.

  - Day boundary (verifier, iteration 1): the database acts on `start_date <= current_date` in UTC, while the client says "reached" on the local calendar day. So the waiting notice can appear up to about a day before the cron or the match trigger would start the league (for an evening start in a UTC+ zone, or a local day ahead of UTC). No false notice when the conditions are met: a league with 4 teams and a schedule never shows the notice. No code change; the two clocks are kept as they are.

## Done when

- [ ] Acceptance criteria above all checked; roadmap row Done
- [ ] One PR for the database slice and one for the Flutter slice, both linking this spec
