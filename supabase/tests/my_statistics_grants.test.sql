-- S112: my_statistics_grants (the grantee's own grants) and list_team_statistics_matches (the matches of the
-- linked league entries, for the managers and statisticians of the team). Catalogue (execute, PUBLIC, anon), the
-- caller's own rows only, the match labels, the refusals (not_authenticated, not_allowed) and anon.
-- Users (uuid suffix): 01 owner of Alpha, 02 grantee of Alpha (team-wide and one match), 03 grantee of Beta only,
-- 04 owner of Beta and league owner.
-- Entries: TA (Alpha), TB (Beta), TX (unlinked). Matches: M1 TA-TB (scheduled), M2 TB-TX (scheduled).
begin;
create extension if not exists pgtap with schema extensions;
select plan(18);

--
-- 0. catalogue
--
select ok(has_function_privilege('authenticated', 'public.my_statistics_grants()', 'execute')
  and has_function_privilege('authenticated', 'public.list_team_statistics_matches(uuid)', 'execute'),
  'both S112 RPCs are executable by authenticated');
select ok(not has_function_privilege('anon', 'public.my_statistics_grants()', 'execute')
  and not has_function_privilege('anon', 'public.list_team_statistics_matches(uuid)', 'execute'),
  'anon cannot execute the S112 RPCs');
select ok(not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace,
         aclexplode(p.proacl) a
    where n.nspname = 'public'
      and p.proname in ('my_statistics_grants', 'list_team_statistics_matches')
      and a.grantee = 0),
  'no S112 RPC is executable by PUBLIC');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname in ('my_statistics_grants', 'list_team_statistics_matches')
    and p.prosecdef and coalesce(p.proconfig, '{}') @> array['search_path=""']), 2,
  'both are security definer with an empty search_path');

--
-- 1. fixtures (as postgres: the rows are under test, not RLS)
--
insert into auth.users (id, email, email_confirmed_at) values
  ('c1120000-0000-0000-0000-000000000001', 'sg-01@test.io', now()),
  ('c1120000-0000-0000-0000-000000000002', 'sg-02@test.io', now()),
  ('c1120000-0000-0000-0000-000000000003', 'sg-03@test.io', now()),
  ('c1120000-0000-0000-0000-000000000004', 'sg-04@test.io', now());

insert into public.team_profiles (id, name, declaration_version, created_by) values
  ('c1121000-0000-0000-0000-000000000001', 'Grant Alpha', 'team-declaration-2027-01', 'c1120000-0000-0000-0000-000000000001'),
  ('c1121000-0000-0000-0000-000000000002', 'Grant Beta', 'team-declaration-2027-01', 'c1120000-0000-0000-0000-000000000004');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('c1123000-0000-0000-0000-000000000001', 'Grant league', '2027', 'c1120000-0000-0000-0000-000000000004',
   now() + interval '30 days', 'c1120000-0000-0000-0000-000000000004', 'c1120000-0000-0000-0000-000000000004', false, 'PLANNED');

insert into public.teams (id, league_id, name, team_profile_id) values
  ('c1122000-0000-0000-0000-000000000001', 'c1123000-0000-0000-0000-000000000001', 'Stats A', 'c1121000-0000-0000-0000-000000000001'),
  ('c1122000-0000-0000-0000-000000000002', 'c1123000-0000-0000-0000-000000000001', 'Stats B', 'c1121000-0000-0000-0000-000000000002'),
  ('c1122000-0000-0000-0000-000000000003', 'c1123000-0000-0000-0000-000000000001', 'Stats X', null);

insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, status) values
  ('c1124000-0000-0000-0000-000000000001', 'c1123000-0000-0000-0000-000000000001', 'c1122000-0000-0000-0000-000000000001', 'c1122000-0000-0000-0000-000000000002', now() + interval '1 day', 'SCHEDULED'),
  ('c1124000-0000-0000-0000-000000000002', 'c1123000-0000-0000-0000-000000000001', 'c1122000-0000-0000-0000-000000000002', 'c1122000-0000-0000-0000-000000000003', now() + interval '2 days', 'SCHEDULED');

insert into public.team_statistics_grants (team_profile_id, user_id, match_id, granted_by) values
  ('c1121000-0000-0000-0000-000000000001', 'c1120000-0000-0000-0000-000000000002', 'c1124000-0000-0000-0000-000000000001', 'c1120000-0000-0000-0000-000000000001'),
  ('c1121000-0000-0000-0000-000000000001', 'c1120000-0000-0000-0000-000000000002', null, 'c1120000-0000-0000-0000-000000000001'),
  ('c1121000-0000-0000-0000-000000000002', 'c1120000-0000-0000-0000-000000000003', null, 'c1120000-0000-0000-0000-000000000004');

--
-- 2. the grantee's own grants
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1120000-0000-0000-0000-000000000002","role":"authenticated"}', true);

select is((select count(*)::int from public.my_statistics_grants()), 2, 'the grantee sees both of their grants');
select is((select count(*)::int from public.my_statistics_grants() where match_label = 'Stats A - Stats B'), 1,
  'a one-match grant carries the "home - away" label');
select is((select count(*)::int from public.my_statistics_grants() where match_label is null and team_name = 'Grant Alpha'), 1,
  'a team-wide grant has no match label and the team profile name');

select set_config('request.jwt.claims', '{"sub":"c1120000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*)::int from public.my_statistics_grants()), 1,
  'another grantee sees only their own grant, never the grants of others');
select is((select team_name from public.my_statistics_grants()), 'Grant Beta', 'the team name of that grant');

select set_config('request.jwt.claims', '{"sub":"c1120000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select count(*)::int from public.my_statistics_grants()), 0,
  'an owner with no grant of their own sees no grants');

--
-- 3. the matches of the linked entries
--
select is((select count(*)::int from public.list_team_statistics_matches('c1121000-0000-0000-0000-000000000001')), 1,
  'the owner of Alpha lists the one match of the Alpha entry');
select is((select match_label from public.list_team_statistics_matches('c1121000-0000-0000-0000-000000000001')),
  'Stats A - Stats B', 'the match row carries the "home - away" label');
select set_config('request.jwt.claims', '{"sub":"c1120000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.list_team_statistics_matches('c1121000-0000-0000-0000-000000000002')), 2,
  'the owner of Beta lists both matches of the Beta entry');

--
-- 4. refusals
--
select set_config('request.jwt.claims', '{"sub":"c1120000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select * from public.list_team_statistics_matches('c1121000-0000-0000-0000-000000000001') $$,
  '42501', 'not_allowed', 'a stranger to Alpha (and a grantee) cannot list its matches');
select set_config('request.jwt.claims', '{"sub":"c1120000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select * from public.list_team_statistics_matches('c1121000-0000-0000-0000-000000000001') $$,
  '42501', 'not_allowed', 'a grantee who is not a manager or statistician gets not_allowed');
select set_config('request.jwt.claims', '', true);
select throws_ok($$ select * from public.my_statistics_grants() $$, '42501', 'not_authenticated',
  'without a caller my_statistics_grants raises not_authenticated');
select throws_ok($$ select * from public.list_team_statistics_matches('c1121000-0000-0000-0000-000000000001') $$,
  '42501', 'not_authenticated', 'without a caller the match list raises not_authenticated');
reset role;

set local role anon;
select throws_ok($$ select * from public.my_statistics_grants() $$, '42501', null,
  'anon cannot call my_statistics_grants');
reset role;

select finish();
rollback;
