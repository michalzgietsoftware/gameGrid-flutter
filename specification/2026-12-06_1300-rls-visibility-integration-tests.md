# S49 RLS and visibility integration tests against a real Supabase

**Status:** Draft | **Release:** v0.7.0 Parity hardening (e2e, polish, cutover) | **ID:** S49

**Depends on:** `2026-12-06_1225-public-match-service-and-anon-access.md`, `2026-12-06_1130-schedule-generation-service-and-controller.md`, `2026-12-06_1210-standings-controller-and-data-source.md`

## TLDR

Dart integration tests (tag `integration`) that run against `supabase start` with the repo's migrations and pin the security behaviour the client now relies on: RLS matrix, anonymous access, owner scoping, RPC permissions, view visibility, and standings parity (Dart domain vs SQL view).

## Goal

Prove from the Flutter client side what the database tests (pgTAP, `supabase/tests/`) already prove in SQL: RLS matrix as the client sees it, and standings parity.

## Non-goals

- Not a pgTAP suite (that is S57 in v0.8.0).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DB-RLS visibility matrix, Q-06 and Q-07 (both closed by the squashed migrations), Q-12, section 8.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `integration_test_db/rls_matrix_test.dart` | create | two users + anon; leagues/teams/matches read/write expectations |
| `integration_test_db/standings_parity_test.dart` | create | seeds finished matches, compares `computeStandings` to view output |
| `scripts/run_db_tests.sh` | create | `supabase start`, seed, `flutter test --tags integration` |
| `dart_test.yaml` | create | register tag `integration`, excluded from default run |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Anonymous: can read public league/teams/matches, cannot read private ones, cannot write anything.
- [ ] Authenticated user B: sees A's public league rows via PostgREST (documented), cannot update/delete them, cannot insert teams into them.
- [ ] Q-06 and Q-07 are closed by the squashed migrations and proven in SQL by `supabase/tests/standings.test.sql`, `supabase/tests/schedule_generation.test.sql`, `supabase/tests/rls_leagues.test.sql` and `supabase/tests/rls_matches.test.sql`; this spec adds no duplicate tests for them, only a client-side smoke (anon `select` on `league_standings` of a private league returns no rows through the real client).
- [ ] Dart standings equal view standings for the seeded league.

## Tests to write

- `integration_test_db/*`: the files above

## Open questions

None. Q-06/Q-07 were fixed in the squashed migrations (decision 2026-12-06, `docs/decisions/0007-security-gaps-closed-by-squashed-migrations.md`); no hardening migration is needed in v0.7.0.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
