-- S91: app_config (remote config values). Visibility per role, no client writes, the integer helper
-- (service_role only, S91 fix 2026-12-16), and the grant rule (S120). Changes run inside the transaction and roll back.
begin;
create extension if not exists pgtap with schema extensions;
select plan(30);

--
-- 0. catalogue: grants and the helper's definition
--
select ok(not has_table_privilege('anon', 'public.app_config', 'TRUNCATE'), 'anon has no TRUNCATE on app_config');
select ok(not has_table_privilege('anon', 'public.app_config', 'REFERENCES'), 'anon has no REFERENCES on app_config');
select ok(not has_table_privilege('anon', 'public.app_config', 'TRIGGER'), 'anon has no TRIGGER on app_config');
select ok(not has_table_privilege('authenticated', 'public.app_config', 'TRUNCATE'), 'authenticated has no TRUNCATE on app_config');
select ok(not has_table_privilege('authenticated', 'public.app_config', 'REFERENCES'), 'authenticated has no REFERENCES on app_config');
select ok(not has_table_privilege('authenticated', 'public.app_config', 'TRIGGER'), 'authenticated has no TRIGGER on app_config');
select ok(has_table_privilege('authenticated', 'public.app_config', 'SELECT') and has_table_privilege('anon', 'public.app_config', 'SELECT'),
  'anon and authenticated hold SELECT (RLS limits the rows)');
select ok((select prosecdef and provolatile = 's' from pg_proc where oid = 'public.app_config_int(text, int)'::regprocedure),
  'app_config_int is security definer and stable');
select ok(not has_function_privilege('anon', 'public.app_config_int(text, int)', 'execute'), 'anon cannot execute app_config_int');
select ok(not has_function_privilege('authenticated', 'public.app_config_int(text, int)', 'execute'), 'authenticated cannot execute app_config_int');
select ok(has_function_privilege('service_role', 'public.app_config_int(text, int)', 'execute'), 'service_role can execute app_config_int');

--
-- 1. seed rows (as postgres)
--
select is((select count(*)::int from public.app_config where key = 'email_max_per_minute'), 1, 'seed row email_max_per_minute exists');

--
-- 2. visibility and writes as the API roles
--
set local role anon;
select is((select array_agg(key order by key) from public.app_config), array['max_teams_per_manager', 'minor_age_threshold'],
  'anon sees only the client-visible rows');
select throws_ok($$ insert into public.app_config (key, value) values ('x_test', '1') $$, '42501', 'permission denied for table app_config', 'anon cannot insert into app_config');
select throws_ok($$ update public.app_config set value = '9' where key = 'max_teams_per_manager' $$, '42501', 'permission denied for table app_config', 'anon cannot update app_config');
select throws_ok($$ delete from public.app_config where key = 'max_teams_per_manager' $$, '42501', 'permission denied for table app_config', 'anon cannot delete from app_config');
select throws_ok($$ select public.app_config_int('email_max_per_minute', -1) $$, '42501', 'permission denied for function app_config_int', 'anon cannot read a hidden key through app_config_int');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"13200000-0000-0000-0000-0000000000aa","role":"authenticated"}', true);
select is((select array_agg(key order by key) from public.app_config), array['max_teams_per_manager', 'minor_age_threshold'],
  'authenticated sees only the client-visible rows');
select throws_ok($$ insert into public.app_config (key, value) values ('x_test', '1') $$, '42501', 'permission denied for table app_config', 'authenticated cannot insert into app_config');
select throws_ok($$ update public.app_config set value = '9' where key = 'max_teams_per_manager' $$, '42501', 'permission denied for table app_config', 'authenticated cannot update app_config');
select throws_ok($$ delete from public.app_config where key = 'max_teams_per_manager' $$, '42501', 'permission denied for table app_config', 'authenticated cannot delete from app_config');
select throws_ok($$ select public.app_config_int('email_max_per_minute', -1) $$, '42501', 'permission denied for function app_config_int', 'authenticated cannot read a hidden key through app_config_int');
reset role;

--
-- 3. app_config_int as service_role (the only API role with EXECUTE; security definer reads hidden rows)
--
set local role service_role;
select is(public.app_config_int('email_max_per_minute', 7), 30, 'service_role reads a hidden key through app_config_int');
reset role;

--
-- 4. app_config_int as postgres (changes roll back)
--
select is(public.app_config_int('max_teams_per_manager', 99), 3, 'max_teams_per_manager is 3 on a fresh reset');
select is(public.app_config_int('no_such_key', 7), 7, 'a missing key returns the default');

update public.app_config set value = '"3"'::jsonb where key = 'max_teams_per_manager';
select is(public.app_config_int('max_teams_per_manager', 5), 5, 'a string value "3" returns the default');

update public.app_config set value = '-1'::jsonb where key = 'max_teams_per_manager';
select is(public.app_config_int('max_teams_per_manager', 5), 5, 'a negative value returns the default');

update public.app_config set value = '2.5'::jsonb where key = 'max_teams_per_manager';
select is(public.app_config_int('max_teams_per_manager', 5), 5, 'a non-integer number (2.5) returns the default');

update public.app_config set value = 'null'::jsonb where key = 'max_teams_per_manager';
select is(public.app_config_int('max_teams_per_manager', 5), 5, 'a JSON null returns the default');

update public.app_config set value = '12'::jsonb where key = 'max_teams_per_manager';
select is(public.app_config_int('max_teams_per_manager', 5), 12, 'an integer value is returned');

select * from finish();
rollback;
