-- admin panel (S143, decision 0024): is_platform_admin, the audit log and its privileges, admin_search_users,
-- admin_set_user_role, admin_audit_entries, and admin_set_account_role keeping its contract. Actors are switched with
-- pg_temp.as_user (role authenticated, request.jwt.claims sub) and back with pg_temp.as_postgres.
begin;
create extension if not exists pgtap with schema extensions;
select plan(71);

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
-- users: A admin, N normal user, P1 and P2 search targets with a name, R referee target, U unconfirmed
--
insert into auth.users (id, email, email_confirmed_at) values
  ('bbbbbbbb-0000-0000-0000-000000000001', 'adm-admin@adm.test.io', now()),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'adm-normal@adm.test.io', now()),
  ('bbbbbbbb-0000-0000-0000-000000000003', 'adm-Alice.Smith@adm.test.io', now()),
  ('bbbbbbbb-0000-0000-0000-000000000004', 'adm-bob@adm.test.io', now()),
  ('bbbbbbbb-0000-0000-0000-000000000005', 'adm-ref@adm.test.io', now()),
  ('bbbbbbbb-0000-0000-0000-000000000006', 'adm-unconfirmed@adm.test.io', null);
update public.profiles set full_name = 'Zuzanna Kowalska' where id = 'bbbbbbbb-0000-0000-0000-000000000004';
insert into public.user_capabilities (user_id, capability, source) values
  ('bbbbbbbb-0000-0000-0000-000000000001', 'platform_admin', 'granted'),
  ('bbbbbbbb-0000-0000-0000-000000000003', 'team_owner', 'granted'),
  ('bbbbbbbb-0000-0000-0000-000000000003', 'organizer', 'granted');

--
-- 0. catalogue and privileges
--
select ok('platform_admin' = any (enum_range(null::public.user_capability)::text[]),
  'platform_admin is a user_capability value');
select ok(has_function_privilege('authenticated', 'public.is_platform_admin()', 'execute')
  and not has_function_privilege('anon', 'public.is_platform_admin()', 'execute'),
  'is_platform_admin is executable by authenticated only');
select ok(has_function_privilege('authenticated', 'public.admin_search_users(text, int, int)', 'execute')
  and not has_function_privilege('anon', 'public.admin_search_users(text, int, int)', 'execute'),
  'admin_search_users is executable by authenticated only');
select ok(has_function_privilege('authenticated', 'public.admin_set_user_role(uuid, public.user_capability, boolean)', 'execute')
  and not has_function_privilege('anon', 'public.admin_set_user_role(uuid, public.user_capability, boolean)', 'execute'),
  'admin_set_user_role is executable by authenticated only');
select ok(has_function_privilege('authenticated', 'public.admin_audit_entries(int, int)', 'execute')
  and not has_function_privilege('anon', 'public.admin_audit_entries(int, int)', 'execute'),
  'admin_audit_entries is executable by authenticated only');
select ok(not has_function_privilege('authenticated', 'public.admin_log(text, uuid, jsonb, uuid)', 'execute')
  and not has_function_privilege('anon', 'public.admin_log(text, uuid, jsonb, uuid)', 'execute'),
  'admin_log has no client execute (S144 gives it to service_role only)');
select ok(not has_function_privilege('authenticated', 'public.apply_account_role(uuid, public.user_capability, boolean)', 'execute')
  and not has_function_privilege('anon', 'public.apply_account_role(uuid, public.user_capability, boolean)', 'execute'),
  'apply_account_role has no API execute');
select ok(not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace,
         aclexplode(p.proacl) a
    where n.nspname = 'public'
      and p.proname in ('admin_log', 'apply_account_role', 'admin_set_account_role', 'admin_search_users',
                        'admin_set_user_role', 'admin_audit_entries')
      and a.grantee = 0),
  'no admin function is executable by PUBLIC');
select function_privs_are('public', 'admin_set_account_role', array['text', 'user_capability', 'boolean'],
  'authenticated', array[]::text[], 'admin_set_account_role keeps its grants: authenticated cannot execute it');
select function_privs_are('public', 'admin_set_account_role', array['text', 'user_capability', 'boolean'],
  'anon', array[]::text[], 'admin_set_account_role keeps its grants: anon cannot execute it');
select ok(not has_table_privilege('authenticated', 'public.admin_audit_log', 'insert')
  and not has_table_privilege('authenticated', 'public.admin_audit_log', 'update')
  and not has_table_privilege('authenticated', 'public.admin_audit_log', 'delete')
  and has_table_privilege('authenticated', 'public.admin_audit_log', 'select'),
  'authenticated may only select admin_audit_log');
select ok(not has_table_privilege('anon', 'public.admin_audit_log', 'select')
  and not has_table_privilege('anon', 'public.admin_audit_log', 'insert')
  and not has_table_privilege('anon', 'public.admin_audit_log', 'update')
  and not has_table_privilege('anon', 'public.admin_audit_log', 'delete'),
  'anon has no privilege on admin_audit_log');
select ok((select relrowsecurity from pg_class where oid = 'public.admin_audit_log'::regclass),
  'admin_audit_log has RLS enabled');

--
-- 1. is_platform_admin
--
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000001');
select is(public.is_platform_admin(), true, 'the admin is a platform admin');
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000002');
select is(public.is_platform_admin(), false, 'a normal user is not a platform admin');
select pg_temp.as_postgres();

--
-- 2. without platform_admin: not_admin on the three RPCs, and no log rows
--
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000002');
select throws_ok($$ select * from public.admin_search_users('adm') $$,
  '42501', 'not_admin', 'admin_search_users raises not_admin for a normal user');
select throws_ok($$ select public.admin_set_user_role('bbbbbbbb-0000-0000-0000-000000000004', 'organizer', true) $$,
  '42501', 'not_admin', 'admin_set_user_role raises not_admin for a normal user');
select throws_ok($$ select * from public.admin_audit_entries() $$,
  '42501', 'not_admin', 'admin_audit_entries raises not_admin for a normal user');
select pg_temp.as_postgres();
select is((select count(*)::int from public.user_capabilities
           where user_id = 'bbbbbbbb-0000-0000-0000-000000000004'), 0,
  'the refused call wrote no role');

select pg_temp.as_anon();
select throws_ok($$ select * from public.admin_search_users('adm') $$,
  '42501', null, 'anon cannot call admin_search_users');
select pg_temp.as_postgres();

--
-- 3. search: part of the e-mail or name, case-insensitive, stored roles, at most 100 rows
--
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000001');
select is((select count(*)::int from public.admin_search_users('  ALICE.sm ')), 1,
  'the search matches part of the e-mail, case-insensitively, trimmed');
select is((select user_id from public.admin_search_users('ALICE.sm')), 'bbbbbbbb-0000-0000-0000-000000000003'::uuid,
  'the search finds the right account');
select is((select roles from public.admin_search_users('alice.smith')), array['organizer', 'team_owner'],
  'the result carries the stored roles, sorted');
select is((select user_id from public.admin_search_users('zuzanna KOWAL')), 'bbbbbbbb-0000-0000-0000-000000000004'::uuid,
  'the search matches part of the name, case-insensitively');
select is((select full_name from public.admin_search_users('zuzanna')), 'Zuzanna Kowalska',
  'the result carries the name');
select is((select email_confirmed from public.admin_search_users('adm-unconfirmed')), false,
  'an unconfirmed account is listed with email_confirmed false');
select is((select count(*)::int from public.admin_search_users('adm-', 50, 0)), 6,
  'a query matches all six fixture accounts');
select is((select count(*)::int from public.admin_search_users('adm-', 2, 0)), 2,
  'p_limit limits the page');
select is((select array_agg(email order by email) from public.admin_search_users('adm-', 2, 2)),
  (select array_agg(e order by e) from (
    select email as e from public.admin_search_users('adm-', 6, 0) order by email offset 2 limit 2) s),
  'p_offset skips whole pages in e-mail order');
select is((select count(*)::int from public.admin_search_users('no-such-account-xyz')), 0,
  'a query without match returns no rows');
select is((select count(*)::int from public.admin_search_users('system@')), 0,
  'the search never returns the system account (by e-mail)');
select is((select count(*)::int from public.admin_search_users('archive user')), 0,
  'the search never returns the archive account (by name)');
select is((select count(*)::int from public.admin_search_users('', 100, 0)
  where user_id in ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002')), 0,
  'an empty query never lists the system and archive accounts');
select ok(position('is_system_user' in pg_get_functiondef('public.admin_search_users(text, int, int)'::regprocedure)) > 0
  and position('00000000-0000-0000' in pg_get_functiondef('public.admin_search_users(text, int, int)'::regprocedure)) = 0,
  'admin_search_users hides the structural accounts through is_system_user, no literal ids (S169)');
select pg_temp.as_postgres();
-- 150 more accounts: the result is capped at 100 rows even when asked for more
insert into auth.users (id, email, email_confirmed_at)
select gen_random_uuid(), 'adm-bulk-' || g || '@adm.test.io', now() from generate_series(1, 150) g;
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000001');
select is((select count(*)::int from public.admin_search_users('adm-bulk-', 1000, 0)), 100,
  'the result never has more than 100 rows');
select is((select count(*)::int from public.admin_search_users('adm-bulk-')), 50,
  'the default page is 50 rows');
select pg_temp.as_postgres();

--
-- 4. admin_set_user_role
--
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000001');
select is(public.admin_set_user_role('bbbbbbbb-0000-0000-0000-000000000004', 'organizer', true), 'granted',
  'the admin grants organizer');
select is(public.admin_set_user_role('bbbbbbbb-0000-0000-0000-000000000004', 'organizer', true), 'unchanged',
  'granting again is unchanged');
select is(public.admin_set_user_role('bbbbbbbb-0000-0000-0000-000000000004', 'team_owner', true), 'granted',
  'the admin grants team_owner');
select is(public.admin_set_user_role('bbbbbbbb-0000-0000-0000-000000000004', 'team_owner', false), 'revoked',
  'the admin revokes team_owner');
select is(public.admin_set_user_role('bbbbbbbb-0000-0000-0000-000000000004', 'team_owner', false), 'unchanged',
  'revoking a role the user does not hold is unchanged');
select is(public.admin_set_user_role('bbbbbbbb-0000-0000-0000-000000000006', 'referee', true), 'granted',
  'the admin grants referee (also to an unconfirmed account)');
select throws_ok($$ select public.admin_set_user_role('bbbbbbbb-0000-0000-0000-000000000004', 'platform_admin', true) $$,
  'P0001', 'role_not_assignable', 'platform_admin cannot be granted from the panel');
select throws_ok($$ select public.admin_set_user_role('bbbbbbbb-0000-0000-0000-000000000003', 'platform_admin', false) $$,
  'P0001', 'role_not_assignable', 'platform_admin cannot be revoked from the panel');
select is(public.admin_set_user_role('bbbbbbbb-0000-0000-0000-0000000000ff', 'organizer', true), 'no_user',
  'an unknown user id answers no_user');
select throws_ok($$ select public.admin_set_user_role(null, 'organizer', true) $$,
  '22023', 'invalid_argument', 'a null user id is invalid_argument');
select pg_temp.as_postgres();
select ok(public.has_capability('bbbbbbbb-0000-0000-0000-000000000004', 'organizer')
  and not public.has_capability('bbbbbbbb-0000-0000-0000-000000000004', 'team_owner'),
  'the stored roles follow the grants and revokes');
select is((select source from public.user_capabilities
           where user_id = 'bbbbbbbb-0000-0000-0000-000000000004' and capability = 'organizer'), 'granted',
  'a panel grant has source granted');
select ok(not public.has_capability('bbbbbbbb-0000-0000-0000-000000000004', 'platform_admin'),
  'no platform_admin row was written');

-- revoking referee declines the open assignments (the same body as the SQL helper)
insert into public.user_capabilities (user_id, capability, source) values
  ('bbbbbbbb-0000-0000-0000-000000000005', 'referee', 'granted');
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('bd000000-0000-0000-0000-000000000001', 'Admin league', '2027', 'bbbbbbbb-0000-0000-0000-000000000002', now() + interval '30 days', 'bbbbbbbb-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-000000000002', false);
insert into public.teams (id, league_id, name) values
  ('bd100000-0000-0000-0000-000000000001', 'bd000000-0000-0000-0000-000000000001', 'Red'),
  ('bd100000-0000-0000-0000-000000000002', 'bd000000-0000-0000-0000-000000000001', 'Blue');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('bd200000-0000-0000-0000-000000000001', 'bd000000-0000-0000-0000-000000000001', 'bd100000-0000-0000-0000-000000000001', 'bd100000-0000-0000-0000-000000000002', now() + interval '2 days'),
  ('bd200000-0000-0000-0000-000000000002', 'bd000000-0000-0000-0000-000000000001', 'bd100000-0000-0000-0000-000000000001', 'bd100000-0000-0000-0000-000000000002', now() + interval '3 days');
insert into public.match_referees (match_id, referee_user_id, status) values
  ('bd200000-0000-0000-0000-000000000001', 'bbbbbbbb-0000-0000-0000-000000000005', 'confirmed'),
  ('bd200000-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-000000000005', 'pending');

select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000001');
select is(public.admin_set_user_role('bbbbbbbb-0000-0000-0000-000000000005', 'referee', false), 'revoked',
  'the admin revokes referee');
select pg_temp.as_postgres();
select is((select count(*)::int from public.match_referees
           where referee_user_id = 'bbbbbbbb-0000-0000-0000-000000000005' and status = 'declined'), 2,
  'revoking referee declines the open assignments');

--
-- 5. the audit log: each grant and revoke is logged, unchanged and refusals are not
--
select is((select count(*)::int from public.admin_audit_log), 5,
  'five changes are logged (three grants, two revokes); unchanged results and refusals are not');
select is((select count(*)::int from public.admin_audit_log where action = 'role_granted'), 3,
  'three grants are logged');
select is((select count(*)::int from public.admin_audit_log where action = 'role_revoked'), 2,
  'two revokes are logged');
select is((select details from public.admin_audit_log
           where action = 'role_revoked' and target_user_id = 'bbbbbbbb-0000-0000-0000-000000000005'),
  '{"role": "referee"}'::jsonb, 'the log row carries the role');
select is((select actor_id from public.admin_audit_log
           where action = 'role_revoked' and target_user_id = 'bbbbbbbb-0000-0000-0000-000000000005'),
  'bbbbbbbb-0000-0000-0000-000000000001'::uuid, 'the log row carries the acting admin');

-- the SQL helper keeps its results and is not logged
select is(public.admin_set_account_role('adm-bob@adm.test.io', 'team_owner', true), 'granted',
  'admin_set_account_role still grants');
select is(public.admin_set_account_role('adm-unconfirmed@adm.test.io', 'organizer', true), 'no_user',
  'admin_set_account_role still answers no_user for an unconfirmed account');
select is((select count(*)::int from public.admin_audit_log), 5,
  'admin_set_account_role writes no log row (the count is unchanged by it)');

--
-- 6. reading and writing the log as a client
--
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000002');
select is((select count(*)::int from public.admin_audit_log), 0,
  'admin_audit_log returns no rows to a normal user');
select throws_ok($$ insert into public.admin_audit_log (action) values ('forged') $$,
  '42501', null, 'a client cannot insert into admin_audit_log');
select throws_ok($$ select public.admin_log('forged', null, '{}') $$,
  '42501', null, 'a client cannot call admin_log');
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000001');
select is((select count(*)::int from public.admin_audit_log), 5, 'the admin reads the log');
select throws_ok($$ update public.admin_audit_log set action = 'x' $$,
  '42501', null, 'not even an admin client can update the log');
select throws_ok($$ delete from public.admin_audit_log $$,
  '42501', null, 'not even an admin client can delete from the log');

--
-- 7. admin_audit_entries: newest first, with e-mails, paged
--
-- one transaction has one now(): spread the rows in time so that the order is defined
select pg_temp.as_postgres();
update public.admin_audit_log set created_at = now() - interval '1 day' where action = 'role_granted';
update public.admin_audit_log set created_at = now() + interval '30 seconds'
  where action = 'role_revoked' and target_user_id = 'bbbbbbbb-0000-0000-0000-000000000004';
update public.admin_audit_log set created_at = now() + interval '1 minute'
  where action = 'role_revoked' and target_user_id = 'bbbbbbbb-0000-0000-0000-000000000005';
select pg_temp.as_user('bbbbbbbb-0000-0000-0000-000000000001');
select is((select count(*)::int from public.admin_audit_entries()), 5, 'the admin reads the entries');
select is((select actor_email from public.admin_audit_entries() limit 1), 'adm-admin@adm.test.io',
  'the entries carry the actor e-mail');
select is((select target_email from public.admin_audit_entries() limit 1), 'adm-ref@adm.test.io',
  'the newest entry is the referee revoke, with the target e-mail');
select is((select array_agg(target_email order by ord) from (
    select target_email, row_number() over () as ord from public.admin_audit_entries()) s where ord <= 2),
  array['adm-ref@adm.test.io', 'adm-bob@adm.test.io'], 'the entries are ordered newest first');
select is((select action from public.admin_audit_entries(1, 2)), 'role_granted',
  'the third entry is a grant: the revokes come first');
select is((select count(*)::int from public.admin_audit_entries(2, 4)), 1, 'p_offset and p_limit page the entries');
select pg_temp.as_postgres();

select * from finish();
rollback;
