# S24 League version (optimistic concurrency) handling

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S24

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

- [ ] `archive` with a stale version returns `Conflict(versionMismatch)` and does not write.
- [ ] RPC wrapper maps `'Version mismatch...'` to `versionMismatch`, `'already in target status'` and backward transitions to `invalidStatusTransition`.
- [ ] After a mismatch the dashboard is refreshed automatically.

## Tests to write

- `test/services/supabase_league_service_version_test.dart`: mismatch and RPC mapping
- `test/controllers/league_actions_version_test.dart`: reload on mismatch

## Open questions

None. Resolved 2026-12-06: deferred to v0.8.0 (co-editors). With a single owner the risk is low, so it is not part of parity. It needs no new dependency on the RBAC specs, but it is scheduled after S58 (league members service) so that the conflict message can name the other editor if wanted.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
