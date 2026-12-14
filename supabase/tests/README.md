# pgTAP tests

Put `*.test.sql` files here; `supabase test db` runs them. The same RLS behaviour as seen by the Flutter client (anon and signed-in non-owner, S86 referee RPCs, standings parity) is in `integration_test_db/` (S49, Dart, tag `integration`, run with `scripts/run_db_tests.sh`; after a direct `flutter test` run of that folder, call `scripts/db_test_users.sh purge` because the client cannot delete auth users). Every table with RLS needs tests for anon, a non-member, and each role. See `agent_docs/supabase-rls-rbac.md`.

## Files

- `rls_leagues`, `rls_matches`, `match_result_log`: RLS and audit of the baseline and S70 tables
- `schedule_generation`, `standings`, `lifecycle`, `system_users`: RPCs, views and triggers
- `referee_link_schema` (S86 A1a): match_referees, match_referee_invites, match_live, the lock trigger on matches, referee read of a private match, cascades
- `referee_link_rpcs` (S86 A1b): the seven referee RPCs (anon refused, grants, definer settings), the happy path to league standings and the result log, token lifecycle (single use, expired, revoked, wrong, newer invite, one referee per match, rate limit), live payload validation, stale rev, finish and abort rules, cross-match and stranger refusals, no client read of invites and attempts
- `rls_league_members` (S56): policies per role (owner, admin, viewer, stranger, anon), PLANNED guard on team writes, archive and creator guards, creator insert returning, league_members admin read
- `rls_league_rpcs` (S56): the five hardened RPCs for each role, no user_id left in their bodies
- `role_helpers` (S55): is_league_member, league_role, has_league_role for owner, admin, viewer, stranger, anon and null inputs; catalog checks (security definer, stable, empty search_path, grants); no recursion into league_members RLS
- `league_members_schema` (S54): league_role enum, table, PK, one owner per league, backfill, owner trigger, own-rows-only read, anon refused, profile deletion of an owner and a member, cascade on league delete
- `production_hardening_delta` (S89): the eight hardening changes of the delta migration `20260601000000` on the migrated schema (view option, function security and search_path, ACL, cron command, merged policy set, `handle_profile_deletion`, dropped constraint and index)
