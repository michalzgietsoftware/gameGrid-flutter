-- admin account actions (S144, decision 0024): admin_update_full_name, admin_log for the service role only, the rate
-- counter and the session end of admin-account, and the hardening migration (white space, structural accounts) and
-- the S169 migration: name log without values, scrub, admin_email_in_use dropped). Actors are switched with
-- pg_temp.as_user (role authenticated, request.jwt.claims sub) and back with pg_temp.as_postgres.
begin;
create extension if not exists pgtap with schema extensions;
select plan(49);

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

insert into auth.users (id, email, email_confirmed_at) values
  ('cccccccc-0000-0000-0000-000000000001', 'acc-admin@acc.test.io', now()),
  ('cccccccc-0000-0000-0000-000000000002', 'acc-normal@acc.test.io', now()),
  ('cccccccc-0000-0000-0000-000000000003', 'acc-target@acc.test.io', now());
update public.profiles set full_name = 'Old Name' where id = 'cccccccc-0000-0000-0000-000000000003';
insert into public.user_capabilities (user_id, capability, source) values
  ('cccccccc-0000-0000-0000-000000000001', 'platform_admin', 'granted');

--
-- 0. privileges
--
select ok(has_function_privilege('service_role', 'public.admin_log(text, uuid, jsonb, uuid)', 'execute')
  and not has_function_privilege('authenticated', 'public.admin_log(text, uuid, jsonb, uuid)', 'execute')
  and not has_function_privilege('anon', 'public.admin_log(text, uuid, jsonb, uuid)', 'execute'),
  'admin_log is executable by service_role only');
select ok(not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace,
         aclexplode(p.proacl) a
    where n.nspname = 'public'
      and p.proname in ('admin_log', 'admin_update_full_name', 'note_admin_action_attempt', 'admin_end_user_sessions')
      and a.grantee = 0),
  'no S144 function is executable by PUBLIC');
select ok(has_function_privilege('authenticated', 'public.admin_update_full_name(uuid, text)', 'execute')
  and not has_function_privilege('anon', 'public.admin_update_full_name(uuid, text)', 'execute'),
  'admin_update_full_name is executable by authenticated only');
select ok(has_function_privilege('service_role', 'public.note_admin_action_attempt(uuid)', 'execute')
  and not has_function_privilege('authenticated', 'public.note_admin_action_attempt(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.note_admin_action_attempt(uuid)', 'execute'),
  'note_admin_action_attempt is executable by service_role only');
select ok(has_function_privilege('service_role', 'public.admin_end_user_sessions(uuid)', 'execute')
  and not has_function_privilege('authenticated', 'public.admin_end_user_sessions(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.admin_end_user_sessions(uuid)', 'execute'),
  'admin_end_user_sessions is executable by service_role only');
select ok(not has_table_privilege('authenticated', 'public.admin_action_attempts', 'select')
  and not has_table_privilege('anon', 'public.admin_action_attempts', 'select')
  and (select relrowsecurity from pg_class where oid = 'public.admin_action_attempts'::regclass),
  'admin_action_attempts has RLS and no client privilege');

--
-- 1. admin_update_full_name refuses everyone but an admin
--
select pg_temp.as_user('cccccccc-0000-0000-0000-000000000002');
select throws_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-000000000003', 'New Name') $$,
  '42501', 'not_admin', 'a normal user gets not_admin');
select pg_temp.as_anon();
select throws_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-000000000003', 'New Name') $$,
  '42501', null, 'anon cannot execute it');
select pg_temp.as_postgres();
select is((select full_name from public.profiles where id = 'cccccccc-0000-0000-0000-000000000003'), 'Old Name',
  'a refused call changed nothing');
select is((select count(*)::int from public.admin_audit_log where action = 'full_name_changed'), 0,
  'a refused call logged nothing');

--
-- 2. validation
--
select pg_temp.as_user('cccccccc-0000-0000-0000-000000000001');
select throws_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-000000000003', '   ') $$,
  'P0001', 'full_name_required', 'a blank name is refused');
select throws_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-000000000003', null) $$,
  'P0001', 'full_name_required', 'a null name is refused');
select throws_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-000000000003', repeat('x', 101)) $$,
  'P0001', 'full_name_too_long', 'a name of 101 characters is refused');
select throws_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-00000000ffff', 'New Name') $$,
  'P0002', 'no_user', 'an unknown account is no_user');
select throws_ok($$ select public.admin_update_full_name(null, 'New Name') $$,
  '22023', 'invalid_argument', 'a null user id is refused');
select pg_temp.as_postgres();
select is((select full_name from public.profiles where id = 'cccccccc-0000-0000-0000-000000000003'), 'Old Name',
  'refused calls changed nothing');
select is((select count(*)::int from public.admin_audit_log where action = 'full_name_changed'), 0,
  'refused calls logged nothing');

--
-- 3. the change
--
select pg_temp.as_user('cccccccc-0000-0000-0000-000000000001');
select lives_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-000000000003', '  New Name  ') $$,
  'the admin changes the name');
select pg_temp.as_postgres();
select is((select full_name from public.profiles where id = 'cccccccc-0000-0000-0000-000000000003'), 'New Name',
  'the name is trimmed and stored');
select is((select updated_by from public.profiles where id = 'cccccccc-0000-0000-0000-000000000003'),
  'cccccccc-0000-0000-0000-000000000001'::uuid, 'updated_by is the admin');
select is((select count(*)::int from public.admin_audit_log where action = 'full_name_changed'), 1,
  'the change is logged once');
select is((select details from public.admin_audit_log where action = 'full_name_changed'),
  '{"fields": ["full_name"]}'::jsonb, 'the log carries the field name only, no old or new name (S169)');
select is((select actor_id from public.admin_audit_log where action = 'full_name_changed'),
  'cccccccc-0000-0000-0000-000000000001'::uuid, 'the actor is the admin');
select is((select target_user_id from public.admin_audit_log where action = 'full_name_changed'),
  'cccccccc-0000-0000-0000-000000000003'::uuid, 'the target is the user');
select pg_temp.as_user('cccccccc-0000-0000-0000-000000000001');
select lives_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-000000000003', repeat('x', 100)) $$,
  'a name of 100 characters is accepted');
select pg_temp.as_postgres();

--
-- 4. admin_log with an actor, as the service role
--
select set_config('request.jwt.claims', json_build_object('role', 'service_role')::text, true);
set local role service_role;
select lives_ok($$ select public.admin_log('password_reset_sent', 'cccccccc-0000-0000-0000-000000000003', '{}'::jsonb, 'cccccccc-0000-0000-0000-000000000001') $$,
  'the service role writes a log row');
select pg_temp.as_postgres();
select is((select actor_id from public.admin_audit_log where action = 'password_reset_sent'),
  'cccccccc-0000-0000-0000-000000000001'::uuid, 'the passed actor is stored');
select pg_temp.as_user('cccccccc-0000-0000-0000-000000000001');
select throws_ok($$ select public.admin_log('forged', null, '{}') $$,
  '42501', null, 'an admin client cannot call admin_log');
select pg_temp.as_postgres();

--
-- 5. the rate counter: 10 per minute per admin, then false; rows older than a minute do not count
--
select is((select count(*) filter (where public.note_admin_action_attempt('cccccccc-0000-0000-0000-000000000001'))::int
           from generate_series(1, 12)), 10, 'ten attempts pass, the others are refused');
select is(public.note_admin_action_attempt('cccccccc-0000-0000-0000-000000000002'), true,
  'another admin has an own counter');
update public.admin_action_attempts set attempted_at = now() - interval '2 minutes'
  where user_id = 'cccccccc-0000-0000-0000-000000000001';
select is(public.note_admin_action_attempt('cccccccc-0000-0000-0000-000000000001'), true,
  'rows older than a minute do not count');

--
-- 6. admin_end_user_sessions deletes the sessions of one user only
--
insert into auth.sessions (id, user_id) values
  ('dddddddd-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000003'),
  ('dddddddd-0000-0000-0000-000000000002', 'cccccccc-0000-0000-0000-000000000003'),
  ('dddddddd-0000-0000-0000-000000000003', 'cccccccc-0000-0000-0000-000000000002');
select public.admin_end_user_sessions('cccccccc-0000-0000-0000-000000000003');
select is((select count(*)::int from auth.sessions where user_id = 'cccccccc-0000-0000-0000-000000000003'), 0,
  'every session of the user is gone');
select is((select count(*)::int from auth.sessions where user_id = 'cccccccc-0000-0000-0000-000000000002'), 1,
  'the sessions of another user stay');
select pg_temp.as_user('cccccccc-0000-0000-0000-000000000001');
select throws_ok($$ select public.admin_end_user_sessions('cccccccc-0000-0000-0000-000000000002') $$,
  '42501', null, 'a client cannot end sessions');
select pg_temp.as_postgres();

--
-- 7. hardening (20261229120000): white space, structural accounts
--
select pg_temp.as_user('cccccccc-0000-0000-0000-000000000001');
select throws_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-000000000003', E'\t') $$,
  'P0001', 'full_name_required', 'a tab-only name is refused');
select throws_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-000000000003', chr(160)) $$,
  'P0001', 'full_name_required', 'a no-break-space-only name is refused');
select lives_ok($$ select public.admin_update_full_name('cccccccc-0000-0000-0000-000000000003', ' ' || chr(160) || E'Jan\n\t') $$,
  'a name with tabs, newlines and a no-break space around it is accepted');
select pg_temp.as_postgres();
select is((select full_name from public.profiles where id = 'cccccccc-0000-0000-0000-000000000003'), 'Jan',
  'all leading and trailing white space is trimmed');

select pg_temp.as_user('cccccccc-0000-0000-0000-000000000001');
select throws_ok($$ select public.admin_update_full_name('00000000-0000-0000-0000-000000000001', 'Hacked') $$,
  'P0002', 'no_user', 'the system account cannot be renamed');
select throws_ok($$ select public.admin_update_full_name('00000000-0000-0000-0000-000000000002', 'Hacked') $$,
  'P0002', 'no_user', 'the archive account cannot be renamed');
select pg_temp.as_postgres();
select is((select count(*)::int from public.admin_audit_log
  where target_user_id in ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002')), 0,
  'nothing is logged for the structural accounts');

select pg_temp.as_user('cccccccc-0000-0000-0000-000000000001');
select is(public.admin_set_user_role('00000000-0000-0000-0000-000000000001', 'organizer', true), 'no_user',
  'a role cannot be set on the system account');
select is(public.admin_set_user_role('00000000-0000-0000-0000-000000000002', 'referee', true), 'no_user',
  'a role cannot be set on the archive account');
select pg_temp.as_postgres();
select is((select count(*)::int from public.user_capabilities
  where user_id in ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002')), 0,
  'the structural accounts hold no role');

-- S169 review fix: the trim names the no-break space itself, so it does not depend on the locale provider
select ok(pg_get_functiondef('public.admin_update_full_name(uuid, text)'::regprocedure) ~ '\\u00a0'
  or position(chr(160) in pg_get_functiondef('public.admin_update_full_name(uuid, text)'::regprocedure)) > 0,
  'admin_update_full_name trims the no-break space explicitly (S169)');

-- S169 (20261230110000): admin_email_in_use is gone
select is(to_regprocedure('public.admin_email_in_use(text, uuid)'), null,
  'admin_email_in_use is dropped (the e-mail change was removed)');

-- S169: the scrub of the migration (same statements) leaves field names only in old log rows
insert into public.admin_audit_log (action, target_user_id, details) values
  ('email_changed', 'cccccccc-0000-0000-0000-000000000003', '{"from": "old@acc.test.io", "to": "new@acc.test.io"}'),
  ('full_name_changed', 'cccccccc-0000-0000-0000-000000000003', '{"from": "Old Name", "to": "New Name"}');
update public.admin_audit_log set details = jsonb_build_object('fields', jsonb_build_array('email'))
 where action = 'email_changed';
update public.admin_audit_log set details = jsonb_build_object('fields', jsonb_build_array('full_name'))
 where action = 'full_name_changed';
select is((select details from public.admin_audit_log where action = 'email_changed'), '{"fields": ["email"]}'::jsonb,
  'an old email_changed row holds the field name only');
select ok(not exists (
    select 1 from public.admin_audit_log
    where action in ('email_changed', 'full_name_changed') and (details ? 'from' or details ? 'to')),
  'no email_changed or full_name_changed row holds a name or an address');
select ok(not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace,
         aclexplode(p.proacl) a
    where n.nspname = 'public'
      and p.proname in ('is_system_user')
      and a.grantee = 0),
  'the hardening helpers are not executable by PUBLIC');

select * from finish();
rollback;
