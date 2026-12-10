-- S89: checks of the production hardening delta (20260601000000) on the migrated schema.
-- Each check names one of the squash-report behaviour changes (docs/legacy/migration-squash-report.md).
begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

-- item 1: the standings view runs with the caller's RLS
select is(
  (select reloptions @> array['security_invoker=true'] from pg_class where oid = 'public.league_standings'::regclass),
  true,
  'league_standings has security_invoker=true');

-- item 2: schedule and status RPCs are SECURITY INVOKER with a pinned search_path
select is(
  (select prosecdef from pg_proc where pronamespace = 'public'::regnamespace and proname = 'generate_league_schedule'),
  false,
  'generate_league_schedule is SECURITY INVOKER');
select ok(
  (select proconfig::text like '%search_path=public%' from pg_proc where pronamespace = 'public'::regnamespace and proname = 'generate_league_schedule'),
  'generate_league_schedule pins search_path');
select is(
  (select prosecdef from pg_proc where pronamespace = 'public'::regnamespace and proname = 'transition_league_status_safe'),
  false,
  'transition_league_status_safe is SECURITY INVOKER');
select ok(
  (select proconfig::text like '%search_path=public%' from pg_proc where pronamespace = 'public'::regnamespace and proname = 'transition_league_status_safe'),
  'transition_league_status_safe pins search_path');

-- item 3: EXECUTE grants
select is(
  has_function_privilege('anon', 'public.transition_planned_leagues_to_started()', 'EXECUTE'),
  false,
  'anon cannot execute transition_planned_leagues_to_started');
select is(
  has_function_privilege('authenticated', 'public.transition_planned_leagues_to_started()', 'EXECUTE'),
  false,
  'authenticated cannot execute transition_planned_leagues_to_started');
select is(
  has_function_privilege('anon', 'public.transition_league_status_safe(uuid, integer, public.league_status, timestamp with time zone)', 'EXECUTE'),
  false,
  'anon cannot execute transition_league_status_safe');
select is(
  has_function_privilege('authenticated', 'public.generate_league_schedule(uuid, jsonb)', 'EXECUTE'),
  true,
  'authenticated can execute generate_league_schedule');

-- item 3: cron job command is schema-qualified (guarded: the job must exist first)
select ok(
  exists (select 1 from cron.job where jobname = 'transition-planned-leagues-to-started'),
  'cron job transition-planned-leagues-to-started is scheduled');
select is(
  coalesce((select trim(command) from cron.job where jobname = 'transition-planned-leagues-to-started'), 'missing'),
  'select public.transition_planned_leagues_to_started();',
  'cron command is schema-qualified');

-- items 4 and 5: the merged policy set; the legacy duplicates are gone
-- items 4 and 5: the merged policy set exists; the legacy duplicates are gone
-- (count, not set_eq: the S86 migrations add their own policies to the same tables)
select ok(
  (select count(*) = 16 from pg_policies
    where schemaname = 'public'
      and policyname in (
        'profiles_select', 'profiles_insert', 'profiles_update', 'profiles_delete',
        'leagues_select', 'leagues_insert', 'leagues_update', 'leagues_delete',
        'teams_select', 'teams_insert', 'teams_update', 'teams_delete',
        'matches_select', 'matches_insert', 'matches_update', 'matches_delete')),
  'the 16 merged baseline policies exist');
select is_empty(
  $$ select policyname::text from pg_policies
     where schemaname = 'public'
       and policyname in (
         'Users can view matches in own or public leagues', 'Users can view own leagues and public leagues',
         'Users can view teams in own or public leagues', 'allow auth users to delete matches in their leagues',
         'allow auth users to delete teams in their leagues', 'allow auth users to delete their own leagues',
         'allow auth users to delete their own profile', 'allow auth users to insert matches in their leagues',
         'allow auth users to insert teams in their leagues', 'allow auth users to insert their own leagues',
         'allow auth users to insert their own profile', 'allow auth users to read matches in their leagues',
         'allow auth users to read teams in their leagues', 'allow auth users to read their own leagues',
         'allow auth users to read their own profile', 'allow auth users to update matches in their leagues',
         'allow auth users to update teams in their leagues', 'allow auth users to update their own leagues',
         'allow auth users to update their own profile', 'allow_anon_read_on_matches_in_public_leagues',
         'allow_anon_read_on_public_leagues', 'allow_anon_read_on_teams_in_public_leagues'
       ) $$,
  'legacy-only policy names are gone');

-- item 5: matches writes require both teams to belong to the match's league
select ok(
  (select with_check like '%teams.league_id = matches.league_id%' from pg_policies where schemaname = 'public' and policyname = 'matches_insert'),
  'matches_insert checks both teams belong to the league');
select ok(
  (select with_check like '%teams.league_id = matches.league_id%' from pg_policies where schemaname = 'public' and policyname = 'matches_update'),
  'matches_update checks both teams belong to the league');

-- item 6: account deletion works (definer) and the audit trigger honours the archiving flag
select is(
  (select prosecdef from pg_proc where pronamespace = 'public'::regnamespace and proname = 'handle_profile_deletion'),
  true,
  'handle_profile_deletion is SECURITY DEFINER');
select ok(
  (select prosrc like '%app.archiving_profile%' from pg_proc where pronamespace = 'public'::regnamespace and proname = 'handle_audit_fields'),
  'handle_audit_fields honours app.archiving_profile');

-- item 7: dropped objects
select ok(
  not exists (select 1 from pg_constraint where conrelid = 'public.leagues'::regclass and conname = 'leagues_status_transition_valid'),
  'leagues_status_transition_valid is gone');
select ok(
  not exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname = 'idx_leagues_version'),
  'idx_leagues_version is gone');

-- item 8: search_path pinned on every public function
select is_empty(
  $$ select proname::text from pg_proc where pronamespace = 'public'::regnamespace and not (coalesce(proconfig::text, '') like '%search_path=%') $$,
  'every public function pins search_path');

select * from finish();
rollback;
