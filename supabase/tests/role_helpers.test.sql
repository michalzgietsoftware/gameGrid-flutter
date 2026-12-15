-- role helpers (S55): is_league_member, league_role, has_league_role. Owner, admin, viewer, stranger, anon,
-- null inputs, catalog settings (security definer, stable, empty search_path, grants) and no recursion into league_members RLS.
begin;
create extension if not exists pgtap with schema extensions;
select plan(29);

-- users: A owns L, B is admin of L, C is viewer of L, D is a stranger
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'rh-owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'rh-admin@test.io'),
  ('cccccccc-0000-0000-0000-000000000003', 'rh-viewer@test.io'),
  ('dddddddd-0000-0000-0000-000000000004', 'rh-stranger@test.io');

-- fixtures as the superuser: L owned by A (the S54 trigger adds the owner row), B and C added directly
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('44444444-4444-4444-4444-444444444444', 'RH', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false);
insert into public.league_members (league_id, user_id, role) values
  ('44444444-4444-4444-4444-444444444444', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('44444444-4444-4444-4444-444444444444', 'cccccccc-0000-0000-0000-000000000003', 'viewer');

-- 1-6: is_league_member
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.is_league_member('44444444-4444-4444-4444-444444444444'), true, 'is_league_member: owner A is a member');

select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.is_league_member('44444444-4444-4444-4444-444444444444'), true, 'is_league_member: admin B is a member');

select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.is_league_member('44444444-4444-4444-4444-444444444444'), true, 'is_league_member: viewer C is a member');

select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.is_league_member('44444444-4444-4444-4444-444444444444'), false, 'is_league_member: stranger D is not a member');

select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.is_league_member(null::uuid), false, 'is_league_member: null league id is false');
reset role;

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select is(public.is_league_member('44444444-4444-4444-4444-444444444444'), false, 'is_league_member: anon is false');
reset role;

-- 7-11: league_role
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.league_role('44444444-4444-4444-4444-444444444444'::uuid), 'owner'::public.league_role, 'league_role: owner A is owner');

select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.league_role('44444444-4444-4444-4444-444444444444'::uuid), 'admin'::public.league_role, 'league_role: admin B is admin');

select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.league_role('44444444-4444-4444-4444-444444444444'::uuid), 'viewer'::public.league_role, 'league_role: viewer C is viewer');

select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.league_role('44444444-4444-4444-4444-444444444444'::uuid), null::public.league_role, 'league_role: stranger D is null');
reset role;

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select is(public.league_role('44444444-4444-4444-4444-444444444444'::uuid), null::public.league_role, 'league_role: anon is null');
reset role;

-- 12-20: has_league_role
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.has_league_role('44444444-4444-4444-4444-444444444444', '{owner,admin}'::public.league_role[]), true,
  'has_league_role: owner A in [owner, admin] is true');

select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.has_league_role('44444444-4444-4444-4444-444444444444', '{owner,admin}'::public.league_role[]), true,
  'has_league_role: admin B in [owner, admin] is true');

select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.has_league_role('44444444-4444-4444-4444-444444444444', '{owner,admin}'::public.league_role[]), false,
  'has_league_role: viewer C in [owner, admin] is false');
select is(public.has_league_role('44444444-4444-4444-4444-444444444444', '{viewer}'::public.league_role[]), true,
  'has_league_role: viewer C in [viewer] is true');

select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.has_league_role('44444444-4444-4444-4444-444444444444', '{owner,admin,viewer}'::public.league_role[]), false,
  'has_league_role: stranger D in [owner, admin, viewer] is false');
select is(public.has_league_role('44444444-4444-4444-4444-444444444444', '{}'::public.league_role[]), false,
  'has_league_role: empty array is false');
select is(public.has_league_role('44444444-4444-4444-4444-444444444444', null::public.league_role[]), false,
  'has_league_role: null array is false');
select is(public.has_league_role(null::uuid, '{owner,admin,viewer}'::public.league_role[]), false,
  'has_league_role: null league id is false');
reset role;

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select is(public.has_league_role('44444444-4444-4444-4444-444444444444', '{owner,admin,viewer}'::public.league_role[]), false,
  'has_league_role: anon is false');
reset role;

-- 21-23: no recursion into league_members RLS (own-row policy), no error inside a query on leagues
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.league_members where public.is_league_member(league_id)), 0,
  'recursion: stranger D reads no rows when the helper is used in a league_members policy-style filter');

select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.league_members where public.is_league_member(league_id)), 3,
  'recursion: admin B sees the three rows of its league through the helper (S56 admin read, no recursion, no error)');
select lives_ok($$ select count(*) from public.leagues where public.has_league_role(id, '{owner,admin}'::public.league_role[]) $$,
  'recursion: has_league_role inside a query on leagues as B does not error');
reset role;

-- 25-30: catalog settings of the three functions
select ok((select bool_and(prosecdef) from pg_proc where oid in (
  'public.is_league_member(uuid)'::regprocedure,
  'public.league_role(uuid)'::regprocedure,
  'public.has_league_role(uuid,public.league_role[])'::regprocedure)),
  'all three helpers are security definer');
select ok((select bool_and(provolatile = 's') from pg_proc where oid in (
  'public.is_league_member(uuid)'::regprocedure,
  'public.league_role(uuid)'::regprocedure,
  'public.has_league_role(uuid,public.league_role[])'::regprocedure)),
  'all three helpers are stable');
select ok((select bool_and(coalesce(proconfig, '{}') @> array['search_path=""']) from pg_proc where oid in (
  'public.is_league_member(uuid)'::regprocedure,
  'public.league_role(uuid)'::regprocedure,
  'public.has_league_role(uuid,public.league_role[])'::regprocedure)),
  'all three helpers have an empty search_path');
select ok(not exists (select 1 from pg_proc p, aclexplode(p.proacl) a where a.grantee = 0 and a.privilege_type = 'EXECUTE'
  and p.oid in ('public.is_league_member(uuid)'::regprocedure, 'public.league_role(uuid)'::regprocedure,
  'public.has_league_role(uuid,public.league_role[])'::regprocedure)),
  'public has no execute on the three helpers');
select ok((select bool_and(has_function_privilege('anon', oid, 'execute')) from pg_proc where oid in (
  'public.is_league_member(uuid)'::regprocedure,
  'public.league_role(uuid)'::regprocedure,
  'public.has_league_role(uuid,public.league_role[])'::regprocedure)),
  'anon has execute on all three helpers');
select ok((select bool_and(has_function_privilege('authenticated', oid, 'execute')) from pg_proc where oid in (
  'public.is_league_member(uuid)'::regprocedure,
  'public.league_role(uuid)'::regprocedure,
  'public.has_league_role(uuid,public.league_role[])'::regprocedure)),
  'authenticated has execute on all three helpers');

select * from finish();
rollback;
