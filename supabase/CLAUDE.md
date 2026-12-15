# supabase/ - backend (kept from the legacy project)

**Responsibility:** database schema, RLS, SQL functions, cron, edge functions, auth config. The Flutter app is only a client.

## File map

```
config.toml    - local Supabase config (ports, auth, storage); env(...) values come from the shell
migrations/    - consolidated set (squashed from the 13 legacy migrations, see docs/legacy/migration-squash-report.md):
                 20260101000000_schema.sql                    enums, tables, indexes, system/archive users
                 20260101000100_functions_triggers_views.sql  standings view, audit/signup/lifecycle triggers, RPCs, execute grants
                 20260101000200_rls.sql                       RLS enabled on every table + final policies
                 20260101000300_cron.sql                      pg_cron daily PLANNED -> STARTED
                 20260101000400_system_users_guard.sql        guarded, idempotent system/archive users (banned, no password)
                 20260601000000_production_hardening_delta.sql S89: legacy-to-baseline delta (sorts before the S86 files); idempotent, no DML; a no-op after the baseline, kept although the hosted DB is recreated from zero (decision 0016)
                 20261208120000_lifecycle_edge_cases.sql     S71: lifecycle trigger in one pass, finished_at > start_date, day boundary start_date <= current_date
                 20261208130000_match_result_log.sql         S70: match_result_log table, AFTER UPDATE trigger on matches, owner-only select
                 20261208140000_referee_link_schema.sql      S86 A1a: match_referees, match_referee_invites, match_live, matches.started_at/started_by/stats_status, lock trigger guard_live_match, referee RLS
                 20261208140100_referee_link_schema_fixes.sql S86 A1a fixes: guard on insert too (started_by clear allowed for FK set null), invite user FKs set null, unique token_hash
                 20261208150000_referee_link_rpcs.sql        S86 A1b: seven referee RPCs (create_referee_invite, claim_match_referee, start_match, push_match_live, submit_match_result, set_match_stats_status, abort_live_match), claim attempts table, range helper referee_json_int_in_range
                 20261208150100_referee_link_fixes.sql       S86 A1b fixes (iteration 2): handle_audit_fields keeps leagues.updated_by inside referee RPCs, guard_live_match locks only live matches (started and not FINISHED) and bypasses only for non-client current_user, claim re-checks under lock (helper referee_invite_claimable), push requires completed_sets = current_set - 1 and rev <= 1000000, index on attempted_at
                 20261208150200_referee_link_fixes2.sql      S86 A1b fixes (iteration 3, final): guard_live_match refuses reopening a started FINISHED match (match_is_live), push_match_live also accepts completed_sets = current_set when one side has 3 sets (final state before submit)
                 20261214170000_email_outbox.sql              S104: email_outbox (RLS, no policy, no API grant), profiles.preferred_locale, enqueue_email / claim_email_batch / complete_email / email_outbox_retention / email_worker_tick (security definer; the three RPCs for service_role only, the last two for no role), cron email-worker-tick (every minute) and email-outbox-retention (daily 00:20)
                 20261214160000_revoke_truncate_api_roles.sql S120: revokes TRUNCATE, REFERENCES and TRIGGER from anon and authenticated on every public relation and from the default privileges of postgres (service_role and postgres keep theirs); no policy or other grant changes
                 20261214140100_harden_league_rpcs.sql       S56: generate_league_schedule, transition_league_status_safe, anonymize_team raise 42501 not_league_admin for non owner/admin; abort_live_match and create_referee_invite check owner/admin through has_league_role (error text not_league_owner kept)
                 20261214140000_rls_league_members.sql       S56: leagues/teams/matches/match_result_log/match_referees policies decide by has_league_role / is_league_member (same policy names), league_members_select_admin, teams lifecycle guard (league must be PLANNED), leagues guard (archived_at owner only, user_id immutable)
                 20261214190000_finished_match_guards.sql    S124: BEFORE DELETE guard on matches (FINISHED refused for API roles, league cascade allowed), BEFORE UPDATE guard_match_identity (teams of a FINISHED match locked, league_id immutable), BEFORE INSERT guard_match_insert (SCHEDULED without scores only); apply for authenticated and anon only
                 20261214150000_one_time_result_entry.sql    S69: match_result_log gets kind corrected and reason; trigger guard_finished_result (a FINISHED match cannot change status or scores except through the bypass, P0001 result_already_submitted); RPC correct_match_result (owner only via has_league_role, reason required, bypass GUC app.result_correction, EXECUTE for authenticated only)
                 20261214130000_role_helpers.sql             S55: is_league_member(uuid), league_role(uuid), has_league_role(uuid, league_role[]): stable security definer, search_path empty, execute for authenticated and anon only (anon gets false/null)
                 20261214120000_league_members.sql           S54: enum league_role (owner, admin, viewer), league_members (PK league_id+user_id, one owner per league via partial unique index), RLS with own-row select only, backfill of owner rows, AFTER INSERT trigger on leagues, handle_profile_deletion moves owner rows to the archive user and removes other memberships
                 20261214180000_league_member_rpcs.sql        S122: add_league_member_by_email, change_league_member_role, remove_league_member, leave_league, list_league_members (security definer, search_path empty, execute for authenticated only); rate-limit store league_member_add_attempts (RLS on, no policy, no API privilege)
                 20261215100000_league_invitations.sql        S59: league_invitations (sha256 token_hash only, clients never read it; pending unique per league and e-mail), RLS (owner/admin select and revoke), column grants, accept_league_invitation (jsonb result or error key; security definer, search_path empty, execute for authenticated only)
                 20261215110000_create_league_invitation.sql S60: league_invitation_attempts (rate-limit store, RLS on, no policy), create_league_invitation (service role only; owner or admin, 20 per league per hour, returns created / already_member / duplicate_pending / invalid_email; invitation and outbox row in one transaction)
                 20261215120000_league_name_no_control_chars.sql S126: normalises leagues.name (control characters to a space, trimmed, placeholder when empty), then CHECK leagues_name_no_control_chars (name !~ '[\x01-\x1f\x7f]')
seed.sql       - DEV ONLY demo/test data (2 users, one league per status, teams, matches); runs only on `supabase db reset` locally
demo_data.sql - DEV ONLY demo data for UI review (S82): 2 users, 12 leagues in all statuses, teams, matches; applied only by scripts/demo_data.sh (mise run db-demo), never by db reset
snippets/      - created empty by the Supabase CLI, untracked
functions/     - edge functions (transition-league-status; email-worker (S104): index.ts, worker.ts, outbox_db.ts, email_transport.ts, smtp_protocol.ts, inbucket_transport.ts, smtp_transport.ts, templates/, index.test.ts; invite-member (S60): index.ts, invite.ts, clients.ts, index.test.ts; plus README.md)
tests/         - pgTAP tests run by `supabase test db`: rls_leagues, rls_matches, schedule_generation, standings, lifecycle, system_users, match_result_log, referee_link_schema, referee_link_rpcs, production_hardening_delta, league_members_schema, role_helpers, rls_league_members, rls_league_rpcs, rls_matrix, rpc_permissions, one_time_result_entry, finished_match_guards, email_outbox, league_member_rpcs, league_invitations, create_league_invitation, league_name_constraint
```

Seed and guard notes:
- `seed.sql` is wired through `config.toml` `[db.seed]`. Its header says it never runs on hosted projects; `supabase db push` does not execute it and no deploy workflow references it. `supabase db reset --remote` WOULD run it: always pass `--no-seed` on a hosted reset (`docs/cutover-runbook.md` step 2). It holds the only test credentials in the repo (`devpassword123`, local only).
- Seed leagues are private (`is_public = false`). The pgTAP suite counts public rows globally, so a public seed league would break it.
- `demo_data.sql` is NOT in `config.toml [db.seed]`. It is idempotent (fixed ids `d0000000`/`e0000000`/`f0000000`, `5eed0000-...-0201/0202`) and runs only through `scripts/demo_data.sh` on the local stack. Its public leagues break the pgTAP public-row counts: run `mise run db-reset` before `mise run db-test`. Never on hosted projects.
- Statuses in demo data come from the lifecycle triggers (never set by hand): insert SCHEDULED matches before FINISHED ones for STARTED leagues.
- The system/archive users are created only by the guard migration (`id`, `email`, `banned_until = 'infinity'`, no password), never by seed data. Do not add test data to migrations.

(`.gitignore` inside `supabase/`, if present, is managed by the Supabase CLI.)

## Invariants

- NEVER edit an applied migration (the four files above are the baseline; later ones are listed below). Add a new timestamped file `migrations/<YYYYMMDDHHMMSS>_<snake_case_name>.sql`.
- Every table has RLS enabled and explicit policies in the same migration that creates it.
  Exception (S86): `match_referee_invites` and `match_referee_claim_attempts` have RLS on, NO policy and no client privilege (hash only and rate-limit state; RPC access only).
- S86 RPCs (`20261208150000`): every RPC is `security definer`, `set search_path = public`, `revoke ... from public, anon`, `grant execute ... to authenticated`, checks `auth.uid()` first and re-checks ownership or assignment on the match row (`for update`). Writes to `matches` are wrapped in `set_config('app.referee_rpc', 'on' / 'off', true)` so the lock trigger accepts only these paths. Pgcrypto lives in schema `extensions`: call it qualified (`extensions.digest`, `extensions.gen_random_bytes`). No dynamic SQL.
- `claim_match_referee` returns `{"error":"invalid_or_expired_claim"}` for every invalid token instead of raising, so the failed attempt it records survives (a raise would roll it back). Clients check the `error` key.
- The live lock (`guard_live_match`) applies only while a match is live (started and not FINISHED). The owner may correct a FINISHED referee match (logged as `overwritten`, decision 0002), but cannot reopen it (FINISHED to another status is refused with `match_is_live`). `started_at`, `started_by` and `stats_status` are always protected. The bypass needs `app.referee_rpc = on` AND a non-client `current_user`: a client's own `set_config` does not lift the lock.
- Inside a referee RPC `handle_audit_fields` keeps `leagues.updated_by` (the owner); a referee is never written there.
- S54 `league_members`: clients have SELECT on own rows only (no anon privilege, no write). Owner rows mirror `leagues.user_id` (backfill and AFTER INSERT trigger `add_league_owner_member`); at most one owner per league (partial unique index). Authorization still uses `leagues.user_id` until S56.
- S56: authorization is membership based. Policies use `has_league_role(league_id, owner+admin)` for writes; `leagues_select` is `is_public or is_league_member(id) or user_id = auth.uid()` (the creator clause is needed because `insert ... returning` is checked before the owner trigger runs; `user_id` is immutable). Owner only: delete league, change `archived_at`. Team writes need league status PLANNED (trigger `teams_guard_league_planned`). `leagues.user_id` is the creator, not an authorization source.
- Grant rule (S120): `anon` and `authenticated` never get TRUNCATE, REFERENCES or TRIGGER on a relation in `public`. TRUNCATE skips RLS, so it must not be granted to the API roles. A new migration that creates a table or view must not add these grants (the default privileges of `postgres` already leave them out). `rls_matrix.test.sql` checks the catalogue and a table created in the test.
- `email_outbox` (S104): RLS on, no policy; anon and authenticated hold no privilege (service_role keeps its platform default, S120). The default privileges of postgres would grant arwdm to the API roles, so the migration revokes them explicitly. Functions: execute revoked from PUBLIC, anon and authenticated; `enqueue_email`, `claim_email_batch` and `complete_email` granted to service_role only; the cron helpers (`email_outbox_retention`, `email_worker_tick`) are revoked from service_role too (cron runs as postgres). `enqueue_email` refuses an address outside the shared rule (22023).
- S122 member RPCs (`20261214180000`): the only write path to `league_members` for clients (no write policy, no write grant; checked in `league_member_rpcs.test.sql`). Owner only for add, change and remove, the owner row can never be granted, changed, removed or left; add and change refuse any role but admin and viewer. The owner actions lock the league row `for update`. Refusals: 42501 with the stable message (`not_league_owner`, `not_league_admin`, `not_league_member`, `owner_cannot_leave`, `role_not_grantable`, `owner_row_locked`, `rate_limited`), P0002 `member_not_found`. `add_league_member_by_email` returns a row `(result, user_id)` instead of raising: `added`, `user_not_found` or `already_member` (S122 Backtrack). The e-mail match is trimmed, case-insensitive and confirmed accounts only; banned and deleted accounts never match. Rate limit: 20 attempts per owner per hour past the owner and role checks, every outcome counted, counted in `league_member_add_attempts` (the count row commits, see the S122 Backtrack).
- S126 `leagues.name` (`leagues_name_no_control_chars`): no U+0001-U+001F or U+007F. The same set as the app validator (`LeagueValidators`) and the e-mail worker's text rule. Refusals are 23514. Any new text rule for a name that reaches the worker must use the same set.
- Secrets are never in migrations: the worker URL and the shared secret are Vault secrets (`email_worker_url`, `email_worker_secret`); locally they come from `seed.sql`, hosted from the owner steps in `hitl-todo.md`.
- Every new or changed policy gets a pgTAP test in `tests/` (anon, authenticated non-member, member, each role).
- `security definer` functions set `search_path` explicitly and are covered by tests.
- CI proves the chain: `supabase db reset` from zero, `supabase db lint`, `supabase test db`.
- No secrets in the repo; production values live in GitHub Environment secrets.

## Where new behaviour goes

Schema / policy change -> new migration + pgTAP test + service change in `lib/services/` in the same PR (or an ordered PR series). Planned RBAC: `agent_docs/supabase-rls-rbac.md`.

Local workflow: `supabase start`, `supabase db reset`, `supabase test db`, `supabase db push` (production only through CI).
