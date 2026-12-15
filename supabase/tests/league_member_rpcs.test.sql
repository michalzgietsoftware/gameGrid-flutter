-- S122: league member management RPCs (migration 20261214180000) and the write path of league_members.
-- Matrix: the five RPCs x anon, stranger (authenticated, no membership), viewer, admin, owner. Each cell runs as the
-- real role with request.jwt.claims set and is rolled back, so every cell starts from the same fixtures.
-- Then: grants and catalogue checks, the e-mail rules (case, trim, blank, unconfirmed, unknown, ambiguous, banned,
-- deleted), already_member, the probe results (user_not_found and already_member are returned, not raised), the
-- e-mail visibility (owner sees addresses, admin does not), the order of list_league_members, the rate limit
-- (20 attempts per owner per hour, every outcome counted, the 21st refused, old rows removed), direct writes on league_members refused for every
-- API role, and no state left behind.
-- Fixed ids: league P = 1111...; owner O, admin A, viewer V, stranger S, target T (confirmed, not a member),
-- unconfirmed U, member W (viewer 'Anna'), extra X (confirmed, not a member), duplicate D1/D2 (same address, other case).
begin;
create extension if not exists pgtap with schema extensions;

-- one scalar call as a database role; writes never persist. Returns ok:<value> or error:<SQLSTATE>:<message>.
create function pg_temp.call_as(p_role text, p_uid text, p_sql text)
returns text
language plpgsql
as $$
declare
  v text := null;
begin
  perform set_config('request.jwt.claims',
    case when p_uid is null then json_build_object('role', p_role)::text
         else json_build_object('sub', p_uid, 'role', p_role)::text end, true);
  execute format('set local role %I', p_role);
  begin
    execute 'select (' || p_sql || ')::text' into v;
    v := 'ok:' || coalesce(v, 'null');
    raise exception 'matrix rollback';
  exception when others then
    if sqlerrm <> 'matrix rollback' then
      v := 'error:' || sqlstate || ':' || sqlerrm;
    end if;
  end;
  execute 'reset role';
  return v;
end;
$$;

-- the authenticated caller of the following statements (transaction-local; reset by the caller)
create function pg_temp.as_user(p_uid text)
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;

-- the owner's add calls in a row, counting one outcome: the number of results equal to p_result
create function pg_temp.probe_count(p_email text, p_n int, p_result text)
returns int
language plpgsql
as $$
declare
  i int;
  r text;
  n int := 0;
begin
  for i in 1..p_n loop
    select x.result into r
      from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', p_email, 'viewer') x;
    if r = p_result then
      n := n + 1;
    end if;
  end loop;
  return n;
end;
$$;

insert into auth.users (id, email, email_confirmed_at) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'rpc-owner@test.io', now()),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'rpc-admin@test.io', now()),
  ('cccccccc-0000-0000-0000-000000000003', 'rpc-viewer@test.io', now()),
  ('dddddddd-0000-0000-0000-000000000004', 'rpc-stranger@test.io', now()),
  ('eeeeeeee-0000-0000-0000-000000000005', 'rpc-target@test.io', now()),
  ('ffffffff-0000-0000-0000-000000000006', 'rpc-unconfirmed@test.io', null),
  ('88888888-0000-0000-0000-000000000008', 'rpc-extra@test.io', now()),
  ('99999999-0000-0000-0000-000000000009', 'rpc-anna@test.io', now()),
  ('12121212-0000-0000-0000-000000000012', 'rpc-dup@test.io', now()),
  ('34343434-0000-0000-0000-000000000034', 'RPC-DUP@test.io', now());

update public.profiles set full_name = 'Olga' where id = 'aaaaaaaa-0000-0000-0000-000000000001';
update public.profiles set full_name = 'Adam' where id = 'bbbbbbbb-0000-0000-0000-000000000002';
update public.profiles set full_name = 'Zofia' where id = 'cccccccc-0000-0000-0000-000000000003';
update public.profiles set full_name = 'Tomasz' where id = 'eeeeeeee-0000-0000-0000-000000000005';
update public.profiles set full_name = 'Anna' where id = '99999999-0000-0000-0000-000000000009';

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('11111111-1111-1111-1111-111111111111', 'P', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED');
insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'viewer'),
  ('11111111-1111-1111-1111-111111111111', '99999999-0000-0000-0000-000000000009', 'viewer');

-- the actors, in the column order of the expected arrays below
create temp table actors (ord int, label text, uid text, dbrole text);
insert into actors values
  (1, 'anon',     null,                                   'anon'),
  (2, 'stranger', 'dddddddd-0000-0000-0000-000000000004', 'authenticated'),
  (3, 'viewer',   'cccccccc-0000-0000-0000-000000000003', 'authenticated'),
  (4, 'admin',    'bbbbbbbb-0000-0000-0000-000000000002', 'authenticated'),
  (5, 'owner',    'aaaaaaaa-0000-0000-0000-000000000001', 'authenticated');

-- the matrix: one row per RPC and variant, expected outcome per actor (anon, stranger, viewer, admin, owner)
create temp table ops (id serial, rpc text, sql text, exp text[]);
insert into ops (rpc, sql, exp) values
('add_league_member_by_email (viewer, confirmed target)',
  $q$select r.result from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-target@test.io', 'viewer') r$q$,
  array['error:42501:permission denied for function add_league_member_by_email',
        'error:42501:not_league_owner', 'error:42501:not_league_owner', 'error:42501:not_league_owner',
        'ok:added']),
('add_league_member_by_email (role owner)',
  $q$public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-target@test.io', 'owner')$q$,
  array['error:42501:permission denied for function add_league_member_by_email',
        'error:42501:not_league_owner', 'error:42501:not_league_owner', 'error:42501:not_league_owner',
        'error:42501:role_not_grantable']),
('change_league_member_role (viewer to admin)',
  $q$select 'done' from public.change_league_member_role('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'admin')$q$,
  array['error:42501:permission denied for function change_league_member_role',
        'error:42501:not_league_owner', 'error:42501:not_league_owner', 'error:42501:not_league_owner',
        'ok:done']),
('change_league_member_role (owner row)',
  $q$select 'done' from public.change_league_member_role('11111111-1111-1111-1111-111111111111', 'aaaaaaaa-0000-0000-0000-000000000001', 'viewer')$q$,
  array['error:42501:permission denied for function change_league_member_role',
        'error:42501:not_league_owner', 'error:42501:not_league_owner', 'error:42501:not_league_owner',
        'error:42501:owner_row_locked']),
('change_league_member_role (to owner)',
  $q$select 'done' from public.change_league_member_role('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'owner')$q$,
  array['error:42501:permission denied for function change_league_member_role',
        'error:42501:not_league_owner', 'error:42501:not_league_owner', 'error:42501:not_league_owner',
        'error:42501:role_not_grantable']),
('remove_league_member (viewer)',
  $q$select 'done' from public.remove_league_member('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003')$q$,
  array['error:42501:permission denied for function remove_league_member',
        'error:42501:not_league_owner', 'error:42501:not_league_owner', 'error:42501:not_league_owner',
        'ok:done']),
('remove_league_member (owner row)',
  $q$select 'done' from public.remove_league_member('11111111-1111-1111-1111-111111111111', 'aaaaaaaa-0000-0000-0000-000000000001')$q$,
  array['error:42501:permission denied for function remove_league_member',
        'error:42501:not_league_owner', 'error:42501:not_league_owner', 'error:42501:not_league_owner',
        'error:42501:owner_row_locked']),
('leave_league',
  $q$select 'done' from public.leave_league('11111111-1111-1111-1111-111111111111')$q$,
  array['error:42501:permission denied for function leave_league',
        'error:42501:not_league_member', 'ok:done', 'ok:done', 'error:42501:owner_cannot_leave']),
('list_league_members (rows)',
  $q$select count(*) from public.list_league_members('11111111-1111-1111-1111-111111111111')$q$,
  array['error:42501:permission denied for function list_league_members',
        'error:42501:not_league_admin', 'error:42501:not_league_admin', 'ok:4', 'ok:4']);

-- 1-45: the matrix (9 operations x 5 actors); then 52 further assertions
select plan((select count(*)::int from ops) * 5 + 52);

select is(pg_temp.call_as(a.dbrole, a.uid, o.sql), o.exp[a.ord], o.rpc || ' / ' || a.label)
from ops o cross join actors a
order by o.id, a.ord;

-- 46-51: grants and catalogue of the five functions
select is((select count(*)::int from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('add_league_member_by_email', 'change_league_member_role', 'remove_league_member', 'leave_league', 'list_league_members')), 5,
  'the five RPCs exist, one signature each');
select ok((select bool_and(has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute'))
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('add_league_member_by_email', 'change_league_member_role', 'remove_league_member', 'leave_league', 'list_league_members')),
  'authenticated may execute the five RPCs and anon may not');
select ok(not exists (select 1 from pg_proc p, aclexplode(p.proacl) a
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('add_league_member_by_email', 'change_league_member_role', 'remove_league_member', 'leave_league', 'list_league_members')
    and a.grantee = 0),
  'PUBLIC has no EXECUTE on the five RPCs');
select ok((select bool_and(p.prosecdef) from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('add_league_member_by_email', 'change_league_member_role', 'remove_league_member', 'leave_league', 'list_league_members')),
  'the five RPCs are security definer');
select ok((select bool_and(exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%') and not exists (select 1 from unnest(p.proconfig) c where c like '%public%'))
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('add_league_member_by_email', 'change_league_member_role', 'remove_league_member', 'leave_league', 'list_league_members')),
  'the five RPCs pin an empty search_path');
select is((select count(*)::int from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('add_league_member_by_email', 'change_league_member_role', 'remove_league_member')
    and p.prosrc ilike '%for update%'), 3,
  'the owner actions (add, change, remove) lock the league row for update');

-- 52-56: the rate-limit store is closed to the API roles
select ok((select relrowsecurity from pg_class where oid = 'public.league_member_add_attempts'::regclass), 'RLS is on for the rate-limit store');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'league_member_add_attempts'), 0,
  'the rate-limit store has no policy');
select is((select count(*)::int from unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER']) pr
  cross join unnest(array['anon', 'authenticated']) rl
  where has_table_privilege(rl::name, 'public.league_member_add_attempts', pr)), 0,
  'anon and authenticated hold no privilege on the rate-limit store');
set local role anon;
select throws_ok($$ select count(*) from public.league_member_add_attempts $$, '42501', null,
  'anon cannot read the rate-limit store');
reset role;
set local role authenticated;
select throws_ok($$ select count(*) from public.league_member_add_attempts $$, '42501', null,
  'authenticated cannot read the rate-limit store');
reset role;

-- 57-58: league_members keeps no write policy and no write grant for the API roles
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'league_members' and cmd <> 'SELECT'), 0,
  'league_members keeps no write policy');
select is((select count(*)::int from unnest(array['INSERT', 'UPDATE', 'DELETE']) pr
  cross join unnest(array['anon', 'authenticated']) rl
  where has_table_privilege(rl::name, 'public.league_members', pr)), 0,
  'anon and authenticated hold no write grant on league_members');

-- 59-64: a direct write on league_members is refused for every API role
set local role anon;
select throws_ok($$ insert into public.league_members (league_id, user_id, role)
  values ('11111111-1111-1111-1111-111111111111', 'eeeeeeee-0000-0000-0000-000000000005', 'viewer') $$, '42501', null,
  'anon cannot insert a membership');
select throws_ok($$ update public.league_members set role = 'admin' $$, '42501', null,
  'anon cannot update a membership');
select throws_ok($$ delete from public.league_members $$, '42501', null,
  'anon cannot delete a membership');
reset role;
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select throws_ok($$ insert into public.league_members (league_id, user_id, role)
  values ('11111111-1111-1111-1111-111111111111', 'eeeeeeee-0000-0000-0000-000000000005', 'viewer') $$, '42501', null,
  'the owner cannot insert a membership directly');
select throws_ok($$ update public.league_members set role = 'admin' where user_id = 'cccccccc-0000-0000-0000-000000000003' $$, '42501', null,
  'the owner cannot update a membership directly');
select throws_ok($$ delete from public.league_members where user_id = 'cccccccc-0000-0000-0000-000000000003' $$, '42501', null,
  'the owner cannot delete a membership directly');
reset role;

-- 65-74: e-mail rules of add_league_member_by_email (owner); the match returns added, the probes return a result
savepoint s_add_rules;
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select is((select r.result from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', '  RPC-Target@Test.IO ', 'viewer') r), 'added',
  'the e-mail is trimmed and matched case-insensitively');
reset role;
rollback to savepoint s_add_rules;

savepoint s_add_rules2;
insert into auth.users (id, email, email_confirmed_at, banned_until) values
  ('77777777-0000-0000-0000-000000000007', 'rpc-banned@test.io', now(), now() + interval '1 day');
insert into auth.users (id, email, email_confirmed_at, deleted_at) values
  ('56565656-0000-0000-0000-000000000056', 'rpc-deleted@test.io', now(), now());
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select is((select r.result from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-unconfirmed@test.io', 'viewer') r), 'user_not_found',
  'an unconfirmed account is user_not_found');
select is((select r.result from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'nobody@test.io', 'viewer') r), 'user_not_found',
  'an unknown address is user_not_found');
select is((select r.user_id from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'nobody@test.io', 'viewer') r), null::uuid,
  'a probe result carries no user id');
select is((select r.result from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-dup@test.io', 'viewer') r), 'user_not_found',
  'two accounts with the same address (other case) are user_not_found, never one of them');
select is((select r.result from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', '   ', 'viewer') r), 'user_not_found',
  'a blank address is user_not_found (counted)');
select is((select r.result from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-banned@test.io', 'viewer') r), 'user_not_found',
  'a banned account (banned_until in the future) is user_not_found');
select is((select r.result from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-deleted@test.io', 'viewer') r), 'user_not_found',
  'a deleted account (deleted_at set) is user_not_found');
select is((select r.result from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-admin@test.io', 'viewer') r), 'already_member',
  'an address of a current member is already_member');
select is((select r.result from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-owner@test.io', 'viewer') r), 'already_member',
  'the owner cannot add their own address (already_member)');
reset role;
rollback to savepoint s_add_rules2;

-- 75: a target that is not a member gives the role change refusal
savepoint s_change_missing;
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select throws_ok($$ select 'done' from public.change_league_member_role('11111111-1111-1111-1111-111111111111', 'eeeeeeee-0000-0000-0000-000000000005', 'admin') $$,
  'P0002', 'member_not_found', 'changing the role of a non-member is member_not_found');
reset role;
rollback to savepoint s_change_missing;

-- 76-79: e-mail visibility and order of list_league_members (owner sees addresses, admin does not)
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000002');
select is((select count(*)::int from public.list_league_members('11111111-1111-1111-1111-111111111111') l where l.email is not null), 0,
  'an admin sees no e-mail address of any member');
select is((select count(*)::int from public.list_league_members('11111111-1111-1111-1111-111111111111') l where l.full_name is not null), 4,
  'an admin sees the full names');
reset role;
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select is((select array_agg(l.user_id::text) from public.list_league_members('11111111-1111-1111-1111-111111111111') l),
  array['aaaaaaaa-0000-0000-0000-000000000001', 'bbbbbbbb-0000-0000-0000-000000000002',
        '99999999-0000-0000-0000-000000000009', 'cccccccc-0000-0000-0000-000000000003']::text[],
  'the owner sees the list in order: owner, admin, then viewers by name (Anna before Zofia)');
reset role;
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select is((select count(*)::int from public.list_league_members('11111111-1111-1111-1111-111111111111') l where l.email is not null), 4,
  'the owner sees the e-mail address of every member');
reset role;

-- 80-83: the rate limit: 20 attempts per owner per hour, the 21st refused; rows older than an hour are removed
savepoint s_rate;
insert into public.league_member_add_attempts (owner_id, attempted_at)
  select 'aaaaaaaa-0000-0000-0000-000000000001', now() from generate_series(1, 19);
insert into public.league_member_add_attempts (owner_id, attempted_at)
  values ('aaaaaaaa-0000-0000-0000-000000000001', now() - interval '2 hours');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select is((select r.user_id from public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-target@test.io', 'viewer') r),
  'eeeeeeee-0000-0000-0000-000000000005'::uuid, 'the 20th add of the hour is allowed and adds the target');
select throws_ok($$ select public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-extra@test.io', 'viewer') $$,
  '42501', 'rate_limited', 'the 21st add of the hour is refused');
reset role;
select is((select count(*)::int from public.league_members where user_id = '88888888-0000-0000-0000-000000000008'), 0,
  'the refused add left no membership');
select is((select count(*)::int from public.league_member_add_attempts where owner_id = 'aaaaaaaa-0000-0000-0000-000000000001'), 20,
  'the owner has 20 attempts in the window (the attempt older than an hour is gone)');
rollback to savepoint s_rate;

-- 84-91: failing probes are counted too (user_not_found and already_member); the attempt after 20 is refused
-- whatever its outcome
savepoint s_probe_count;
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select is(pg_temp.probe_count('nobody@test.io', 20, 'user_not_found'), 20,
  'twenty probes of an unknown address each return user_not_found');
select throws_ok($$ select public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-target@test.io', 'viewer') $$,
  '42501', 'rate_limited', 'the 21st attempt is refused after twenty failing probes');
reset role;
select is((select count(*)::int from public.league_member_add_attempts where owner_id = 'aaaaaaaa-0000-0000-0000-000000000001'), 20,
  'the twenty failing probes are counted in the store');
rollback to savepoint s_probe_count;

savepoint s_probe_mix;
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select is(pg_temp.probe_count('nobody@test.io', 7, 'user_not_found'), 7,
  'seven probes of an unknown address return user_not_found');
select is(pg_temp.probe_count('rpc-admin@test.io', 6, 'already_member'), 6,
  'six probes of a current member return already_member');
select is(pg_temp.probe_count('   ', 7, 'user_not_found'), 7,
  'seven blank-address probes return user_not_found');
select throws_ok($$ select public.add_league_member_by_email('11111111-1111-1111-1111-111111111111', 'rpc-admin@test.io', 'viewer') $$,
  '42501', 'rate_limited', 'the 21st attempt is refused whatever its outcome (a member probe here)');
reset role;
select is((select count(*)::int from public.league_member_add_attempts where owner_id = 'aaaaaaaa-0000-0000-0000-000000000001'), 20,
  'mixed outcomes count together: 20 attempts in the store');
rollback to savepoint s_probe_mix;

-- 92-97 (no state left behind): after the savepoints, the fixtures are unchanged
select is((select count(*)::int from public.league_members where league_id = '11111111-1111-1111-1111-111111111111'), 4,
  'the league has its four fixture memberships (no add or change survived)');
select is((select count(*)::int from public.league_members where user_id = 'eeeeeeee-0000-0000-0000-000000000005'), 0,
  'the target is not a member after the tests');
select is((select count(*)::int from public.league_member_add_attempts), 0,
  'no rate-limit row survived the tests');
select is((select role::text from public.league_members where league_id = '11111111-1111-1111-1111-111111111111' and user_id = 'cccccccc-0000-0000-0000-000000000003'), 'viewer',
  'the viewer keeps the viewer role after the tests');
select is((select count(*)::int from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 1,
  'the league survives the tests');
select is((select count(*)::int from public.league_members where league_id = '11111111-1111-1111-1111-111111111111' and role = 'owner'), 1,
  'the league keeps exactly one owner row');

select * from finish();
rollback;
