-- S64: list_league_match_referees (migration 20261222120000_list_league_match_referees.sql).
-- Covers: the active row wins over an inactive one, the last inactive row is returned, a revoked-only match
-- returns its revoked row (the UI shows nothing), one row per match, other leagues excluded, display name for
-- owner and admin only, viewers get the avatar and no name, stranger and anon refused.
-- Fixed ids: league L 6122...0001, league L2 6122...0002; users a122....
begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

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

--
-- fixtures (as postgres)
--
insert into auth.users (id, email) values
  ('aaaaaaaa-1222-0000-0000-000000000001', 'owner@lmr.test.io'),
  ('aaaaaaaa-1222-0000-0000-000000000002', 'admin@lmr.test.io'),
  ('aaaaaaaa-1222-0000-0000-000000000003', 'viewer@lmr.test.io'),
  ('aaaaaaaa-1222-0000-0000-000000000004', 'stranger@lmr.test.io'),
  ('aaaaaaaa-1222-0000-0000-000000000005', 'ref1@lmr.test.io'),
  ('aaaaaaaa-1222-0000-0000-000000000006', 'ref2@lmr.test.io'),
  ('aaaaaaaa-1222-0000-0000-000000000007', 'ref3@lmr.test.io'),
  ('aaaaaaaa-1222-0000-0000-000000000008', 'ref4@lmr.test.io'),
  ('aaaaaaaa-1222-0000-0000-000000000009', 'ref5@lmr.test.io');

update public.profiles set full_name = v.name, avatar_url = v.avatar
from (values
  ('aaaaaaaa-1222-0000-0000-000000000001'::uuid, 'Owen Owner', null),
  ('aaaaaaaa-1222-0000-0000-000000000002'::uuid, 'Adam Admin', null),
  ('aaaaaaaa-1222-0000-0000-000000000003'::uuid, 'Victor Viewer', null),
  ('aaaaaaaa-1222-0000-0000-000000000004'::uuid, 'Steve Stranger', null),
  ('aaaaaaaa-1222-0000-0000-000000000005'::uuid, 'Ref One', 'https://img.test.io/one.png'),
  ('aaaaaaaa-1222-0000-0000-000000000006'::uuid, 'Ref Two', null),
  ('aaaaaaaa-1222-0000-0000-000000000007'::uuid, 'Ref Three', null),
  ('aaaaaaaa-1222-0000-0000-000000000008'::uuid, 'Ref Four', null),
  ('aaaaaaaa-1222-0000-0000-000000000009'::uuid, 'Ref Five', null)
) as v(id, name, avatar)
where public.profiles.id = v.id;

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('6122e000-0000-0000-0000-000000000001', 'Assign League', '2026', 'aaaaaaaa-1222-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-1222-0000-0000-000000000001', 'aaaaaaaa-1222-0000-0000-000000000001', false),
  ('6122e000-0000-0000-0000-000000000002', 'Other League', '2026', 'aaaaaaaa-1222-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-1222-0000-0000-000000000001', 'aaaaaaaa-1222-0000-0000-000000000001', false);

insert into public.league_members (league_id, user_id, role) values
  ('6122e000-0000-0000-0000-000000000001', 'aaaaaaaa-1222-0000-0000-000000000002', 'admin'),
  ('6122e000-0000-0000-0000-000000000001', 'aaaaaaaa-1222-0000-0000-000000000003', 'viewer');

insert into public.teams (id, league_id, name) values
  ('6122a000-0000-0000-0000-000000000001', '6122e000-0000-0000-0000-000000000001', 'Alpha'),
  ('6122a000-0000-0000-0000-000000000002', '6122e000-0000-0000-0000-000000000001', 'Bravo'),
  ('6122a000-0000-0000-0000-000000000003', '6122e000-0000-0000-0000-000000000002', 'Charlie'),
  ('6122a000-0000-0000-0000-000000000004', '6122e000-0000-0000-0000-000000000002', 'Delta');

insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('6122c000-0000-0000-0000-000000000001', '6122e000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000002', now() + interval '2 days'),
  ('6122c000-0000-0000-0000-000000000002', '6122e000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000002', now() + interval '3 days'),
  ('6122c000-0000-0000-0000-000000000003', '6122e000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000002', now() + interval '4 days'),
  ('6122c000-0000-0000-0000-000000000004', '6122e000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000002', now() + interval '5 days'),
  ('6122c000-0000-0000-0000-000000000005', '6122e000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000002', now() + interval '6 days'),
  ('6122c000-0000-0000-0000-000000000006', '6122e000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000001', '6122a000-0000-0000-0000-000000000002', now() + interval '7 days'),
  ('6122c000-0000-0000-0000-000000000007', '6122e000-0000-0000-0000-000000000002', '6122a000-0000-0000-0000-000000000003', '6122a000-0000-0000-0000-000000000004', now() + interval '2 days');

-- m1 pending; m2 confirmed; m3 declined (only row); m4 revoked (only row); m5 declined then pending (active wins);
-- m6 expired (older) then declined (newer): the newer inactive row; m7 another league (never listed)
insert into public.match_referees (match_id, referee_user_id, source, status, status_changed_at) values
  ('6122c000-0000-0000-0000-000000000001', 'aaaaaaaa-1222-0000-0000-000000000005', 'owner', 'pending', now()),
  ('6122c000-0000-0000-0000-000000000002', 'aaaaaaaa-1222-0000-0000-000000000006', 'owner', 'confirmed', now()),
  ('6122c000-0000-0000-0000-000000000003', 'aaaaaaaa-1222-0000-0000-000000000007', 'owner', 'declined', now()),
  ('6122c000-0000-0000-0000-000000000004', 'aaaaaaaa-1222-0000-0000-000000000008', 'owner', 'revoked', now()),
  ('6122c000-0000-0000-0000-000000000005', 'aaaaaaaa-1222-0000-0000-000000000007', 'owner', 'declined', now() - interval '1 day'),
  ('6122c000-0000-0000-0000-000000000005', 'aaaaaaaa-1222-0000-0000-000000000009', 'owner', 'pending', now()),
  ('6122c000-0000-0000-0000-000000000006', 'aaaaaaaa-1222-0000-0000-000000000008', 'owner', 'expired', now() - interval '2 days'),
  ('6122c000-0000-0000-0000-000000000006', 'aaaaaaaa-1222-0000-0000-000000000009', 'owner', 'declined', now() - interval '1 day'),
  ('6122c000-0000-0000-0000-000000000007', 'aaaaaaaa-1222-0000-0000-000000000005', 'owner', 'pending', now());

--
-- owner: one row per match of the league, the rule of each match, display names shown
--
select pg_temp.as_user('aaaaaaaa-1222-0000-0000-000000000001');
select is((select count(*)::int from public.list_league_match_referees('6122e000-0000-0000-0000-000000000001')), 6,
  'one row per match of the league that has an assignment, other leagues excluded');
select is((select status from public.list_league_match_referees('6122e000-0000-0000-0000-000000000001') where match_id = '6122c000-0000-0000-0000-000000000005'),
  'pending', 'the active row wins over an inactive one of the same match');
select is((select referee_user_id from public.list_league_match_referees('6122e000-0000-0000-0000-000000000001') where match_id = '6122c000-0000-0000-0000-000000000006'),
  'aaaaaaaa-1222-0000-0000-000000000009'::uuid, 'the last inactive row is returned when nothing is active');
select is((select status from public.list_league_match_referees('6122e000-0000-0000-0000-000000000001') where match_id = '6122c000-0000-0000-0000-000000000004'),
  'revoked', 'a revoked-only match returns its revoked row');
select is((select display_name from public.list_league_match_referees('6122e000-0000-0000-0000-000000000001') where match_id = '6122c000-0000-0000-0000-000000000001'),
  'Ref One', 'the owner reads the referee display name');

--
-- viewer: the avatar and the status, no display name
--
select pg_temp.as_user('aaaaaaaa-1222-0000-0000-000000000003');
select is((select avatar_url from public.list_league_match_referees('6122e000-0000-0000-0000-000000000001') where match_id = '6122c000-0000-0000-0000-000000000001'),
  'https://img.test.io/one.png', 'a viewer reads the avatar');
select is((select display_name from public.list_league_match_referees('6122e000-0000-0000-0000-000000000001') where match_id = '6122c000-0000-0000-0000-000000000001'),
  null::text, 'a viewer gets no display name');

--
-- admin: display name too
--
select pg_temp.as_user('aaaaaaaa-1222-0000-0000-000000000002');
select is((select display_name from public.list_league_match_referees('6122e000-0000-0000-0000-000000000001') where match_id = '6122c000-0000-0000-0000-000000000002'),
  'Ref Two', 'an admin reads the referee display name');

--
-- refusals
--
select pg_temp.as_user('aaaaaaaa-1222-0000-0000-000000000004');
select throws_ok($$ select * from public.list_league_match_referees('6122e000-0000-0000-0000-000000000001') $$, '42501', 'not_league_member',
  'a stranger is refused');
select pg_temp.as_anon();
select throws_ok($$ select * from public.list_league_match_referees('6122e000-0000-0000-0000-000000000001') $$, '42501', null,
  'anon has no execute on the function');
select pg_temp.as_postgres();
select ok(has_function_privilege('authenticated', 'public.list_league_match_referees(uuid)', 'execute'),
  'authenticated may execute');
select ok(not has_function_privilege('anon', 'public.list_league_match_referees(uuid)', 'execute'),
  'anon may not execute');
select ok(exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'list_league_match_referees' and p.prosecdef
  and p.proconfig @> array['search_path=public']), 'the function is security definer with search_path public');
select ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'list_league_match_referees' and p.prosecdef
  and p.proconfig is null), 'no security definer without a fixed search_path');

select * from finish();
rollback;
