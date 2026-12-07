# lib/domain/ - pure Dart rules

**Responsibility:** business rules with no Flutter, no Supabase, no I/O: standings calculation, round-robin schedule generation, set / match score validation.

## File map

```
result.dart    - sealed Result<T>: Ok<T> / Err<T>; when, map, valueOrNull
app_error.dart - sealed AppError: Unauthenticated, Forbidden, NotFound, Conflict(ConflictKind), Validation, Network, Unknown; enum ConflictKind
app_env.dart  - enum AppEnv { local, integration, prod } (parsed from ENV_NAME by services/app_config.dart)
feature_flags.dart - FeatureFlags: four compile-time flags; FeatureFlags.forEnv(AppEnv?) (null = unknown env = all off)
validators/auth_validators.dart - AuthFieldError {emailRequired, emailInvalid, passwordRequired, currentPasswordRequired, passwordTooShort, confirmRequired, passwordsMismatch} and AuthValidators: email (zod email() rule), loginPassword (required, no min length, decision 0005), currentPassword (required, S16), password (register: required, then min 8), confirmPassword(password, confirm) (required, then equal); typed errors, pages map them to l10n
build_info.dart - BuildInfo(version, envName): parses the `git describe` string (tag, commitsAhead, shortSha, dirty) and the footer label; `unknown` when empty
```

Planned: standings.dart, schedule_generator.dart, set_score_validator.dart (the TypeScript originals live in the legacy project under `docs/legacy/`).

## Who calls whom

Controllers -> domain. Domain imports only `dart:*` and `lib/models/`. `Result` and `AppError` are the shared vocabulary; services and controllers import them from here. Nothing in domain imports `package:flutter` or `package:supabase_flutter`.

## Invariants

- Pure functions / immutable value objects; deterministic (inject the clock or random source).
- The database also enforces key rules (constraints, RLS); domain code is for fast client feedback and display, never the only guard.
- Must stay 100% unit-testable without a widget tester.

## Where new behaviour goes

Any rule that can be expressed as input -> output without I/O. Add the test in test/domain in the same PR.

Size: soft limit ~400 LOC per file; split by rule family.
