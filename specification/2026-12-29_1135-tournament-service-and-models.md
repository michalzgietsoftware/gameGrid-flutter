# S152 Tournament service, models and fakes

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S152

**Depends on:** `2026-12-29_1105-tournament-groups-domain.md`, `2026-12-29_1110-group-ranking-and-qualification-domain.md`, `2026-12-29_1115-knockout-bracket-domain.md`, `2026-12-29_1120-one-day-timetable-domain.md`, `2026-12-29_1130-tournament-rpcs-and-advancement.md`

## TLDR

The Flutter access layer for tournaments: models for the format, stages, groups and bracket nodes, a `TournamentService` interface returning `Result<T>` with its Supabase implementation (reads of the new tables, calls of the S151 RPCs) and a fake for controller tests, plus the mapping of the S151 error codes to `AppError` conflict kinds with EN and PL messages. `League` gets its `format`.

## Goal

1. Models with `fromJson` / `toJson`: `CompetitionFormat`, `LeagueStage`, `LeagueGroup` (with team ids, pot, manual rank), `BracketNodeRow`.
2. `TournamentService` interface and `SupabaseTournamentService`.
3. `FakeTournamentService` in `test/fakes/`.
4. Error mapping in `error_mapper.dart`.

## Non-goals

- No UI and no controllers (S154, S155, S156).
- No change to `MatchService`: knockout and group matches are ordinary matches; `Match` only gains nullable `stageId`, `groupId`, `court`.

## Legacy behaviour reference

NEW. Pattern: `team_link_service.dart` (RPC wrappers, Result, fake).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/tournament.dart` | create | `CompetitionFormat`, `LeagueStage`, `LeagueGroup`, `BracketNodeRow`, `TournamentSnapshot` |
| `lib/models/league.dart`, `lib/models/match.dart` | change | `format`; `stageId`, `groupId`, `court` |
| `lib/services/tournament_service.dart` | create | interface |
| `lib/services/supabase/supabase_tournament_service.dart` | create | implementation |
| `lib/services/error_mapper.dart`, `lib/domain/app_error.dart` | change | new conflict kinds |
| `test/fakes/fake_tournament_service.dart` | create | fake |
| `test/models/tournament_test.dart`, `test/services/supabase/supabase_tournament_service_test.dart`, `test/services/error_mapper_test.dart` | create / change | tests |
| `lib/services/CLAUDE.md`, `lib/models/` map in `CLAUDE.md`, `test/CLAUDE.md` | change | docs rule |

## Service API

```dart
abstract interface class TournamentService {
  Future<Result<TournamentSnapshot>> load(String leagueId); // stages, groups, nodes (no matches)
  Future<Result<void>> configureStage(String leagueId, StageKind kind, StageSettings settings);
  Future<Result<void>> removeStage(String leagueId, StageKind kind);
  Future<Result<List<LeagueGroup>>> drawGroups(String leagueId, int groupCount, Set<String> seeded); // redraw in S161
  Future<Result<List<String>>> drawSeeding(String leagueId, Set<String> protectedTeams); // redraw in S161
  Future<Result<int>> generateGroupSchedule(String leagueId, List<PlannedMatch> matches);
  Future<Result<void>> setManualRanks(String leagueId, Map<String, int> ranks);
  Future<Result<void>> generateBracket(String leagueId, Bracket bracket, List<PlannedNode> plan);
  Future<Result<void>> deleteBracket(String leagueId);
}
```

`LeagueService.create` gains an optional `format` (default `league`) and, for tournaments, `StageSettings` for the first stage, so the create dialog makes one call (or two calls wrapped by the controller: documented in Backtrack if so).

## Controller API

None.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `conflictGroupStageLocked` | Group results are locked because the knockout bracket exists. | Wyniki grup są zablokowane, bo drabinka już powstała. |
| `conflictKnockoutResultLocked` | This result can no longer change: the next match has started. | Tego wyniku nie można już zmienić: kolejny mecz się rozpoczął. |
| `conflictKnockoutStarted` | The bracket cannot be removed: a knockout match has started. | Nie można usunąć drabinki: mecz fazy pucharowej już się rozpoczął. |
| `conflictStageNotReady` | Finish all group matches first. | Najpierw zakończ wszystkie mecze grupowe. |
| `conflictGroupsInvalid` | This group count does not fit the number of teams. | Ta liczba grup nie pasuje do liczby drużyn. |
| `conflictAlreadyDrawn` | The draw has already taken place. | Losowanie już się odbyło. |
| `conflictTournamentTeamsFrozen` | Teams cannot change after the draw. | Po losowaniu nie można zmieniać drużyn. |
| `conflictLeagueFormatLocked` | The format can change only before the schedule exists. | Format można zmienić tylko przed utworzeniem terminarza. |

## Acceptance criteria

- [ ] Every S151 error code maps to one conflict kind with the message above (EN and PL); unknown codes keep the generic mapping.
- [ ] `load` returns an empty snapshot for a `league` without a playoff.
- [ ] JSON round-trip tests for every model; `League.fromJson` without `format` (old cache, old view) defaults to `league`.
- [ ] `FakeTournamentService` records calls and can be told to fail with each conflict kind.
- [ ] `lib/services/` is still the only place importing `supabase_flutter` (existing test).

## Tests to write

- `test/models/tournament_test.dart`
- `test/services/supabase/supabase_tournament_service_test.dart`
- `test/services/error_mapper_test.dart` (extended)

## Open questions

None.

## Done when

- [ ] `flutter analyze` clean, `flutter test` green with the tests above
- [ ] Strings in both ARB files, `flutter gen-l10n` run
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
