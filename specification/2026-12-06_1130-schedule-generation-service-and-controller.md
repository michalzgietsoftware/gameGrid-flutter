# S31 Schedule generation service and controller

**Status:** Draft | **Release:** v0.4.0 Teams & Schedule | **ID:** S31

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

- [ ] Teams < 4 -> `Conflict(notEnoughTeams)`; > 30 -> `Conflict(tooManyTeams)`; any FINISHED match -> `Conflict(scheduleAlreadyStarted)`.
- [ ] Payload rows `{league_id, home_team_id, away_team_id, scheduled_at}` (ISO UTC); RPC result `(success, matches_created, error_message)` mapped: `success=false` -> `Unknown(error_message)`.
- [ ] Returns the number of matches created (`n*(n-1)`).
- [ ] RPC runs atomically (delete SCHEDULED then insert) - never emulate with two client calls.
- [ ] A non-owner call is rejected by the database (RLS); asserted by pgTAP `supabase/tests/schedule_generation.test.sql`, the client only maps the error (`Forbidden`/`NotFound`) in `supabase_schedule_service_test.dart`.

## Tests to write

- `test/services/supabase_schedule_service_test.dart`: preconditions, payload shape, RPC mapping
- `test/controllers/schedule_controller_test.dart`: busy flag, success, conflicts

## Open questions

- Q-07 is CLOSED by the squashed migrations: `generate_league_schedule` is SECURITY INVOKER with a pinned `search_path`, RLS enforces ownership, `league_id` inside the JSON is ignored (rows go into `p_league_id`), EXECUTE is revoked from PUBLIC/anon. Covered by pgTAP `supabase/tests/schedule_generation.test.sql` (no hardening spec needed). Record: `docs/decisions/0007-security-gaps-closed-by-squashed-migrations.md`.
- Should regeneration over an existing schedule require a confirm dialog? Old app had none and silently replaced SCHEDULED matches.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
