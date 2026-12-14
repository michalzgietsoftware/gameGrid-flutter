# S24 League version (optimistic concurrency) handling

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S24

**Depends on:** `2026-12-06_1025-league-model-and-service.md`, `2026-12-06_1050-archive-and-delete-league.md`

## TLDR

NEW work (the old app never used it): carry `leagues.version` in the model, make `archive` a compare-and-set on `version`, and handle a `versionMismatch` conflict by reloading and showing a message. The existing RPC `transition_league_status_safe` is wrapped for future owner-driven transitions but not exposed in UI.

## Goal

Make concurrent edits (cron or DB trigger flipping the status while a user acts on stale data) fail safely instead of silently overwriting.

## Non-goals

- No manual status transitions in UI.
- No generic version handling for teams/matches (they have no version column).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- RULE-LIFECYCLE (version trigger, `transition_league_status_safe`), Q-03.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/league.dart` | change | `version` field (int) |
| `lib/services/league_service.dart` | change | `archive(League l)` takes the loaded version; add `transitionStatus(String id, int expectedVersion, LeagueStatus to)` |
| `lib/services/supabase/supabase_league_service.dart` | change | archive = `update ... eq('id').eq('version', v)`; zero rows -> `Conflict(versionMismatch)`; RPC wrapper maps `(success,new_version,error_message)` |
| `lib/controllers/league_actions_controller.dart` | change | on `versionMismatch` reload league list and show 'League was updated elsewhere, please retry' |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `conflictVersionMismatch` | This league was changed elsewhere. The list was refreshed, please try again. | Liga została zmieniona gdzie indziej. Odświeżyliśmy listę, spróbuj ponownie. |

## Design notes

**Decision (2026-12-06, owner):** move to v0.8.0, when several members (owner/admin) can edit the same league concurrently. Record: `docs/decisions/0006-optional-extras-scope.md`.

## Acceptance criteria

- [x] `archive` with a stale version returns `Conflict(versionMismatch)` and does not write.
- [x] RPC wrapper maps `'Version mismatch...'` to `versionMismatch`, `'already in target status'` and backward transitions to `invalidStatusTransition`.
- [x] After a mismatch the dashboard is refreshed automatically.

## Tests to write

- `test/services/supabase_league_service_version_test.dart`: mismatch and RPC mapping
- `test/controllers/league_actions_version_test.dart`: reload on mismatch

## Open questions

None. Resolved 2026-12-06: deferred to v0.8.0 (co-editors). With a single owner the risk is low, so it is not part of parity. It needs no new dependency on the RBAC specs, but it is scheduled after S58 (league members service) so that the conflict message can name the other editor if wanted.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One PR for this spec only

## Backtrack

Deviations from this spec, recorded during implementation (generator iteration 1):

1. **`archive` signature.** The table says `archive(League l)`. The dashboard holds a `LeagueSummary`, not a `League`, so the signature is `archive(String leagueId, int expectedVersion)`. The status check (PLANNED refused) stays in the service.
2. **`LeagueSummary.version`.** The dashboard needs the version, so `LeagueSummary` gained a required `version` field and the list projection (`listMine`) selects `version`. `League.version` already existed.
3. **`transitionStatus` return type.** It returns `Result<int>` (the new version), not `Result<void>`, so a caller can keep its version in step.
4. **Telling "gone" from "changed".** After the compare-and-set writes no row, the service reads `version` by id and owner: no row is NotFound, a different version is `Conflict(versionMismatch)`, the same version is `Conflict(leagueStateForbidsArchive)` (the status refused it). The PATCH itself still writes nothing when the version is stale.
5. **Reload hook.** `LeagueActionsController` has no list of its own, so it takes an optional `onVersionMismatch` callback. The dashboard wires it to `DashboardController.refresh()`. The mismatch message reaches the user through the existing snackbar path (`appErrorMessage`).
6. **Extra l10n key.** `conflictInvalidStatusTransition` (EN and PL) was added, so `invalidStatusTransition` has its own text instead of the generic conflict text. `conflictVersionMismatch` is as specified.
7. **Known bug, not fixed (S56).** `transitionStatus` to `FINISHED` uses the RPC default `p_finished_at` (now()). For a league whose start date is in the future this violates `leagues_dates_logical`. The wrapper does not guard it. FINISHED transitions are not exposed in the UI, so the bug is unreachable from the app today. Fix it before any UI uses the wrapper for FINISHED.
8. **Owner-only archive.** The trigger `leagues_guard_owner_fields` refuses `archived_at` changes by a non-owner (42501 `league_archive_owner_only`). The service already filters by `user_id`, and the 42501 maps to Forbidden through `mapError`. A non-owner admin never reaches the guard: the `user_id` filter of the PATCH gives zero rows, the follow-up read filters by `user_id` too, so that caller gets NotFound. The Forbidden mapping only applies if the filter is relaxed later.
9. **Fakes.** `FakeLeagueService.archive` now takes `expectedVersion` and bumps the version on write, as the trigger does. It gained `transitionStatus` and a `transitionError` field.
9. **Review notes (minor, left on purpose).** In `lib/l10n/app_en.arb` the new keys `conflictVersionMismatch` and `conflictInvalidStatusTransition` sit between `conflictArchivePlanned` and its `@` metadata block. The JSON is valid and `flutter gen-l10n` is clean; the order is cosmetic and can be tidied the next time the file is touched.
