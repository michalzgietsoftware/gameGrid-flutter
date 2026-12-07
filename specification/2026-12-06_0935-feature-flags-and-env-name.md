# S08 Feature flags (compile-time) and environment name

**Status:** Done | **Release:** v0.1.0 Foundation | **ID:** S08

**Depends on:** `2026-12-06_0910-supabase-bootstrap-and-app-config.md`

## TLDR

Port `src/features/flags.ts` to a pure-Dart `FeatureFlags` selected by `ENV_NAME`. Decided 2026-12-06: `league.lifecycle` and `match.detailPages` are ON in every environment (they were OFF in the old production).

## Goal

Keep the same four flags available so a risky screen can be hidden per environment, with explicit defaults.

## Non-goals

- No remote config / runtime toggling.
- No flags for new screens (public league page has its own decision in S45).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 5 flag table; Q-01.
- `reference-code/flags.ts`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/feature_flags.dart` | create | `FeatureFlags({registerAccount, deleteLeague, lifecycle, detailPages})`, `FeatureFlags.forEnv(AppEnv?)` (null = unknown env) |
| `lib/domain/app_env.dart` | create | `AppEnv` enum moved here from `lib/services/app_config.dart` so domain does not import services |
| `lib/app_dependencies.dart` | change | expose `flags` |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

**Decision (2026-12-06, owner):** lifecycle UI and match detail pages are ON everywhere (flags default `true`). The old production had both OFF; the DB trigger and cron already drive league status and match pages are public by design. S50 records this as an approved deviation. Record: `docs/decisions/0003-feature-flags-default-on.md`.

**Implementation note:** `AppEnv` moved to `lib/domain/app_env.dart` (services import it, domain never imports services). `forEnv` takes `AppEnv?` because `AppConfig.env` is null for an unknown `ENV_NAME`, and that case must yield all flags off.

## Acceptance criteria

- [x] Defaults follow the old table for `local` and `integration` (all on).
- [x] `lifecycle` and `detailPages` default to `true` in `local`, `integration` and `prod` (decision 2026-12-06, see Design notes).
- [x] Unknown env name -> all flags off (old behaviour).

## Tests to write

- `test/domain/feature_flags_test.dart`: table: env x flag

## Open questions

None. Resolved 2026-12-06 (see Design notes).

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/CLAUDE.md`; this repo uses CLAUDE.md, not AGENTS.md) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
