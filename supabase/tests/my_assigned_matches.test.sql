-- my_assigned_matches (S75): the referee app's list of the caller's pending and confirmed unfinished matches, private
-- leagues included, with the league id and name, both team names, scheduled_at, the match status and referee_status.
-- Covers: the caller only, an empty set, anon refused, no auth.uid() refused, finished excluded, declined, expired
-- and revoked excluded, the public and private league, the order, the grants, the security definer and the pinned
-- search_path, and the confirm and decline path through respond_match_referee. Migration
-- 20261222160000_my_assigned_matches.sql. Actors are switched with pg_temp.as_user (role authenticated, request.jwt.claims
-- sub) and back with pg_temp.as_postgres.
-- Users: O league owner, R referee, R2 referee, S stranger, E referee with no assignments.
-- Fixed ids: users a7000000..., leagues a7100000..., teams a7200000..., matches a7300000...
begin;
create extension if not exists pgtap with schema extensions;
select plan(23);

create function pg_temp.as_user(p_uid uuid)
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;

create function pg_temp.as_anon()
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  execute 'set local role anon';
end;
$$;

create function pg_temp.as_postgres()
returns void
language plpgsql
as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end;
$$;

insert into auth.users (id, email) values
  ('a7000000-0000-0000-0000-000000000001', 'owner@assigned.test.io'),
  ('a7000000-0000-0000-0000-000000000002', 'referee@assigned.test.io'),
  ('a7000000-0000-0000-0000-000000000003', 'referee2@assigned.test.io'),
  ('a7000000-0000-0000-0000-000000000004', 'stranger@assigned.test.io'),
  ('a7000000-0000-0000-0000-000000000005', 'empty@assigned.test.io');

-- PL is private (the referee is not a member); OPEN is public
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('a7100000-0000-0000-0000-000000000001', 'Assigned Cup', '2027', 'a7000000-0000-0000-0000-000000000001', now() + interval '30 days', 'a7000000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000001', false),
  ('a7100000-0000-0000-0000-000000000002', 'Open Cup', '2027', 'a7000000-0000-0000-0000-000000000001', now() + interval '30 days', 'a7000000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000001', true);

insert into public.teams (id, league_id, name) values
  ('a7200000-0000-0000-0000-000000000001', 'a7100000-0000-0000-0000-000000000001', 'Alpha'),
  ('a7200000-0000-0000-0000-000000000002', 'a7100000-0000-0000-0000-000000000001', 'Bravo'),
  ('a7200000-0000-0000-0000-000000000003', 'a7100000-0000-0000-0000-000000000002', 'Charlie'),
  ('a7200000-0000-0000-0000-000000000004', 'a7100000-0000-0000-0000-000000000002', 'Delta');

-- M1 pending (private, +2 days), M2 confirmed (private, +1 day), M3 declined, M4 expired, M5 revoked,
-- M6 confirmed but FINISHED, M7 pending for R2 only, M8 confirmed (public league, +3 days)
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('a7300000-0000-0000-0000-000000000001', 'a7100000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000002', now() + interval '2 days'),
  ('a7300000-0000-0000-0000-000000000002', 'a7100000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000002', now() + interval '1 day'),
  ('a7300000-0000-0000-0000-000000000003', 'a7100000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000002', now() + interval '3 days'),
  ('a7300000-0000-0000-0000-000000000004', 'a7100000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000002', now() + interval '4 days'),
  ('a7300000-0000-0000-0000-000000000005', 'a7100000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000002', now() + interval '5 days'),
  ('a7300000-0000-0000-0000-000000000006', 'a7100000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000002', now() + interval '6 days'),
  ('a7300000-0000-0000-0000-000000000007', 'a7100000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000001', 'a7200000-0000-0000-0000-000000000002', now() + interval '7 days'),
  ('a7300000-0000-0000-0000-000000000008', 'a7100000-0000-0000-0000-000000000002', 'a7200000-0000-0000-0000-000000000003', 'a7200000-0000-0000-0000-000000000004', now() + interval '3 days');

-- the fixtures are direct inserts as postgres (the RPCs are covered by the S63 and S106 tests)
insert into public.user_capabilities (user_id, capability) values
  ('a7000000-0000-0000-0000-000000000002', 'referee'),
  ('a7000000-0000-0000-0000-000000000003', 'referee'),
  ('a7000000-0000-0000-0000-000000000005', 'referee');

insert into public.match_referees (match_id, referee_user_id, assigned_by, source, status) values
  ('a7300000-0000-0000-0000-000000000001', 'a7000000-0000-0000-0000-000000000002', 'a7000000-0000-0000-0000-000000000001', 'owner', 'pending'),
  ('a7300000-0000-0000-0000-000000000002', 'a7000000-0000-0000-0000-000000000002', 'a7000000-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('a7300000-0000-0000-0000-000000000003', 'a7000000-0000-0000-0000-000000000002', 'a7000000-0000-0000-0000-000000000001', 'owner', 'declined'),
  ('a7300000-0000-0000-0000-000000000004', 'a7000000-0000-0000-0000-000000000002', 'a7000000-0000-0000-0000-000000000001', 'owner', 'expired'),
  ('a7300000-0000-0000-0000-000000000005', 'a7000000-0000-0000-0000-000000000002', 'a7000000-0000-0000-0000-000000000001', 'owner', 'revoked'),
  ('a7300000-0000-0000-0000-000000000006', 'a7000000-0000-0000-0000-000000000002', 'a7000000-0000-0000-0000-000000000001', 'owner', 'confirmed'),
  ('a7300000-0000-0000-0000-000000000007', 'a7000000-0000-0000-0000-000000000003', 'a7000000-0000-0000-0000-000000000001', 'owner', 'pending'),
  ('a7300000-0000-0000-0000-000000000008', 'a7000000-0000-0000-0000-000000000002', 'a7000000-0000-0000-0000-000000000001', 'owner', 'confirmed');

-- M6 is finished (the same direct update as the S106 fixtures)
update public.matches
set status = 'FINISHED', home_score = 3, away_score = 0,
    set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb
where id = 'a7300000-0000-0000-0000-000000000006';

-- 1-4: grants and the security definer with a pinned search_path
select ok((select p.prosecdef and p.proconfig @> array['search_path=public']
  from pg_proc p where p.oid = 'public.my_assigned_matches()'::regprocedure),
  'the function is security definer with search_path public');
select ok(has_function_privilege('authenticated', 'public.my_assigned_matches()', 'execute'),
  'authenticated executes my_assigned_matches');
select ok(not has_function_privilege('anon', 'public.my_assigned_matches()', 'execute'),
  'anon cannot execute my_assigned_matches');
select ok(not exists (
  select 1 from pg_proc p, aclexplode(p.proacl) a
  where p.oid = 'public.my_assigned_matches()'::regprocedure and p.proacl is not null
    and a.grantee = 0 and a.privilege_type = 'EXECUTE'), 'PUBLIC has no execute on my_assigned_matches');

-- 5: the reason for the definer: RLS hides the private league from its assigned referee
select pg_temp.as_user('a7000000-0000-0000-0000-000000000002');
select is((select count(*)::int from public.leagues where id = 'a7100000-0000-0000-0000-000000000001'), 0,
  'RLS hides the private league from the assigned referee who is not a member');

-- 6-16: the caller's list for R: M2 confirmed, M1 pending, M8 confirmed (public); M3, M4, M5 and M6 are left out
select is((select count(*)::int from public.my_assigned_matches()), 3,
  'the referee gets the pending and confirmed unfinished matches only');
select is((select string_agg(match_id::text, ',' order by scheduled_at, match_id) from public.my_assigned_matches()),
  'a7300000-0000-0000-0000-000000000002,a7300000-0000-0000-0000-000000000001,a7300000-0000-0000-0000-000000000008',
  'the list is ordered by the start');
select is((select league_name from public.my_assigned_matches() where match_id = 'a7300000-0000-0000-0000-000000000001'),
  'Assigned Cup', 'a private league name is visible to its assigned referee');
select is((select home_team || ' - ' || away_team from public.my_assigned_matches()
  where match_id = 'a7300000-0000-0000-0000-000000000001'), 'Alpha - Bravo', 'the list carries both team names');
select is((select league_id from public.my_assigned_matches() where match_id = 'a7300000-0000-0000-0000-000000000001'),
  'a7100000-0000-0000-0000-000000000001'::uuid, 'the list carries the league id');
select is((select referee_status from public.my_assigned_matches() where match_id = 'a7300000-0000-0000-0000-000000000001'),
  'pending', 'a pending assignment carries referee_status pending');
select is((select referee_status from public.my_assigned_matches() where match_id = 'a7300000-0000-0000-0000-000000000002'),
  'confirmed', 'a confirmed assignment carries referee_status confirmed');
select is((select status from public.my_assigned_matches() where match_id = 'a7300000-0000-0000-0000-000000000001'),
  'SCHEDULED', 'the list carries the match status');
select is((select league_name from public.my_assigned_matches() where match_id = 'a7300000-0000-0000-0000-000000000008'),
  'Open Cup', 'a public league match is listed too');
select ok(not exists (select 1 from public.my_assigned_matches()
  where match_id in ('a7300000-0000-0000-0000-000000000003', 'a7300000-0000-0000-0000-000000000004', 'a7300000-0000-0000-0000-000000000005')),
  'declined, expired and revoked assignments are not listed');
select ok(not exists (select 1 from public.my_assigned_matches() where match_id = 'a7300000-0000-0000-0000-000000000006'),
  'a finished match is not listed');

-- 17-19: the caller only, an empty set
select pg_temp.as_user('a7000000-0000-0000-0000-000000000003');
select is((select string_agg(match_id::text, ',') from public.my_assigned_matches()),
  'a7300000-0000-0000-0000-000000000007', 'the second referee sees only the own assignment');
select pg_temp.as_user('a7000000-0000-0000-0000-000000000004');
select is((select count(*)::int from public.my_assigned_matches()), 0, 'a stranger sees no assignments');
select pg_temp.as_user('a7000000-0000-0000-0000-000000000005');
select is((select count(*)::int from public.my_assigned_matches()), 0, 'a referee with no assignment gets an empty set');

-- 20-21: anon is refused, and so is an authenticated caller without an auth.uid()
select pg_temp.as_anon();
select throws_ok($$ select * from public.my_assigned_matches() $$, '42501', null, 'anon is refused');
select pg_temp.as_user(null::uuid);
select throws_ok($$ select * from public.my_assigned_matches() $$, '42501', 'not_authenticated',
  'a caller without auth.uid() is refused');

-- 22-23: the list follows the referee's own answers through respond_match_referee
select pg_temp.as_user('a7000000-0000-0000-0000-000000000002');
select public.respond_match_referee('a7300000-0000-0000-0000-000000000001', true);
select is((select referee_status from public.my_assigned_matches() where match_id = 'a7300000-0000-0000-0000-000000000001'),
  'confirmed', 'after accepting, the pending match shows referee_status confirmed');
select public.respond_match_referee('a7300000-0000-0000-0000-000000000008', false);
select is((select count(*)::int from public.my_assigned_matches()), 2,
  'after declining a match, it is no longer listed');

select pg_temp.as_postgres();
select * from finish();
rollback;
