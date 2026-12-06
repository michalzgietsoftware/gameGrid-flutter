# S04 Result<T> and AppError types

**Status:** Draft | **Release:** v0.1.0 Foundation | **ID:** S04

**Depends on:** none

## TLDR

Add a tiny sealed `Result<T>` (`Ok`/`Err`) and a sealed `AppError` hierarchy plus a mapper from `PostgrestException`, `AuthException`, network and Postgres error codes. Services return `Result`; controllers never see raw Supabase exceptions.

## Goal

Replace the old class-per-error file (`errors.ts`) and HTTP status mapping with one typed error vocabulary so that UI code can switch exhaustively.

## Non-goals

- No UI rendering of errors (S07 `ErrorView`, S52).
- No retry policy.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- `reference-code/services/errors.ts` (LeagueNotFoundError, TeamAlreadyExistsError, LeagueStateError, NotEnoughTeamsError, TooManyTeamsError, ScheduleAlreadyStartedError, MatchNotFoundError, FeatureDisabledError, InvalidParameterError)
- Section 6 common status codes 400/401/404/409/500.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/result.dart` | create | `sealed class Result<T>`, `Ok<T>`, `Err<T>`, helpers `when`, `map`, `valueOrNull` |
| `lib/domain/app_error.dart` | create | `sealed class AppError` with subtypes below |
| `lib/services/error_mapper.dart` | create | `AppError mapError(Object e, StackTrace st)` |

## Service API

```dart
sealed class Result<T> { const Result(); }
final class Ok<T> extends Result<T> { const Ok(this.value); final T value; }
final class Err<T> extends Result<T> { const Err(this.error); final AppError error; }
```

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] `AppError` subtypes: `Unauthenticated`, `Forbidden`, `NotFound`, `Conflict(ConflictKind kind)`, `Validation(Map<String,String> fieldErrors, String? message)`, `Network`, `Unknown(Object cause)`.
- [ ] `ConflictKind` enum covers: `duplicateTeamName`, `leagueStateForbidsTeamChange`, `leagueStateForbidsDelete`, `leagueStateForbidsArchive`, `notEnoughTeams`, `tooManyTeams`, `scheduleAlreadyStarted`, `versionMismatch`, `invalidStatusTransition`.
- [ ] Mapper: Postgres `23505` -> `Conflict`; `42501` and RLS rejections -> `Forbidden`; `PGRST116` (no rows) -> `NotFound`; `P0001` (raise exception from triggers such as `validate_set_scores`) -> `Validation(message)`; `AuthException` 400/422 -> `Validation`, 401/403 -> `Unauthenticated`; `SocketException`/`ClientException`/`TimeoutException` -> `Network`; anything else -> `Unknown`.
- [ ] `Result` has no dependency on Flutter or Supabase (pure Dart in `lib/domain/`).

## Tests to write

- `test/domain/result_test.dart`: map/when behaviour
- `test/services/error_mapper_test.dart`: table-driven: each exception/code to expected `AppError`

## Open questions

- Old API returned HTTP 500 for trigger exceptions (set score violations). Mapping `P0001` to `Validation` is a deliberate improvement; confirm.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
