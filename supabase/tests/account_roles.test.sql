-- account roles (S137, decision 0023): organizer and team_owner gate league and team creation, the referee role is
-- granted only by the platform owner, the owner helper admin_set_account_role, my_account_roles(), grants, and the
-- backfill of existing owners. Actors are switched with pg_temp.as_user (role authenticated, request.jwt.claims sub)
-- and back with pg_temp.as_postgres. The helper is called as postgres (the platform owner's SQL editor).
begin;
create extension if not exists pgtap with schema extensions;
select plan(48);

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
-- 0. catalogue: enum values, source check, grants
--
select is(enum_range(null::public.user_capability)::text, '{referee,organizer,team_owner,platform_admin}',
  'the account roles are referee, organizer, team_owner and platform_admin');
select ok(not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace,
         aclexplode(p.proacl) a
    where n.nspname = 'public'
      and p.proname in ('admin_set_account_role', 'decline_open_referee_assignments')
      and a.grantee = 0),
  'admin_set_account_role and decline_open_referee_assignments are not executable by PUBLIC');
select function_privs_are('public', 'admin_set_account_role', array['text', 'user_capability', 'boolean'],
  'anon', array[]::text[], 'anon cannot execute admin_set_account_role');
select function_privs_are('public', 'admin_set_account_role', array['text', 'user_capability', 'boolean'],
  'authenticated', array[]::text[], 'authenticated cannot execute admin_set_account_role');
select function_privs_are('public', 'admin_set_account_role', array['text', 'user_capability', 'boolean'],
  'service_role', array[]::text[], 'service_role cannot execute admin_set_account_role');
select ok(not has_function_privilege('authenticated', 'public.decline_open_referee_assignments(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.decline_open_referee_assignments(uuid)', 'execute'),
  'decline_open_referee_assignments is not executable by anon or authenticated');
select ok(has_function_privilege('authenticated', 'public.my_account_roles()', 'execute')
  and not has_function_privilege('anon', 'public.my_account_roles()', 'execute'),
  'my_account_roles is executable by authenticated only');
select ok(has_function_privilege('authenticated', 'public.set_referee_capability(boolean)', 'execute')
  and not has_function_privilege('anon', 'public.set_referee_capability(boolean)', 'execute'),
  'set_referee_capability keeps its grants (authenticated only)');

--
-- 1. users (as postgres): O organizer, T team owner, N no role, R and R2 referees (granted in section 3),
-- U unconfirmed, B both roles, S statistician only (derived), L legacy league and team owner (backfill), H helper target
--
insert into auth.users (id, email, email_confirmed_at) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'acct-org@acct.test.io', now()),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'acct-team@acct.test.io', now()),
  ('aaaaaaaa-0000-0000-0000-000000000003', 'acct-none@acct.test.io', now()),
  ('aaaaaaaa-0000-0000-0000-000000000004', 'acct-ref@acct.test.io', now()),
  ('aaaaaaaa-0000-0000-0000-000000000005', 'acct-ref2@acct.test.io', now()),
  ('aaaaaaaa-0000-0000-0000-000000000006', 'acct-unconfirmed@acct.test.io', null),
  ('aaaaaaaa-0000-0000-0000-000000000007', 'acct-both@acct.test.io', now()),
  ('aaaaaaaa-0000-0000-0000-000000000008', 'acct-stat@acct.test.io', now()),
  ('aaaaaaaa-0000-0000-0000-000000000009', 'acct-legacy@acct.test.io', now()),
  ('aaaaaaaa-0000-0000-0000-00000000000a', 'acct-help@acct.test.io', now());

-- the grants that the fixtures need (source granted, as the helper writes them; the helper itself is tested in section 4)
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted'),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'team_owner', 'granted'),
  ('aaaaaaaa-0000-0000-0000-000000000007', 'organizer', 'granted'),
  ('aaaaaaaa-0000-0000-0000-000000000007', 'team_owner', 'granted');

-- a source outside the check is refused
select throws_ok($$ insert into public.user_capabilities (user_id, capability, source)
    values ('aaaaaaaa-0000-0000-0000-00000000000a', 'referee', 'self_declared_v0') $$,
  '23514', null, 'the source check refuses a value outside self_declared, granted and backfill');

--
-- 2. gates: league and team creation need the account role
--
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000003');
select throws_ok($$ insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public)
    values ('c1000000-0000-0000-0000-000000000001', 'No role', '2027', 'aaaaaaaa-0000-0000-0000-000000000003', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000003', false) $$,
  '42501', null, 'a user without organizer cannot insert a league');
select pg_temp.as_postgres();

select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select lives_ok($$ insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public)
    values ('c1000000-0000-0000-0000-000000000002', 'With role', '2027', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false) $$,
  'a user with organizer can insert a league');
select pg_temp.as_postgres();
select is((select count(*)::int from public.league_members
           where league_id = 'c1000000-0000-0000-0000-000000000002'
             and user_id = 'aaaaaaaa-0000-0000-0000-000000000001' and role = 'owner'), 1,
  'the owner row is created for the new league as before');

select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000003');
select throws_ok($$ insert into public.team_profiles (name, declaration_version)
    values ('No role team', 'team-declaration-2027-01') $$,
  '42501', null, 'a user without team_owner cannot insert a team profile');
select pg_temp.as_postgres();

select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select lives_ok($$ insert into public.team_profiles (name, declaration_version)
    values ('Team one', 'team-declaration-2027-01') $$,
  'a user with team_owner can insert a team profile');
select lives_ok($$ insert into public.team_profiles (name, declaration_version)
    values ('Team two', 'team-declaration-2027-01'), ('Team three', 'team-declaration-2027-01') $$,
  'a team owner may create teams up to max_teams_per_manager (default 3)');
select throws_ok($$ insert into public.team_profiles (name, declaration_version)
    values ('Team four', 'team-declaration-2027-01') $$,
  'P0001', 'team_limit_reached', 'the fourth team is refused by the limit (team_limit_reached)');
select pg_temp.as_postgres();
select is((select count(*)::int from public.team_managers
           where user_id = 'aaaaaaaa-0000-0000-0000-000000000002' and role = 'owner'), 3,
  'three owner rows exist for the team owner');

--
-- 3. referee role: granted by the owner helper, refused to the user, withdrawn by the user with the decline
--
select is(public.admin_set_account_role('acct-ref@acct.test.io', 'referee', true), 'granted',
  'the owner helper grants referee');
select is(public.admin_set_account_role('acct-ref2@acct.test.io', 'referee', true), 'granted',
  'the owner helper grants referee to a second account');

select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000004');
select throws_ok($$ select public.set_referee_capability(true) $$,
  'P0001', 'role_granted_by_admin', 'set_referee_capability(true) raises role_granted_by_admin');
select pg_temp.as_postgres();
select ok(public.has_capability('aaaaaaaa-0000-0000-0000-000000000004', 'referee'),
  'the refused declaration wrote nothing: the referee role is still held');

-- fixtures for the decline: league L (owner O), teams, and assignments of R (M1 confirmed, M2 pending, M3 confirmed
-- but started) and R2 (M4 confirmed, M5 pending)
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('c2000000-0000-0000-0000-000000000001', 'Decline league', '2027', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false);
insert into public.teams (id, league_id, name) values
  ('c3000000-0000-0000-0000-000000000001', 'c2000000-0000-0000-0000-000000000001', 'Red'),
  ('c3000000-0000-0000-0000-000000000002', 'c2000000-0000-0000-0000-000000000001', 'Blue');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, started_at) values
  ('c4000000-0000-0000-0000-000000000001', 'c2000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000002', now() + interval '2 days', null),
  ('c4000000-0000-0000-0000-000000000002', 'c2000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000002', now() + interval '3 days', null),
  ('c4000000-0000-0000-0000-000000000004', 'c2000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000002', now() + interval '4 days', null),
  ('c4000000-0000-0000-0000-000000000005', 'c2000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000002', now() + interval '5 days', null);
-- a started match can only be inserted with the RPC bypass of guard_live_match (app.referee_rpc)
select set_config('app.referee_rpc', 'on', true);
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, started_at) values
  ('c4000000-0000-0000-0000-000000000003', 'c2000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000002', now() - interval '1 hour', now() - interval '1 hour');
select set_config('app.referee_rpc', 'off', true);
insert into public.match_referees (match_id, referee_user_id, status) values
  ('c4000000-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000004', 'confirmed'),
  ('c4000000-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000004', 'pending'),
  ('c4000000-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000004', 'confirmed'),
  ('c4000000-0000-0000-0000-000000000004', 'aaaaaaaa-0000-0000-0000-000000000005', 'confirmed'),
  ('c4000000-0000-0000-0000-000000000005', 'aaaaaaaa-0000-0000-0000-000000000005', 'pending');

-- revoking referee with the helper declines the open assignments of R that have not started, not the started one
select is(public.admin_set_account_role('acct-ref@acct.test.io', 'referee', false), 'revoked',
  'the owner helper revokes referee');
select is((select count(*)::int from public.match_referees
           where referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000004' and status = 'declined'), 2,
  'revoking referee with the helper declines the two open assignments');
select is((select status::text from public.match_referees
           where match_id = 'c4000000-0000-0000-0000-000000000003'), 'confirmed',
  'a started match keeps its confirmed assignment when the referee role is revoked');

-- the user withdraws with set_referee_capability(false): the same decline on the other referee
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select lives_ok($$ select public.set_referee_capability(false) $$,
  'a referee withdraws with set_referee_capability(false)');
select pg_temp.as_postgres();
select is((select count(*)::int from public.match_referees
           where referee_user_id = 'aaaaaaaa-0000-0000-0000-000000000005' and status = 'declined'), 2,
  'withdrawing with set_referee_capability(false) declines the two open assignments (same as the helper)');
select ok(not public.has_capability('aaaaaaaa-0000-0000-0000-000000000005', 'referee'),
  'the referee role is removed by set_referee_capability(false)');

--
-- 4. owner helper: grant, revoke, unchanged, no_user, invalid input
--
select is(public.admin_set_account_role('  ACCT-ORG@acct.test.io ', 'organizer', true), 'unchanged',
  'granting a role the account already holds answers unchanged (e-mail is trimmed and case-insensitive)');
select is(public.admin_set_account_role('nobody@acct.test.io', 'organizer', true), 'no_user',
  'an unknown e-mail answers no_user');
select is(public.admin_set_account_role('acct-unconfirmed@acct.test.io', 'organizer', true), 'no_user',
  'an unconfirmed account answers no_user');
select is(public.admin_set_account_role('acct-help@acct.test.io', 'organizer', true), 'granted',
  'the helper grants organizer');
select is((select source from public.user_capabilities
           where user_id = 'aaaaaaaa-0000-0000-0000-00000000000a' and capability = 'organizer'), 'granted',
  'the granted row has source granted');
select is(public.admin_set_account_role('acct-team@acct.test.io', 'team_owner', false), 'revoked',
  'the helper revokes team_owner');
select is(public.admin_set_account_role('acct-none@acct.test.io', 'team_owner', false), 'unchanged',
  'revoking a role the account does not hold answers unchanged');
select throws_ok($$ select public.admin_set_account_role('acct-none@acct.test.io', 'organizer', null) $$,
  '22023', null, 'a null flag is refused');
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000002');
select throws_ok($$ insert into public.team_profiles (name, declaration_version)
    values ('Team five', 'team-declaration-2027-01') $$,
  '42501', null, 'after the revoke the former team owner cannot insert a team profile');
select pg_temp.as_postgres();

--
-- 5. reads: my_account_roles and the RLS of user_capabilities
--
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000003');
select throws_ok($$ insert into public.user_capabilities (user_id, capability, source)
    values ('aaaaaaaa-0000-0000-0000-000000000003', 'organizer', 'granted') $$,
  '42501', null, 'a user cannot grant a role to self (no insert on user_capabilities)');
select pg_temp.as_postgres();

-- statistician: derived from a linked staff entry of a team that has a manager (S108)
insert into public.team_profiles (id, name, declaration_version, created_by) values
  ('c5000000-0000-0000-0000-000000000001', 'Stat team', 'team-declaration-2027-01', 'aaaaaaaa-0000-0000-0000-000000000008');
insert into public.team_people (team_profile_id, first_name, last_name, roles, user_id, user_linked_at, user_declaration_version) values
  ('c5000000-0000-0000-0000-000000000001', 'Stan', 'Stat', '{statistician}', 'aaaaaaaa-0000-0000-0000-000000000008', now(), 'team-declaration-2027-01');

select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000007');
select is(public.my_account_roles(), array['organizer', 'team_owner'],
  'my_account_roles returns the stored roles, sorted');
select pg_temp.as_postgres();
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000001');
select is(public.my_account_roles(), array['organizer'],
  'my_account_roles returns the caller only');
select pg_temp.as_postgres();
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000008');
select is(public.my_account_roles(), array['statistician'],
  'my_account_roles adds statistician when it is derived');
select pg_temp.as_postgres();
select pg_temp.as_user('aaaaaaaa-0000-0000-0000-000000000005');
select is(public.my_account_roles(), '{}'::text[], 'my_account_roles is empty when no role is held');
select pg_temp.as_postgres();
select pg_temp.as_anon();
select throws_ok($$ select public.my_account_roles() $$, '42501', null,
  'anon cannot call my_account_roles');
select pg_temp.as_postgres();

--
-- 6. backfill: owners of existing leagues and teams (the second migration's statements, run again on the fixtures)
--
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('c6000000-0000-0000-0000-000000000001', 'Legacy league', '2026', 'aaaaaaaa-0000-0000-0000-000000000009', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000009', 'aaaaaaaa-0000-0000-0000-000000000009', false);
insert into public.team_profiles (id, name, declaration_version, created_by) values
  ('c7000000-0000-0000-0000-000000000001', 'Legacy team', 'team-declaration-2027-01', 'aaaaaaaa-0000-0000-0000-000000000009');
select ok(not public.has_capability('aaaaaaaa-0000-0000-0000-000000000009', 'organizer')
  and not public.has_capability('aaaaaaaa-0000-0000-0000-000000000009', 'team_owner'),
  'the legacy owner holds no account role before the backfill');

insert into public.user_capabilities (user_id, capability, source)
select lm.user_id, 'organizer'::public.user_capability, 'backfill'
from public.league_members lm
where lm.role = 'owner'
on conflict (user_id, capability) do nothing;

insert into public.user_capabilities (user_id, capability, source)
select tm.user_id, 'team_owner'::public.user_capability, 'backfill'
from public.team_managers tm
where tm.role = 'owner'
on conflict (user_id, capability) do nothing;

select is((select source from public.user_capabilities
           where user_id = 'aaaaaaaa-0000-0000-0000-000000000009' and capability = 'organizer'), 'backfill',
  'the backfill gives a league owner organizer');
select is((select source from public.user_capabilities
           where user_id = 'aaaaaaaa-0000-0000-0000-000000000009' and capability = 'team_owner'), 'backfill',
  'the backfill gives a team owner team_owner');
select is((select count(*)::int from public.league_members lm
           where lm.role = 'owner'
             and not public.has_capability(lm.user_id, 'organizer')), 0,
  'every league owner holds organizer after the backfill');
select is((select count(*)::int from public.team_managers tm
           where tm.role = 'owner'
             and not public.has_capability(tm.user_id, 'team_owner')), 0,
  'every team owner holds team_owner after the backfill');
select is((select source from public.user_capabilities
           where user_id = 'aaaaaaaa-0000-0000-0000-000000000001' and capability = 'organizer'), 'granted',
  'the backfill keeps a row the owner already granted (on conflict nothing)');

select * from finish();
rollback;
