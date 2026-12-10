# S31 Schedule generation service and controller

**Status:** Done | **Release:** v0.4.0 Teams & Schedule | **ID:** S31

**Depends on:** `2026-12-06_1125-schedule-generator-domain.md`, `2026-12-06_1100-team-model-and-service.md`, `2026-12-06_1025-league-model-and-service.md`

## TLDR

`ScheduleService.generate(leagueId)` performs the old preconditions (4..30 teams, no FINISHED match), builds drafts with the domain (S30) and calls the RPC `generate_league_schedule`. `ScheduleController` exposes busy/result state to the UI.

## Goal

Equivalent of `POST /api/leagues/:id/schedule`.

## Non-goals

- No UI (S32).
- No change to the SQL function in this spec (see open question).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- API-SCHEDULE-GENERATE, Q-07 (closed by the squashed migrations), `reference-code/services/schedule.service.ts`, `reference-code/sql/20251018120000_create_schedule_generation_function.sql`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/services/schedule_service.dart` | create | interface |
| `lib/services/supabase/supabase_schedule_service.dart` | create | impl: fetch league (start_date), fetch team ids ordered by id, count finished matches, rpc |
| `lib/controllers/schedule_controller.dart` | create | `generate()` and result |
| `test/fakes/fake_schedule_service.dart` | create | fake |

## Service API

```dart
abstract class ScheduleService {
  Future<Result<int>> generate(String leagueId); // matches created
}
```

## Controller API

```dart
class ScheduleController extends ChangeNotifier {
  bool get isGenerating; AppError? get error; int? get lastCreated;
  Future<Result<int>> generate(String leagueId);
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `conflictNotEnoughTeams` | At least 4 teams are required. | Wymagane są co najmniej 4 drużyny. |
| `conflictTooManyTeams` | At most 30 teams are supported. | Obsługiwanych jest maksymalnie 30 drużyn. |
| `conflictScheduleStarted` | Cannot regenerate schedule: league has finished matches. | Nie można ponownie wygenerować terminarza: są rozegrane mecze. |

## Acceptance criteria

- [x] Teams < 4 -> `Conflict(notEnoughTeams)`; > 30 -> `Conflict(tooManyTeams)`; any FINISHED match -> `Conflict(scheduleAlreadyStarted)`.
- [x] Payload rows `{league_id, home_team_id, away_team_id, scheduled_at}` (ISO UTC); RPC result `(success, matches_created, error_message)` mapped: `success=false` -> `Unknown(error_message)`.
- [x] Returns the number of matches created (`n*(n-1)`).
- [x] RPC runs atomically (delete SCHEDULED then insert) - never emulate with two client calls.
- [x] A non-owner call is rejected by the database (RLS); asserted by pgTAP `supabase/tests/schedule_generation.test.sql`, the client only maps the error (`Forbidden`/`NotFound`) in `supabase_schedule_service_test.dart`.

## Tests to write

- `test/services/supabase_schedule_service_test.dart`: preconditions, payload shape, RPC mapping
- `test/controllers/schedule_controller_test.dart`: busy flag, success, conflicts

## Open questions

- Q-07 is CLOSED by the squashed migrations: `generate_league_schedule` is SECURITY INVOKER with a pinned `search_path`, RLS enforces ownership, `league_id` inside the JSON is ignored (rows go into `p_league_id`), EXECUTE is revoked from PUBLIC/anon. Covered by pgTAP `supabase/tests/schedule_generation.test.sql` (no hardening spec needed). Record: `docs/decisions/0007-security-gaps-closed-by-squashed-migrations.md`.
- Should regeneration over an existing schedule require a confirm dialog? Old app had none and silently replaced SCHEDULED matches.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

1. **`app_error_message.dart` maps the three kinds to the new keys.** The spec did not list it. Without the mapping, `conflictNotEnoughTeams`, `conflictTooManyTeams` and `conflictScheduleStarted` would be unused and the kinds would show the generic `errorConflict` text. The switch arms were added and `test/components/app_error_message_test.dart` now covers the three kinds in EN and PL.
2. **Non-owner write is Forbidden, not Unknown.** The spec says `success = false` maps to `Unknown(error_message)`. The SQL function catches the RLS rejection of a non-owner write and returns `success = false` with the RLS message, so the message is the only signal. The client maps a message containing `row-level security` to `Forbidden` (as `error_mapper.dart` does for PostgREST errors); every other `success = false` is `Unknown(error_message)`.
3. **Injectable clock.** `SupabaseScheduleService` takes an optional `now` (default `DateTime.now`), so the dates are deterministic in tests. Not in the spec's contract.
4. **Double-call guard value.** `ScheduleController.generate` returns `Conflict(businessRuleViolation)` for a call while one is in flight, the same pattern as `TeamsController.remove` (S28). The spec did not name the value.
5. **Wiring.** `schedule` is a required field of `AppDependencies`, built in `app_bootstrap.dart`; `fakeDependencies` and `testAppDependencies` take `schedule`. Five test files that build `AppDependencies` directly (`profile_page_test`, `login_page_test`, `user_menu_test`, `app_top_bar_test`, `update_password_page_test`) got a `schedule: FakeScheduleService()` line.
6. **Team ids are read ordered by id on the server** (`order('id')`), as the legacy API does. The pairing order is therefore the id order from the database.
7. **Missing league is NotFound before the team count.** The league start date is read first (one `limit(1)` list), so a league that is missing or not visible to the caller gives NotFound without any other request. The spec only listed the order of the checks, so this is a choice made here.
8. **pgTAP file already existed.** `supabase/tests/schedule_generation.test.sql` was not written in this spec. No SQL change was made.
9. **Signature change for the owner's options (S84).** `ScheduleService.generate(leagueId)` is now `generate(leagueId, {required options})` and `ScheduleController.generate(leagueId)` is now `generate(leagueId, options)`. The service no longer reads `leagues.start_date` (the dates come from `ScheduleOptions`, S83 window); its first query only checks that the league exists (`select id`), so item 7 still holds. The `now` constructor parameter of `SupabaseScheduleService` was removed (no clock is used). Details: S84 Backtrack.

