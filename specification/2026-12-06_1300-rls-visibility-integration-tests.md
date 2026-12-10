# S49 RLS and visibility integration tests against a real Supabase

**Status:** Done | **Release:** v0.7.0 Parity hardening (e2e, polish, cutover) | **ID:** S49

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

- [x] Anonymous: can read public league/teams/matches, cannot read private ones, cannot write anything. (run 2026-12-09, 17/17 pass)
- [x] Authenticated user B: sees A's public league rows via PostgREST (documented), cannot update/delete them, cannot insert teams into them. (run 2026-12-09, 17/17 pass)
- [x] Q-06 and Q-07 are closed by the squashed migrations and proven in SQL by `supabase/tests/standings.test.sql`, `supabase/tests/schedule_generation.test.sql`, `supabase/tests/rls_leagues.test.sql` and `supabase/tests/rls_matches.test.sql`; this spec adds no duplicate tests for them, only a client-side smoke (anon `select` on `league_standings` of a private league returns no rows through the real client).
- [x] Dart standings equal view standings for the seeded league. (`standings_parity_test.dart`, run 2026-12-09)

## Tests to write

- `integration_test_db/*`: the files above

## Backtrack

Deviations from the spec, recorded during implementation (iteration 1, 2026-12-09):

1. **Run command.** The spec's `flutter test integration_test_db --tags integration` fails: the Flutter tool treats any test path under `<cwd>/integration_test*` as an integration_test run and demands `package:integration_test`. `scripts/run_db_tests.sh` runs `flutter test --tags integration rls_matrix_test.dart standings_parity_test.dart` from inside `integration_test_db/` instead. The directory name is kept; no dependency is added.
2. **Script does not start or seed.** The table said "`supabase start`, seed". The script only checks that the stack is up (`supabase status`) and never starts, stops or resets it. Each test seeds its own data.
3. **Extra helper script `scripts/db_test_users.sh`** (not in the table). The local Auth config requires email confirmation, so the test addresses are confirmed with `docker exec psql` restricted to `s49-*@example.test`. The same script `purge`s the test users (leagues, profiles, auth rows) on exit of `run_db_tests.sh`. The client cannot delete auth users, so this is the admin-level step the spec allowed. Nothing else is touched.
4. **Helper file `integration_test_db/db_test_support.dart`** holds env and host guard, user creation and cleanup, league/team/match seeding. The spec allowed "a small shared helper file".
5. **Client auth flow.** The plain Dart client uses `AuthFlowType.implicit`: PKCE needs async storage that the test process does not have.
6. **Standings test uses the real services** (`SupabaseMatchService`, `SupabaseStandingsViewService`); the RLS matrix uses the raw supabase client, as the spec allowed.
7. **Anon insert into `leagues` is refused by the audit trigger** (`handle_audit_fields`, P0001 "created_by and updated_by must be provided when not authenticated") before the RLS policy check. The test asserts the refusal and that no row was written, not the 42501 code. Finding: the refusal is correct but not from RLS.
8. **`dart_test.yaml`** registers the tag with `timeout: 2x`. Plain `flutter test` does not read it; exclusion comes from the location (outside `test/`). Verified: plain `flutter test` ran 1935 tests and loaded no file from `integration_test_db/`.
9. **No CI job.** The spec does not ask for one and no Docker job is added. `agent_docs/ci-cd.md` is unchanged. The tests run locally via `scripts/run_db_tests.sh` or `mise run test-db`.
10. **Q-06 / Q-07 box not ticked.** The client smoke (anon `league_standings` of a private league returns no rows) is proven by a run. The SQL side (`supabase/tests/standings.test.sql`, `schedule_generation.test.sql`, `rls_leagues.test.sql`, `rls_matches.test.sql`) was not re-run in this iteration, so the bullet stays open. Status stays Approved until it is run.
11. **S86 additions.** The referee RPC flow (non-owner refused, owner invite, user B claim, `start_match`, `match_live` visible to B and the owner, hidden from anon) is in the RLS matrix file, since the spec asked for it "where cheap".
12. **Q-06 / Q-07 box ticked (2026-12-09).** `supabase db reset` (no demo data) then `supabase test db`: 10 files, 301 assertions, PASS (standings, schedule_generation, rls_leagues, rls_matches included), and `scripts/run_db_tests.sh` 17 of 17 green on the same stack. Status is Done.
13. **File size.** `rls_matrix_test.dart` is 427 lines (soft target ~400, CI gate 500).

## Open questions

None. Q-06/Q-07 were fixed in the squashed migrations (decision 2026-12-06, `docs/decisions/0007-security-gaps-closed-by-squashed-migrations.md`); no hardening migration is needed in v0.7.0.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
