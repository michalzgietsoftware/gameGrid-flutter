-- referee assignment states (S63): the referee role (user_capabilities), the states of match_referees
-- (pending, confirmed, declined, expired, revoked), the assignment RPCs, the expiry job, and the RLS matrix of
-- match_referees, matches and match_live by actor and state. Actors are switched with pg_temp.as_user (role
-- authenticated, request.jwt.claims sub) and back with pg_temp.as_postgres.
begin;
create extension if not exists pgtap with schema extensions;
select plan(110);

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

-- users: O owner, A admin, V viewer, S stranger, P referee (declares the role in the test), C referee (role
-- granted in the fixtures), N user without the role
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@states.test.io'),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'admin@states.test.io'),
  ('aaaaaaaa-0000-0000-0000-000000000003', 'viewer@states.test.io'),
  ('aaaaaaaa-0000-0000-0000-000000000004', 'stranger@states.test.io'),
  ('aaaaaaaa-0000-0000-0000-000000000005', 'pending@states.test.io'),
  ('aaaaaaaa-0000-0000-0000-000000000006', 'confirmed@states.test.io'),
  ('aaaaaaaa-0000-0000-0000-000000000007', 'norole@states.test.io');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('b0000000-0000-0000-0000-000000000001', 'States Cup', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false);

insert into public.league_members (league_id, user_id, role) values
  ('b0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000002', 'admin'),
  ('b0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000003', 'viewer');

insert into public.teams (id, league_id, name) values
  ('b1000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', 'Alpha'),
  ('b1000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000001', 'Bravo');

-- M1 to M3, M5, M6, M9, M10 are scheduled in the future; M4 started an hour ago (expiry); M8 is finished below
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('c0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', now() + interval '2 days'),
  ('c0000000-0000-0000-0000-000000000002', 'b0000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', now() + interval '3 days'),
  ('c0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', now() + interval '4 days'),
  ('c0000000-0000-0000-0000-000000000004', 'b0000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', now() - interval '1 hour'),
  ('c0000000-0000-0000-0000-000000000005', 'b0000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', now() + interval '5 days'),
  ('c0000000-0000-0000-0000-000000000006', 'b0000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', now() + interval '6 days'),
  ('c0000000-0000-0000-0000-000000000008', 'b0000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', now() + interval '7 days'),
  ('c0000000-0000-0000-0000-000000000009', 'b0000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', now() + interval '8 days'),
  ('c0000000-0000-0000-0000-00000000000a', 'b0000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', now() + interval '9 days');

-- C holds the referee role from the fixtures (granted by the owner, S137); P gets it from the owner in the test, N never does
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000006', 'referee', 'granted');

-- M8 is finished before any assignment (the owner's direct entry, as postgres)
update public.matches
set status = 'FINISHED', home_score = 3, away_score = 0,
    set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb
where id = 'c0000000-0000-0000-0000-000000000008';

-- 1-7: schema
select has_column('public', 'match_referees', 'status', 'match_referees has a status column');
select is(enum_range(null::public.match_referee_status)::text, '{pending,confirmed,declined,expired,revoked}',
  'the assignment states are pending, confirmed, declined, expired and revoked');
select ok((select column_default from information_schema.columns
           where table_schema = 'public' and table_name = 'match_referees' and column_name = 'status') like '%pending%',
  'a new assignment defaults to pending');
select ok((select relrowsecurity from pg_class where oid = 'public.user_capabilities'::regclass), 'RLS is enabled on user_capabilities');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'user_capabilities'), 1,
  'user_capabilities has one policy (own rows)');
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and indexname = 'match_referees_one_active_idx'
                  and indexdef like '%pending%confirmed%'), 'one active assignment per match is a partial unique index');
select ok(not exists (select 1 from pg_policies where schemaname = 'public' and policyname = 'match_referees_delete_owner'),
  'match_referees_delete_owner is dropped');

-- 8-12: grants
select ok(not has_function_privilege('anon', 'public.assign_match_referee(uuid,uuid)', 'execute')
  and not has_function_privilege('anon', 'public.respond_match_referee(uuid,boolean)', 'execute')
  and not has_function_privilege('anon', 'public.unassign_match_referee(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.set_referee_capability(boolean)', 'execute')
  and not has_function_privilege('anon', 'public.has_capability(uuid,text)', 'execute'),
  'anon cannot execute the S63 functions');
select ok(has_function_privilege('authenticated', 'public.assign_match_referee(uuid,uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.respond_match_referee(uuid,boolean)', 'execute')
  and has_function_privilege('authenticated', 'public.unassign_match_referee(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.set_referee_capability(boolean)', 'execute')
  and has_function_privilege('authenticated', 'public.has_capability(uuid,text)', 'execute'),
  'authenticated executes the S63 RPCs and has_capability');
select ok(not has_function_privilege('authenticated', 'public.expire_pending_match_referees()', 'execute')
  and not has_function_privilege('anon', 'public.expire_pending_match_referees()', 'execute'),
  'the expiry function is not granted to clients');
select ok(not has_table_privilege('authenticated', 'public.match_referees', 'delete'), 'authenticated has no delete privilege on match_referees');
select ok(not has_table_privilege('authenticated', 'public.match_referees', 'insert')
  and not has_table_privilege('authenticated', 'public.match_referees', 'update'),
  'authenticated has no insert or update privilege on match_referees');

-- 13-16: anon
select pg_temp.as_anon();
select throws_ok($$ select count(*) from public.user_capabilities $$, '42501', null, 'anon cannot read user_capabilities');
select throws_ok($$ select public.assign_match_referee('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000005') $$,
  '42501', null, 'anon cannot assign a referee');
select throws_ok($$ select count(*) from public.match_referees $$, '42501', null, 'anon cannot read match_referees');
select is((select count(*)::int from public.matches where id = 'c0000000-0000-0000-0000-000000000001'), 0,
  'anon reads no match of a private league');
select pg_temp.as_postgres();

-- 17-25: the referee role (the owner grants it to P, S is a stranger, N has never had it)
-- S137: a user cannot declare the role; the owner grants it (source granted), so the claim tests below stay valid
select pg_temp.as_postgres();
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000005', 'referee', 'granted');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select throws_ok($$ select public.set_referee_capability(true) $$, 'P0001', 'role_granted_by_admin',
  'a user cannot declare the referee role in the profile (granted by the owner, decision 0023)');
select is(public.has_capability('aaaaaaaa-0000-0000-0000-000000000005', 'referee'), true, 'the role granted by the owner is held');
select is(public.has_capability('aaaaaaaa-0000-0000-0000-000000000005', 'nonsense'), false, 'an unknown capability name is false, not an error');
select throws_ok($$ select public.set_referee_capability(null) $$, 'P0001', 'invalid_argument', 'a null capability request is refused');
select is((select count(*)::int from public.user_capabilities), 1, 'the referee reads own capability row');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000004');
select is((select count(*)::int from public.user_capabilities), 0, 'a stranger reads no capability row');
select throws_ok($$ insert into public.user_capabilities (user_id, capability) values ('aaaaaaaa-0000-0000-0000-000000000004', 'referee') $$,
  '42501', null, 'a client cannot grant the role directly');
select throws_ok($$ delete from public.user_capabilities $$, '42501', null, 'a client cannot withdraw the role directly');
select is(public.has_capability('aaaaaaaa-0000-0000-0000-000000000007', 'referee'), false, 'a user who never declared the role does not hold it');
select pg_temp.as_postgres();

-- 26-31: assign (stranger and viewer refused, admin assigns, refusals by order of checks)
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000004');
select throws_ok($$ select public.assign_match_referee('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000005') $$,
  '42501', 'not_league_admin', 'a stranger cannot assign a referee');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000003');
select throws_ok($$ select public.assign_match_referee('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000005') $$,
  '42501', 'not_league_admin', 'a viewer cannot assign a referee');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select is(public.assign_match_referee('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000005') ->> 'status',
  'pending', 'an admin assigns a referee with the role; the assignment is pending');
select throws_ok($$ select public.assign_match_referee('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000006') $$,
  'P0001', 'match_already_has_referee', 'a second active assignment of the match is refused by the RPC');
select throws_ok($$ select public.assign_match_referee('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000007') $$,
  'P0001', 'not_a_referee', 'a user without the referee role cannot be assigned');
select throws_ok($$ select public.assign_match_referee('c0000000-0000-0000-0000-000000000008', 'aaaaaaaa-0000-0000-0000-000000000005') $$,
  'P0001', 'match_finished', 'a finished match cannot get a referee');
select pg_temp.as_postgres();

-- 32-45: respond and state changes on M1 (P)
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000004');
select throws_ok($$ select public.respond_match_referee('c0000000-0000-0000-0000-000000000001', true) $$,
  '42501', 'not_match_referee', 'a stranger cannot answer an assignment');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select throws_ok($$ select public.respond_match_referee('c0000000-0000-0000-0000-000000000001', null) $$,
  'P0001', 'invalid_argument', 'a null answer is refused');
select is(public.respond_match_referee('c0000000-0000-0000-0000-000000000001', false) ->> 'status', 'declined', 'a pending referee declines');
select throws_ok($$ select public.respond_match_referee('c0000000-0000-0000-0000-000000000001', false) $$,
  'P0001', 'assignment_not_pending', 'a declined assignment cannot be declined again');
select throws_ok($$ select public.respond_match_referee('c0000000-0000-0000-0000-000000000001', true) $$,
  'P0001', 'assignment_not_pending', 'a declined assignment cannot be accepted');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select is(public.assign_match_referee('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000005') ->> 'status',
  'pending', 'a declined slot is assigned again to the same person, back to pending');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select is(public.respond_match_referee('c0000000-0000-0000-0000-000000000001', true) ->> 'status', 'confirmed', 'a pending referee accepts; the assignment is confirmed');
select throws_ok($$ select public.respond_match_referee('c0000000-0000-0000-0000-000000000001', true) $$,
  'P0001', 'assignment_not_pending', 'a confirmed assignment cannot be accepted again');
select is(public.respond_match_referee('c0000000-0000-0000-0000-000000000001', false) ->> 'status', 'declined',
  'a confirmed referee withdraws before the start; the slot is free');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select is(public.assign_match_referee('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000005') ->> 'status',
  'pending', 'after a withdrawal the admin assigns the referee again');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000003');
select throws_ok($$ select public.unassign_match_referee('c0000000-0000-0000-0000-000000000001') $$,
  '42501', 'not_league_admin', 'a viewer cannot unassign a referee');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select is(public.unassign_match_referee('c0000000-0000-0000-0000-000000000001') ->> 'status', 'revoked', 'the admin revokes the active referee');
select throws_ok($$ select public.unassign_match_referee('c0000000-0000-0000-0000-000000000001') $$,
  'P0001', 'no_active_referee', 'a second unassign finds no active referee');
select is(public.assign_match_referee('c0000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000005') ->> 'status',
  'pending', 'a revoked slot can be assigned again');
select pg_temp.as_postgres();

-- 46-51: M2, a confirmed referee starts the match; the live match cannot be unassigned or assigned
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select is(public.assign_match_referee('c0000000-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000006') ->> 'status',
  'pending', 'the admin assigns the confirmed-role user C to M2');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000006');
select is(public.respond_match_referee('c0000000-0000-0000-0000-000000000002', true) ->> 'status', 'confirmed', 'C accepts M2');
select is((public.start_match('c0000000-0000-0000-0000-000000000002', true) ->> 'rev')::int, 0, 'the confirmed referee starts M2');
select throws_ok($$ select public.respond_match_referee('c0000000-0000-0000-0000-000000000002', false) $$,
  'P0001', 'match_already_started', 'a referee cannot withdraw after the start');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select throws_ok($$ select public.assign_match_referee('c0000000-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000005') $$,
  'P0001', 'match_already_started', 'a started match cannot get another referee');
select throws_ok($$ select public.unassign_match_referee('c0000000-0000-0000-0000-000000000002') $$,
  'P0001', 'match_is_live', 'a live match is not unassigned (use abort_live_match)');
select pg_temp.as_postgres();

-- 52-62: M3, a pending referee cannot start, push, submit or flag statistics; accepting unlocks the start
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select is(public.assign_match_referee('c0000000-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000005') ->> 'status',
  'pending', 'the admin assigns P to M3 (pending)');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select is((select count(*)::int from public.matches where id = 'c0000000-0000-0000-0000-000000000003'), 1,
  'a pending referee reads the match to decide');
select is(public.is_match_referee('c0000000-0000-0000-0000-000000000003'), false, 'is_match_referee is false while pending');
select is(public.is_match_referee_any('c0000000-0000-0000-0000-000000000003'), true, 'is_match_referee_any is true while pending');
select is((select count(*)::int from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000003'), 1,
  'a pending referee reads its own assignment');
select throws_ok($$ select public.start_match('c0000000-0000-0000-0000-000000000003', true) $$,
  '42501', 'not_match_referee', 'a pending referee cannot start the match');
select throws_ok($$ select public.push_match_live('c0000000-0000-0000-0000-000000000003', 1, '{}'::jsonb) $$,
  '42501', 'not_match_referee', 'a pending referee cannot push the live state');
select throws_ok($$ select public.submit_match_result('c0000000-0000-0000-0000-000000000003', 3::smallint, 0::smallint, '{"sets":[]}'::jsonb) $$,
  '42501', 'not_match_referee', 'a pending referee cannot submit a result');
select throws_ok($$ select public.set_match_stats_status('c0000000-0000-0000-0000-000000000003', 'recording') $$,
  '42501', 'not_match_participant', 'a pending referee cannot flag statistics');
select throws_ok($$ update public.match_referees set status = 'confirmed' where match_id = 'c0000000-0000-0000-0000-000000000003' $$,
  '42501', null, 'a referee cannot confirm an assignment by a direct update');
select is(public.respond_match_referee('c0000000-0000-0000-0000-000000000003', true) ->> 'status', 'confirmed', 'P accepts M3');
select is((public.start_match('c0000000-0000-0000-0000-000000000003', true) ->> 'rev')::int, 0, 'after accepting, P starts M3');
select pg_temp.as_postgres();

-- 63-68: expiry job on M4 (a pending assignment whose start has passed). Assigning to a past match is refused,
-- so the pending row is written here as postgres (what the assignment looked like before the start passed).
select pg_temp.as_postgres();
insert into public.match_referees (match_id, referee_user_id, assigned_by, source, status)
  values ('c0000000-0000-0000-0000-000000000004', 'aaaaaaaa-0000-0000-0000-000000000006', 'aaaaaaaa-0000-0000-0000-000000000001', 'owner', 'pending');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select throws_ok($$ select public.assign_match_referee('c0000000-0000-0000-0000-000000000004', 'aaaaaaaa-0000-0000-0000-000000000005') $$,
  'P0001', 'match_already_started', 'an assignment to a match whose scheduled start has passed is refused');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000006');
select throws_ok($$ select public.respond_match_referee('c0000000-0000-0000-0000-000000000004', true) $$,
  'P0001', 'assignment_not_pending', 'a pending assignment cannot be accepted after the scheduled start');
select is((select count(*)::int from public.matches where id = 'c0000000-0000-0000-0000-000000000004'), 1,
  'a pending referee of a past match still reads it until it expires');
select pg_temp.as_postgres();
select is(public.expire_pending_match_referees(), 1, 'the expiry job expires the pending assignment whose start has passed');
select is((select status::text from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000004'
           and referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000006'), 'expired', 'the assignment is expired');
select is((select status::text from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000003'
           and referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000005'), 'confirmed', 'the expiry job leaves confirmed assignments alone');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select throws_ok($$ select public.expire_pending_match_referees() $$, '42501', null, 'a signed-in user cannot run the expiry job');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000006');
select is((select count(*)::int from public.matches where id = 'c0000000-0000-0000-0000-000000000004'), 0,
  'an expired assignment no longer reads its match');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select throws_ok($$ select public.assign_match_referee('c0000000-0000-0000-0000-000000000004', 'aaaaaaaa-0000-0000-0000-000000000006') $$,
  'P0001', 'match_already_started', 'an expired slot of a past match is not assigned again');
select pg_temp.as_postgres();

-- 69-78: switching the role off declines the open assignments of the user (not started ones)
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select is(public.assign_match_referee('c0000000-0000-0000-0000-000000000005', 'aaaaaaaa-0000-0000-0000-000000000005') ->> 'status',
  'pending', 'the admin assigns P to M5 (pending)');
select is(public.assign_match_referee('c0000000-0000-0000-0000-000000000006', 'aaaaaaaa-0000-0000-0000-000000000005') ->> 'status',
  'pending', 'the admin assigns P to M6 (pending)');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select is(public.respond_match_referee('c0000000-0000-0000-0000-000000000006', true) ->> 'status', 'confirmed', 'P confirms M6');
select lives_ok($$ select public.set_referee_capability(false) $$, 'P withdraws the referee role');
select pg_temp.as_postgres();
select is((select status::text from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000005'
           and referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000005'), 'declined', 'switching the role off declines a pending assignment');
select is((select status::text from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000006'
           and referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000005'), 'declined', 'switching the role off declines a confirmed, not started assignment');
select is((select status::text from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000001'
           and referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000005'), 'declined', 'switching the role off declines the pending assignment of M1');
select is((select status::text from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000003'
           and referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000005'), 'confirmed', 'a started match keeps its confirmed referee');
select ok(not exists (select 1 from public.user_capabilities where user_id = 'aaaaaaaa-0000-0000-0000-000000000005'),
  'the role row is removed');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select throws_ok($$ select public.assign_match_referee('c0000000-0000-0000-0000-000000000005', 'aaaaaaaa-0000-0000-0000-000000000005') $$,
  'P0001', 'not_a_referee', 'a user without the role cannot be assigned again');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select throws_ok($$ select public.set_referee_capability(true) $$, 'P0001', 'role_granted_by_admin', 'P cannot declare the role again');
select is((select status::text from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000005'
           and referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000005'), 'declined', 'declining is not undone by a refused declaration');
select pg_temp.as_postgres();

-- 79-85: QR claims. N (no role) is refused before the token and nothing is recorded; then N declares and claims.
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select set_config('test.inv9', public.create_referee_invite('c0000000-0000-0000-0000-000000000009')::text, true);
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000007');
select is(public.claim_match_referee('c0000000-0000-0000-0000-000000000009', current_setting('test.inv9')::jsonb ->> 'token'),
  '{"error":"referee_role_required"}'::jsonb, 'a claim without the referee role returns referee_role_required');
select pg_temp.as_postgres();
select is((select count(*)::int from public.match_referee_claim_attempts where user_id = 'aaaaaaaa-0000-0000-0000-000000000007'), 0,
  'the refusal records no failed attempt');
select ok((select claimed_at is null from public.match_referee_invites where match_id = 'c0000000-0000-0000-0000-000000000009' and revoked_at is null),
  'the token is left unclaimed');
select ok(not exists (select 1 from public.user_capabilities where user_id = 'aaaaaaaa-0000-0000-0000-000000000007'),
  'the refused claim does not create the role');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000007');
select throws_ok($$ select public.set_referee_capability(true) $$, 'P0001', 'role_granted_by_admin', 'N cannot declare the role in the profile');
select pg_temp.as_postgres();
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000007', 'referee', 'granted');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000007');
select is(public.claim_match_referee('c0000000-0000-0000-0000-000000000009', current_setting('test.inv9')::jsonb ->> 'token') ->> 'match_id',
  'c0000000-0000-0000-0000-000000000009', 'with the role the same token claims the match');
select pg_temp.as_postgres();
select is((select status::text from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000009'
           and referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000007'), 'confirmed', 'a claim creates a confirmed assignment');

-- M10: a pending assignment of P is confirmed by the QR claim of P
-- the owner grants P the role again (S137: no self-declaration), so the admin can assign P
select pg_temp.as_postgres();
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000005', 'referee', 'granted');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select is(public.assign_match_referee('c0000000-0000-0000-0000-00000000000a', 'aaaaaaaa-0000-0000-0000-000000000005') ->> 'status',
  'pending', 'the admin assigns P to M10 (pending)');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select set_config('test.inv10', public.create_referee_invite('c0000000-0000-0000-0000-00000000000a')::text, true);
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select is(public.claim_match_referee('c0000000-0000-0000-0000-00000000000a', current_setting('test.inv10')::jsonb ->> 'token') ->> 'match_id',
  'c0000000-0000-0000-0000-00000000000a', 'P claims M10 with the token');
select pg_temp.as_postgres();
select is((select status::text from public.match_referees where match_id = 'c0000000-0000-0000-0000-00000000000a'
           and referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000005'), 'confirmed', 'the claim confirms the own pending assignment');

-- RLS by state. Final states: M1 P declined; M2 C confirmed and live; M3 P confirmed and live; M4 C pending;
-- M5 and M6 P declined; M9 N confirmed; M10 P confirmed.
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select is((select count(*)::int from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000001'), 1,
  'the owner reads the assignments of own league, including declined ones');
select throws_ok($$ update public.match_referees set status = 'confirmed' where match_id = 'c0000000-0000-0000-0000-000000000001' $$,
  '42501', null, 'the owner cannot change an assignment directly');
select throws_ok($$ insert into public.match_referees (match_id, referee_user_id) values
  ('c0000000-0000-0000-0000-000000000005', 'aaaaaaaa-0000-0000-0000-000000000006') $$, '42501', null, 'the owner cannot insert an assignment directly');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select is((select count(*)::int from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000001'), 1,
  'an admin reads the assignments of the league');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000003');
select is((select count(*)::int from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000001'), 0,
  'a viewer reads no assignment rows');
select is((select count(*)::int from public.matches where id = 'c0000000-0000-0000-0000-000000000003'), 1,
  'a viewer reads the matches of a private league');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000004');
select is((select count(*)::int from public.match_referees where match_id = 'c0000000-0000-0000-0000-000000000001'), 0,
  'a stranger reads no assignment rows');
select is((select count(*)::int from public.matches where id = 'c0000000-0000-0000-0000-000000000003'), 0,
  'a stranger reads no match of a private league');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select is((select count(*)::int from public.match_referees where referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000005'), 5,
  'a referee reads own assignments in every state');
select is((select count(*)::int from public.matches where id = 'c0000000-0000-0000-0000-000000000001'), 0,
  'a declined referee loses the match');
select is((select count(*)::int from public.matches where id = 'c0000000-0000-0000-0000-000000000003'), 1,
  'a confirmed referee reads its match');
select is((select count(*)::int from public.match_live where match_id = 'c0000000-0000-0000-0000-000000000002'), 0,
  'a referee reads the live state of a match it is not assigned to');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000006');
select is((select count(*)::int from public.matches where id = 'c0000000-0000-0000-0000-000000000004'), 0,
  'an expired referee of a past match reads nothing (the slot is not assigned again)');
select is((select count(*)::int from public.match_live where match_id = 'c0000000-0000-0000-0000-000000000002'), 1,
  'a confirmed referee reads the live state of its match');
select is((select count(*)::int from public.matches where id = 'c0000000-0000-0000-0000-000000000001'), 0,
  'a referee of another match reads no unrelated match');
select pg_temp.as_postgres();

-- the one active assignment per match: the index refuses a second one, even written directly
select throws_ok($$ insert into public.match_referees (match_id, referee_user_id, status) values
  ('c0000000-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000006', 'pending') $$,
  '23505', null, 'a second active assignment of a match is refused by the index');

select * from finish();
rollback;
