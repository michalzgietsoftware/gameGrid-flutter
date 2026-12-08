# pgTAP tests

Put `*.test.sql` files here; `supabase test db` runs them. Every table with RLS needs tests for anon, a non-member, and each role. See `agent_docs/supabase-rls-rbac.md`.

## Files

- `rls_leagues`, `rls_matches`, `match_result_log`: RLS and audit of the baseline and S70 tables
- `schedule_generation`, `standings`, `lifecycle`, `system_users`: RPCs, views and triggers
- `referee_link_schema` (S86 A1a): match_referees, match_referee_invites, match_live, the lock trigger on matches, referee read of a private match, cascades
- `referee_link_rpcs` (S86 A1b): the seven referee RPCs (anon refused, grants, definer settings), the happy path to league standings and the result log, token lifecycle (single use, expired, revoked, wrong, newer invite, one referee per match, rate limit), live payload validation, stale rev, finish and abort rules, cross-match and stranger refusals, no client read of invites and attempts
