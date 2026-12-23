-- S134: account_deletion_attempts (migration 20261222134100) and note_account_deletion_attempt.
-- Covers: RLS on with no policy, no privilege for anon and authenticated (catalogue and runtime), the function
-- grants (service_role only), the security definer and search_path settings, the rate limit (5 per user per 10
-- minutes, the 6th call returns false and adds no row), pruning of rows older than 10 minutes, the per-user count,
-- and the cascade when the auth user is deleted.
-- Fixed ids: user U (rate limited), user V (other user, unaffected, then deleted), user W (old rows only).
-- Every write runs inside the transaction, which is rolled back at the end.
begin;
create extension if not exists pgtap with schema extensions;
select plan(25);

-- run one statement as a database role; returns ok or the SQLSTATE of the error (no state is kept)
create function pg_temp.try_stmt(p_role text, p_sql text)
returns text
language plpgsql
as $$
begin
  execute format('set local role %I', p_role);
  execute p_sql;
  execute 'reset role';
  return 'ok';
exception when others then
  execute 'reset role';
  return 'error:' || sqlstate;
end;
$$;

-- one scalar select as a role; returns the value as text, or the SQLSTATE of the error
create function pg_temp.try_value(p_role text, p_sql text)
returns text
language plpgsql
as $$
declare
  v text;
begin
  execute format('set local role %I', p_role);
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'null');
exception when others then
  execute 'reset role';
  return 'error:' || sqlstate;
end;
$$;

-- fixtures (as the superuser)
insert into auth.users (id, email, email_confirmed_at) values
  ('a1a1a1a1-0000-0000-0000-000000000001', 'del-u@test.io', now()),
  ('a1a1a1a1-0000-0000-0000-000000000002', 'del-v@test.io', now()),
  ('a1a1a1a1-0000-0000-0000-000000000003', 'del-w@test.io', now());

-- 1-2: RLS on, no policy
select ok((select relrowsecurity from pg_class where oid = 'public.account_deletion_attempts'::regclass),
  'RLS is enabled on account_deletion_attempts');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'account_deletion_attempts'), 0,
  'no policy on account_deletion_attempts (no API role reaches the rows)');

-- 3-6: catalogue privileges of the API roles on the table
select ok(not has_table_privilege('anon', 'public.account_deletion_attempts', 'SELECT'), 'anon has no SELECT');
select ok(not has_table_privilege('anon', 'public.account_deletion_attempts', 'INSERT'), 'anon has no INSERT');
select ok(not has_table_privilege('authenticated', 'public.account_deletion_attempts', 'SELECT'), 'authenticated has no SELECT');
select ok(not has_table_privilege('authenticated', 'public.account_deletion_attempts', 'INSERT'), 'authenticated has no INSERT');

-- 7-9: runtime refusals for the API roles
select is(pg_temp.try_value('anon', 'select count(*) from public.account_deletion_attempts'), 'error:42501',
  'anon cannot select the attempts');
select is(pg_temp.try_value('authenticated', 'select count(*) from public.account_deletion_attempts'), 'error:42501',
  'authenticated cannot select the attempts');
select is(pg_temp.try_stmt('authenticated',
  'insert into public.account_deletion_attempts (user_id) values (''a1a1a1a1-0000-0000-0000-000000000001'')'), 'error:42501',
  'authenticated cannot insert an attempt');

-- 10-12: function grants (service_role only)
select ok(not has_function_privilege('anon', 'public.note_account_deletion_attempt(uuid)', 'EXECUTE'),
  'anon cannot execute note_account_deletion_attempt');
select ok(not has_function_privilege('authenticated', 'public.note_account_deletion_attempt(uuid)', 'EXECUTE'),
  'authenticated cannot execute note_account_deletion_attempt');
select ok(has_function_privilege('service_role', 'public.note_account_deletion_attempt(uuid)', 'EXECUTE'),
  'service_role can execute note_account_deletion_attempt');

-- 13-14: runtime refusals of the function for the API roles
select is(pg_temp.try_value('authenticated', 'select public.note_account_deletion_attempt(''a1a1a1a1-0000-0000-0000-000000000001'')::text'),
  'error:42501', 'authenticated call is refused (42501)');
select is(pg_temp.try_value('anon', 'select public.note_account_deletion_attempt(''a1a1a1a1-0000-0000-0000-000000000001'')::text'),
  'error:42501', 'anon call is refused (42501)');

-- 15-16: security definer with an empty search_path
select ok((select prosecdef from pg_proc where oid = 'public.note_account_deletion_attempt(uuid)'::regprocedure),
  'note_account_deletion_attempt is security definer');
select is((select proconfig from pg_proc where oid = 'public.note_account_deletion_attempt(uuid)'::regprocedure),
  array['search_path=""'], 'note_account_deletion_attempt has search_path = empty');

-- 17-20: the rate limit, as service_role (the only caller)
set role service_role;
select is(
  (select array_agg(public.note_account_deletion_attempt('a1a1a1a1-0000-0000-0000-000000000001') order by g)
     from generate_series(1, 5) g),
  array[true, true, true, true, true],
  'the first five attempts within 10 minutes are allowed');
select is(public.note_account_deletion_attempt('a1a1a1a1-0000-0000-0000-000000000001'), false,
  'the 6th attempt within 10 minutes returns false');
select is(public.note_account_deletion_attempt('a1a1a1a1-0000-0000-0000-000000000001'), false,
  'a refused attempt stays refused');
reset role;
select is((select count(*)::int from public.account_deletion_attempts where user_id = 'a1a1a1a1-0000-0000-0000-000000000001'), 5,
  'a refused attempt adds no row (five rows for user U)');

-- 21: the limit is per user
set role service_role;
select is(public.note_account_deletion_attempt('a1a1a1a1-0000-0000-0000-000000000002'), true,
  'another user is not limited by the attempts of user U');
reset role;

-- 22-23: rows older than 10 minutes are pruned, so an old burst does not block
insert into public.account_deletion_attempts (user_id, attempted_at)
  select 'a1a1a1a1-0000-0000-0000-000000000003', now() - interval '11 minutes' from generate_series(1, 5);
set role service_role;
select is(public.note_account_deletion_attempt('a1a1a1a1-0000-0000-0000-000000000003'), true,
  'rows older than 10 minutes do not count against the limit');
reset role;
select is((select count(*)::int from public.account_deletion_attempts where user_id = 'a1a1a1a1-0000-0000-0000-000000000003'), 1,
  'the old rows are pruned and only the new attempt remains for user W');

-- 24-25: the cascade with the auth user
select is((select count(*)::int from public.account_deletion_attempts where user_id = 'a1a1a1a1-0000-0000-0000-000000000002'), 1,
  'user V has its attempt row before the account is deleted');
delete from auth.users where id = 'a1a1a1a1-0000-0000-0000-000000000002';
select is((select count(*)::int from public.account_deletion_attempts where user_id = 'a1a1a1a1-0000-0000-0000-000000000002'), 0,
  'the attempt rows go with the deleted user (cascade)');

-- the rollback at the end leaves no state behind
select * from finish();
rollback;
