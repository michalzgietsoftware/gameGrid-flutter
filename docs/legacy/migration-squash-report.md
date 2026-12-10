# Migration squash report (13 -> 4 files)

Source: /home/zgietmt/Documents/Development/gameGrid/supabase (read-only). Full per-migration analysis appended below.

## Mapping old -> new
| New file | Old files folded in |
|---|---|
| 20260101000000_schema.sql | 20251010184255 initial_schema, 20251010184256 add_indexes, tables/columns/indexes/enum/constraints of 20251030145244, 20251106120000, 20251107091552, system users of 20251010184258 |
| 20260101000100_functions_triggers_views.sql | functions/view/triggers of 20251010184258, 20251010190000 + 20251010200001 (final audit fn), 20251017191120, 20251018120000, 20251030145244, 20251106120000, 20251107091552 |
| 20260101000200_rls.sql | 20251010184257, policies of 20251106120000, 20251116120000 (final set only) |
| 20260101000300_cron.sql | 20251106130000 |

## Behaviour changes (all intentional, listed)
1. league_standings is `security_invoker`: no more standings of private leagues for anon/other users.
2. generate_league_schedule and transition_league_status_safe are SECURITY INVOKER (+search_path): RLS enforces ownership; schedule rows are always inserted into p_league_id (league_id in the JSON is ignored).
3. EXECUTE revoked from PUBLIC/anon on all functions; cron function only for service_role (edge function) and postgres (pg_cron); RPCs for authenticated + service_role. Cron command is schema-qualified.
4. Archive user's private leagues are no longer readable by every authenticated user.
5. matches insert/update require both teams to belong to the match's league.
6. Account deletion now works: handle_profile_deletion is SECURITY DEFINER and also reassigns created_by/updated_by to the archive user (audit trigger honours it via transaction-local flag app.archiving_profile).
7. Dropped tautological check leagues_status_transition_valid and redundant idx_leagues_version; RLS policies renamed and merged (same effective access otherwise).
8. search_path pinned on every function.

Client-facing names unchanged: tables, columns, view, RPCs, enums, cron job name.

## Verification (RUNTIME, supabase CLI 3.2.0 + Docker)
- Old set and new set both applied from zero (`supabase start` / `db reset`); introspection (columns, constraints, indexes, views, functions, triggers, policies, RLS flags, cron, enums, extensions, seed rows, table grants) diffed: columns, triggers, RLS flags, enums, extensions, seed rows and grants identical. Differences are exactly the ones above (2 dropped objects, view option, function security/search_path/ACL, policy set, cron command text).
- pgTAP: `supabase test db` PASS, 5 files / 52+ assertions (RLS leagues/teams/profiles/matches for owner/other/anon, schedule 6 teams = 30 matches + atomic replace + owner only, standings points, lifecycle, optimistic locking RPC, grants, account deletion).
- Old DB probes confirmed bugs 1, 2, 5 before the fix; same probes on the new DB show them fixed.
- Note: the local config.toml of the old project is incompatible with CLI 3.x (`inbucket`); a fresh `supabase init` config was used for both runs.

## Open questions: where each one is tracked (2026-12-06)
| Question | Tracked in |
|---|---|
| NULL vs 0 in the standings view | Backlog item (client coalesces; S38 computes in Dart) |
| Lifecycle advances one step per match write; `current_date` vs `now()` | S71 `2026-12-06_1146-lifecycle-trigger-edge-cases.md` |
| Finishing the last match with a future start date violates `leagues_dates_logical` | S71 |
| Team-name uniqueness only in the app | Backlog item "Unique team name per league" (Q-08) |
| Seeding `auth.users` in a migration on hosted Supabase | S72 `2026-12-06_0910a-system-users-bootstrap-and-dev-seed.md` |
| pg_cron on hosted Supabase | cutover runbook S53 |

Original notes:
See analysis "Observed quirks": NULL points in standings, one-step lifecycle advance and finished_at vs future start_date, current_date vs now(), missing unique team name, seeding auth.users in migrations, pg_cron on hosted.

---

# GameGrid migrations: analysis (13 files)

| # | File | What it does | Corrects / replaces |
|---|---|---|---|
| 1 | 20251010184255_initial_schema | enum match_status; tables profiles, leagues, teams, matches | - |
| 2 | 20251010184256_add_indexes | FK + filter indexes | - |
| 3 | 20251010184257_setup_rls | RLS on 4 tables, authenticated-only policies; read policies also expose the archive user's leagues | SELECT policies replaced by #10/#13 (never actually dropped, see below) |
| 4 | 20251010184258_views_functions_triggers | league_standings view, handle_profile_deletion, anonymize_team, system/archive users | view/trigger have bugs (below) |
| 5 | 20251010190000_add_audit_trigger | handle_audit_fields (definer, search_path) + triggers on profiles/leagues | function replaced by #6 |
| 6 | 20251010200001_modify_audit_trigger_for_mvp | DROP ... CASCADE + recreate audit function: keep caller-supplied values when auth.uid() is null | replaces #5 (correction/"MVP" mode) |
| 7 | 20251017191120_create_profile_on_signup_trigger | handle_new_user + trigger on auth.users | - |
| 8 | 20251018120000_create_schedule_generation_function | generate_league_schedule RPC | later no change; insecure (below) |
| 9 | 20251030145244_add_set_scores_to_matches | matches.set_scores + validate_set_scores trigger | - |
| 10 | 20251106120000_add_league_lifecycle | league_status enum, 5 columns, check, 5 indexes, data backfill, start_date NOT NULL, lifecycle trigger, cron function, new SELECT policies | "drop policy" targeted names that never existed, so old SELECT policies stayed: duplicates |
| 11 | 20251106130000_setup_league_status_cron | pg_cron job | - |
| 12 | 20251107091552_add_league_version_for_concurrency | version column + index + bump trigger, tautological check, transition_league_status_safe RPC | - |
| 13 | 20251116120000_fix_public_rls_policies | drops names that never existed, adds explicit anon SELECT policies | duplicates #10 for anon |

## Dead / redundant
- leagues_status_transition_valid: tautology (enum already restricts) -> dropped.
- idx_leagues_version (id, version): redundant with PK -> dropped.
- Data backfill of start_date (#10): no rows on a fresh DB -> folded into `start_date ... not null`.
- #5 function, #10 policy drops (no-ops), #13 drops (no-ops), exception-wrapper in handle_new_user (warning + re-raise, same effect) removed.
- Final RLS had 22 policies, partly overlapping; folded to 14 (one per action).

## Bugs / security smells found (verified at runtime on the old DB)
1. league_standings is not security_invoker: anon/any user read standings of private leagues.
2. generate_league_schedule is SECURITY DEFINER without search_path and without ownership check: a non-owner deleted/inserted matches in another user's league (verified: success=true, version bumped). It also trusted league_id inside the JSON.
3. transition_league_status_safe: SECURITY DEFINER, no search_path, no ownership check (any authenticated user could change any league status, if version known).
4. EXECUTE on all functions granted to PUBLIC/anon (cron function, RPCs).
5. handle_profile_deletion: not SECURITY DEFINER -> "permission denied for table users" for users and the auth admin; and even when reachable, leagues.created_by/updated_by FKs to auth.users blocked deleting the user. Account deletion was impossible (verified).
6. Authenticated users could read private leagues/teams/matches of the archive user (any deleted user's private data).
7. matches insert/update did not check that home/away teams belong to the match's league (cross-league match pollutes other leagues' standings).
8. anonymize_team, increment_league_version, lifecycle/validate triggers and the cron function had no search_path.
9. "MVP" audit mode: when auth.uid() is null the caller's created_by/updated_by is trusted. Kept (needed for service role/system jobs); reachable only by service_role/postgres because RLS grants writes to authenticated only.

## Observed quirks kept as-is (open questions)
- league_standings.points/wins can be NULL (not 0) for a team without points (sum of CASE without ELSE); the client must coalesce.
- Lifecycle advances one step per match write (PLANNED->STARTED then STARTED->FINISHED needs another write); finishing the last match of a league whose start_date is in the future violates leagues_dates_logical (finished_at < start_date).
- cron function uses start_date <= current_date, match trigger uses start_date <= now().
- Team name uniqueness per league is described in docs but not enforced in the DB.
- No indexes on created_by/updated_by FKs (profiles, leagues); matches/teams have no ON DELETE for team FKs by design.
- auth.users seed rows (system/archive) are inserted by the migration; on hosted Supabase this works for the postgres role, but consider seeding outside migrations.
- pg_cron on hosted Supabase: `create extension pg_cron` may need the dashboard toggle first.
