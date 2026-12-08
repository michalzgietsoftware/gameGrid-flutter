# Error codes

How raw backend errors become `AppError` (`lib/domain/app_error.dart`) in `lib/services/error_mapper.dart`. Keep this table and the mapper in sync: a new mapped code means a new row here and a case in `test/services/error_mapper_test.dart`.

## Postgres / PostgREST (`PostgrestException.code`)

| Code | Meaning | `AppError` | Where it comes from |
|---|---|---|---|
| `23505` | `unique_violation`: a unique or primary key already exists | `Conflict(duplicateTeamName)` | Only primary keys today, the schema has NO unique constraint on team name (see TODO below) |
| `42501` | `insufficient_privilege`: RLS or grant rejected the statement | `Forbidden` | RLS policies, revoked grants |
| `PGRST116` | PostgREST: a single-row request (`.single()`) matched 0 or many rows | `NotFound` | `select ... .single()` on a missing id |
| `P0001` | `raise_exception`: PL/pgSQL `raise exception` with no custom SQLSTATE; the message is the text from the function | `Conflict(businessRuleViolation)` (server message dropped, never shown) | `validate_set_scores` (set score rules), `created_by`/`updated_by` audit triggers, other `raise exception` in migrations |
| message contains `row-level security` | RLS `with check` failure reported without a code | `Forbidden` | RLS policies |
| anything else | unexpected | `Unknown(cause)` | - |

## Supabase Auth (`AuthException.statusCode`)

| Status | `AppError` |
|---|---|
| 400, 422 | `Validation(message)` |
| 401 | `Unauthenticated` |
| 403 | `Forbidden` |
| other / missing | `Unknown(cause)` |

### Match result (S35, `SupabaseMatchService.submitResult` only)

Not mapped in `error_mapper.dart`: the service decides these before or around the write.

| Signal | `AppError` |
|---|---|
| Input fails the S34 checks (final score, set rules, tally vs final score) | `Validation` with field keys `homeScore`, `awayScore`, `setN` or `setScores`; no request is sent |
| Overwrite refused: `allowOverwrite` false and the stored match is FINISHED | `Conflict(resultAlreadySubmitted)` |
| Update matched no row (other league, unknown id, or hidden by RLS) | `NotFound` |
| `validate_set_scores` raises P0001 on the update | `Conflict(businessRuleViolation)` (mapper row above) |

### Sign-up duplicate email (S13, `SupabaseAuthService.signUp` only)

Mapped in the service, not in `error_mapper.dart`, because only sign-up has this meaning.

| Signal | `AppError` |
|---|---|
| `AuthException.code == 'user_already_exists'`, or the message contains `already registered` (case-insensitive) | `Conflict(emailAlreadyRegistered)` |
| Success response whose `user.identities` is an EMPTY list (not null): obfuscated success when email confirmation is on | `Conflict(emailAlreadyRegistered)` |

The last row is unverified against the live project (S10 open question, see the S13 Backtrack).

## Transport

| Exception | `AppError` |
|---|---|
| `TimeoutException`, `SocketException`, `ClientException` (matched by `toString()` prefix, see mapper comment) | `Network` |

## TODO

- `ConflictKind` has thirteen values (incl. `businessRuleViolation` for `P0001` and `resultAlreadySubmitted` from S35) but `23505` maps to `duplicateTeamName` only. When a unique constraint is added (team name per league, invitation, ...), map by constraint name (`PostgrestException.details` / `message` contains it), not by code alone.
