-- S92: team_profiles and team_managers. Grants and catalogue, creator becomes owner, team limit (app_config, default 3,
-- every managed team counts), unconfirmed e-mail, RLS matrix (anon, stranger, manager, owner), last owner, cascades.
--
-- Not covered here: the advisory lock under real concurrency. pgTAP runs one session, so the lock is checked in the
-- catalogue only (the trigger source contains pg_advisory_xact_lock). Manual two-session test (run against the local stack
-- after supabase start and supabase db reset):
--   1. psql session A: begin; set local role authenticated; set_config('request.jwt.claims', '{"sub":"<user>","role":"authenticated"}', true);
--      insert into public.team_profiles (name, declaration_version) values ('Race A', 'team-declaration-2027-01');
--      (the user already manages 2 teams, so this is the third)
--   2. psql session B, same user, same statement with name 'Race B', before session A commits.
--      Expected: B blocks on the advisory lock (the trigger calls pg_advisory_xact_lock first), it does not finish.
--   3. commit session A. Session B then counts 3 rows and raises team_limit_reached (P0001). Only one of the two creates
--      survives. Without the lock both transactions would count 2 and both would insert.
-- Users: O owns Alpha (manager M added as postgres), S is a stranger, U has an unconfirmed e-mail, X tests the fallback.
begin;
create extension if not exists pgtap with schema extensions;
select plan(75);

-- runs a statement that returns one text value (a row count or a name) as the current role (invoker rights);
-- a data-modifying CTE cannot sit in a scalar subquery, so DML checks go through here
create function public.tp_test_scalar(p_sql text)
returns text
language plpgsql
as $$
declare
  r text;
begin
  execute p_sql into r;
  return r;
end;
$$;

-- lookup of a team id by name that bypasses RLS (test only; the transaction rolls back and drops it)
create function public.tp_test_team_id(p_name text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select id from public.team_profiles where name = p_name;
$$;

--
-- 0. catalogue: grants, helpers, trigger functions, RLS, index, lock
--
select ok(not exists (
    select 1
    from unnest(array['public.team_profiles', 'public.team_managers']) as t(tbl),
         unnest(array['anon', 'authenticated']) as r(rol),
         unnest(array['TRUNCATE', 'REFERENCES', 'TRIGGER']) as p(priv)
    where has_table_privilege(r.rol, t.tbl, p.priv)),
  'no TRUNCATE, REFERENCES or TRIGGER for anon or authenticated on the team tables (S120)');
select ok(not exists (
    select 1
    from unnest(array['public.team_profiles', 'public.team_managers']) as t(tbl),
         unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE']) as p(priv)
    where has_table_privilege('anon', t.tbl, p.priv)),
  'anon holds no privilege on the team tables');
select ok(not has_table_privilege('authenticated', 'public.team_managers', 'INSERT')
  and not has_table_privilege('authenticated', 'public.team_managers', 'UPDATE'),
  'authenticated has no INSERT or UPDATE on team_managers');
select ok(not has_column_privilege('authenticated', 'public.team_profiles', 'declaration_version', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.team_profiles', 'declared_at', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.team_profiles', 'created_by', 'UPDATE'),
  'authenticated cannot update declaration_version, declared_at or created_by');
select ok(has_column_privilege('authenticated', 'public.team_profiles', 'created_by', 'INSERT')
  and has_column_privilege('authenticated', 'public.team_profiles', 'declaration_version', 'INSERT')
  and not has_column_privilege('authenticated', 'public.team_profiles', 'id', 'INSERT')
  and not has_column_privilege('authenticated', 'public.team_profiles', 'declared_at', 'INSERT'),
  'authenticated may insert the listed columns only (no id, no declared_at)');
select ok(has_function_privilege('authenticated', 'public.is_team_manager(uuid, public.team_manager_role[])', 'execute')
  and has_function_privilege('anon', 'public.is_team_manager(uuid, public.team_manager_role[])', 'execute'),
  'is_team_manager is executable by authenticated and anon');
select ok(has_function_privilege('authenticated', 'public.current_user_email_confirmed()', 'execute')
  and has_function_privilege('anon', 'public.current_user_email_confirmed()', 'execute'),
  'current_user_email_confirmed is executable by authenticated and anon');
select ok(not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace,
         aclexplode(p.proacl) a
    where n.nspname = 'public'
      and p.proname in ('is_team_manager', 'current_user_email_confirmed', 'team_profiles_add_owner',
                        'team_managers_enforce_limit', 'team_profiles_guard_update', 'team_managers_guard_delete',
                        'team_managers_sync_public')
      and a.grantee = 0),
  'no helper or trigger function is executable by PUBLIC');
select ok(not has_function_privilege('anon', 'public.team_managers_enforce_limit()', 'execute')
  and not has_function_privilege('authenticated', 'public.team_managers_enforce_limit()', 'execute')
  and not has_function_privilege('authenticated', 'public.team_profiles_add_owner()', 'execute')
  and not has_function_privilege('authenticated', 'public.team_profiles_guard_update()', 'execute')
  and not has_function_privilege('authenticated', 'public.team_managers_guard_delete()', 'execute')
  and not has_function_privilege('authenticated', 'public.team_managers_sync_public()', 'execute'),
  'trigger functions are not executable by anon or authenticated');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname in ('is_team_manager', 'current_user_email_confirmed', 'team_profiles_add_owner',
                      'team_managers_enforce_limit', 'team_profiles_guard_update', 'team_managers_guard_delete',
                      'team_managers_sync_public')
    and p.prosecdef
    and coalesce(p.proconfig, '{}') @> array['search_path=""']),
  7, 'all seven functions are security definer with an empty search_path');
select ok((select relrowsecurity from pg_class where oid = 'public.team_profiles'::regclass)
  and (select relrowsecurity from pg_class where oid = 'public.team_managers'::regclass),
  'RLS is enabled on team_profiles and team_managers');
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and tablename = 'team_managers'
  and indexdef like '%(user_id)%'),
  'index on team_managers(user_id) exists');
select ok((select prosrc like '%pg_advisory_xact_lock%' from pg_proc where proname = 'team_managers_enforce_limit'
  and pronamespace = 'public'::regnamespace),
  'the limit trigger takes pg_advisory_xact_lock (concurrency: manual test in the file header)');
select ok((select prosrc like '%team_limit_reached%' from pg_proc where proname = 'team_managers_enforce_limit'
  and pronamespace = 'public'::regnamespace),
  'the limit trigger raises team_limit_reached');

--
-- 1. users (as postgres): O owner, M manager, S stranger, U unconfirmed, X fallback user
--
insert into auth.users (id, email, email_confirmed_at) values
  ('a1000000-0000-0000-0000-000000000001', 'tp-owner@test.io', now()),
  ('b1000000-0000-0000-0000-000000000002', 'tp-manager@test.io', now()),
  ('c1000000-0000-0000-0000-000000000003', 'tp-stranger@test.io', now()),
  ('d1000000-0000-0000-0000-000000000004', 'tp-unconfirmed@test.io', null),
  ('e1000000-0000-0000-0000-000000000005', 'tp-fallback@test.io', now());
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('e1000000-0000-0000-0000-000000000005', 'team_owner', 'granted');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('a1000000-0000-0000-0000-000000000001', 'team_owner', 'granted'),
  ('b1000000-0000-0000-0000-000000000002', 'team_owner', 'granted');

--
-- 2. create: the creator becomes exactly one owner row (as the owner, through the API role)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ insert into public.team_profiles (name, declaration_version) values ('Alpha Team', 'team-declaration-2027-01') $$,
  'a confirmed user creates a team');
reset role;
select is((select count(*)::int from public.team_managers where team_profile_id = public.tp_test_team_id('Alpha Team')), 1,
  'create adds exactly one team_managers row');
select is((select role::text from public.team_managers where team_profile_id = public.tp_test_team_id('Alpha Team')), 'owner',
  'the creator is the owner');
select is((select created_by from public.team_profiles where name = 'Alpha Team'), 'a1000000-0000-0000-0000-000000000001'::uuid,
  'created_by defaults to the caller (auth.uid())');

-- insert ... returning needs the creator clause of the select policy (the owner row is added after the row is returned)
set local role authenticated;
select is(public.tp_test_scalar($$with i as (insert into public.team_profiles (name, declaration_version) values ('Bravo Team', 'team-declaration-2027-01') returning name) select name from i$$), 'Bravo Team', 'insert ... returning works for the creator (select policy creator clause)');
select is(public.tp_test_scalar($$with i as (insert into public.team_profiles (name, declaration_version) values ('Charlie Team', 'team-declaration-2027-01') returning name) select name from i$$), 'Charlie Team', 'a third team is created with returning');
reset role;

--
-- 3. limit: 3 per user (every managed team counts); the fourth raises and leaves no profile row
--
set local role authenticated;
select throws_ok($$ insert into public.team_profiles (name, declaration_version) values ('Delta Team', 'team-declaration-2027-01') $$,
  'P0001', 'team_limit_reached', 'the fourth team is refused with team_limit_reached');
reset role;
select is((select count(*)::int from public.team_profiles where name = 'Delta Team'), 0, 'the refused create leaves no profile row');
select is((select count(*)::int from public.team_managers where user_id = 'a1000000-0000-0000-0000-000000000001'), 3,
  'the owner manages exactly the limit (3)');

-- a manager row of another user's team counts toward the limit (inserted as postgres)
insert into public.team_managers (team_profile_id, user_id, role)
  values (public.tp_test_team_id('Alpha Team'), 'b1000000-0000-0000-0000-000000000002', 'manager');
select is((select count(*)::int from public.team_managers where user_id = 'b1000000-0000-0000-0000-000000000002'), 1,
  'the manager row of a team owned by someone else is inserted');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"b1000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ insert into public.team_profiles (name, declaration_version) values ('Echo Team', 'team-declaration-2027-01') $$,
  'manager M creates a team (count 1 to 2)');
select lives_ok($$ insert into public.team_profiles (name, declaration_version) values ('Foxtrot Team', 'team-declaration-2027-01') $$,
  'manager M creates a second team (count 2 to 3)');
select throws_ok($$ insert into public.team_profiles (name, declaration_version) values ('Golf Team', 'team-declaration-2027-01') $$,
  'P0001', 'team_limit_reached', 'manager M is refused a third own team: the foreign managed team counted');
reset role;

-- raising the limit in app_config (as postgres, rolled back) allows a fourth team without a migration
update public.app_config set value = '4'::jsonb where key = 'max_teams_per_manager';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ insert into public.team_profiles (name, declaration_version) values ('Hotel Team', 'team-declaration-2027-01') $$,
  'with max_teams_per_manager = 4 the owner gets a fourth team');
reset role;
select is((select count(*)::int from public.team_managers where user_id = 'a1000000-0000-0000-0000-000000000001'), 4,
  'the owner manages four teams after the limit change');

-- a missing or invalid value falls back to 3 (user X, created in this test)
update public.app_config set value = '"three"'::jsonb where key = 'max_teams_per_manager';
select is(public.app_config_int('max_teams_per_manager', 3), 3, 'an invalid value falls back to 3');
delete from public.app_config where key = 'max_teams_per_manager';
select is(public.app_config_int('max_teams_per_manager', 3), 3, 'a missing row falls back to 3');
insert into public.app_config (key, value, client_visible) values ('max_teams_per_manager', '"three"'::jsonb, true);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"e1000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select lives_ok($$ insert into public.team_profiles (name, declaration_version) values ('India Team', 'team-declaration-2027-01') $$,
  'fallback user X creates a team under the invalid value');
select lives_ok($$ insert into public.team_profiles (name, declaration_version) values ('Juliet Team', 'team-declaration-2027-01') $$,
  'fallback user X creates a second team');
select lives_ok($$ insert into public.team_profiles (name, declaration_version) values ('Kilo Team', 'team-declaration-2027-01') $$,
  'fallback user X creates a third team');
select throws_ok($$ insert into public.team_profiles (name, declaration_version) values ('Lima Team', 'team-declaration-2027-01') $$,
  'P0001', 'team_limit_reached', 'fallback user X is refused a fourth team (limit 3 applied)');
reset role;

--
-- 4. e-mail confirmation and spoofing
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"d1000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ insert into public.team_profiles (name, declaration_version) values ('Ghost Team', 'team-declaration-2027-01') $$,
  '42501', 'new row violates row-level security policy for table "team_profiles"', 'a user with an unconfirmed e-mail cannot create a team');
reset role;
select is((select count(*)::int from public.team_profiles where name = 'Ghost Team'), 0, 'the unconfirmed attempt left no profile row');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ insert into public.team_profiles (name, declaration_version, created_by) values ('Spoof Team', 'team-declaration-2027-01', 'c1000000-0000-0000-0000-000000000003') $$,
  '42501', 'new row violates row-level security policy for table "team_profiles"', 'created_by of another user is refused');
reset role;

--
-- 5. anon: no privilege at all
--
set local role anon;
select throws_ok($$ select id from public.team_profiles $$, '42501', 'permission denied for table team_profiles', 'anon cannot read team_profiles');
select throws_ok($$ select user_id from public.team_managers $$, '42501', 'permission denied for table team_managers', 'anon cannot read team_managers');
select throws_ok($$ insert into public.team_profiles (name, declaration_version) values ('Anon Team', 'team-declaration-2027-01') $$,
  '42501', 'permission denied for table team_profiles', 'anon cannot insert a team');
reset role;

--
-- 6. stranger S: reads, updates and deletes nothing
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*)::int from public.team_profiles), 0, 'stranger reads no team profile');
select is((select count(*)::int from public.team_managers), 0, 'stranger reads no team_managers row');
select is(public.tp_test_scalar($$with u as (update public.team_profiles set description = 'hijack' where id = public.tp_test_team_id('Alpha Team') returning id) select count(*)::text from u$$)::int, 0, 'stranger updates 0 rows');
select is(public.tp_test_scalar($$with d as (delete from public.team_profiles where id = public.tp_test_team_id('Alpha Team') returning id) select count(*)::text from d$$)::int, 0, 'stranger deletes 0 rows');
select is(public.tp_test_scalar($$with d as (delete from public.team_managers where team_profile_id = public.tp_test_team_id('Alpha Team') returning user_id) select count(*)::text from d$$)::int, 0, 'stranger deletes 0 team_managers rows');
reset role;
select is((select description from public.team_profiles where name = 'Alpha Team'), null::text, 'the stranger update changed nothing');

--
-- 7. manager M: reads and updates, cannot delete the team or change the declaration
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"b1000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.team_profiles where name = 'Alpha Team'), 1, 'manager reads the team');
select is((select count(*)::int from public.team_managers where team_profile_id = public.tp_test_team_id('Alpha Team')), 2,
  'manager sees the co-manager (owner and manager rows)');
select is(public.tp_test_scalar($$with u as (update public.team_profiles set description = 'Alpha description' where id = public.tp_test_team_id('Alpha Team') returning id) select count(*)::text from u$$)::int, 1, 'manager updates the team description');
select throws_ok($$ update public.team_profiles set declaration_version = 'changed' where name = 'Alpha Team' $$,
  '42501', 'permission denied for table team_profiles', 'manager cannot change declaration_version');
select throws_ok($$ update public.team_profiles set created_by = 'b1000000-0000-0000-0000-000000000002' where name = 'Alpha Team' $$,
  '42501', 'permission denied for table team_profiles', 'manager cannot change created_by');
select is(public.tp_test_scalar($$with d as (delete from public.team_profiles where id = public.tp_test_team_id('Alpha Team') returning id) select count(*)::text from d$$)::int, 0, 'manager cannot delete the team (owner only)');
select throws_ok($$ insert into public.team_managers (team_profile_id, user_id, role) values (public.tp_test_team_id('Alpha Team'), 'c1000000-0000-0000-0000-000000000003', 'manager') $$,
  '42501', 'permission denied for table team_managers', 'client cannot insert into team_managers');
select throws_ok($$ update public.team_managers set acknowledged_public = true where user_id = auth.uid() $$,
  '42501', 'permission denied for table team_managers', 'client cannot update team_managers');
reset role;
select is((select count(*)::int from public.team_profiles where name = 'Alpha Team'), 1, 'the team still exists after the refused delete');
select throws_ok($$ update public.team_profiles set declaration_version = 'changed' where name = 'Alpha Team' $$,
  '42501', 'team_declaration_immutable', 'the trigger refuses a declaration change (as postgres)');
select throws_ok($$ update public.team_profiles set created_by = 'b1000000-0000-0000-0000-000000000002' where name = 'Alpha Team' $$,
  '42501', 'team_creator_immutable', 'the trigger refuses a creator change (as postgres)');

--
-- 8. owner O: publishes the team, a manager row is refused for the last owner, owner deletes a team (cascade)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.tp_test_scalar($$with u as (update public.team_profiles set is_public = true where name = 'Alpha Team' returning id) select count(*)::text from u$$)::int, 1, 'owner sets the team public');
select throws_ok($$ delete from public.team_managers where team_profile_id = public.tp_test_team_id('Alpha Team') and user_id = auth.uid() $$,
  '42501', 'last_team_owner', 'the last owner cannot leave its team');
reset role;

-- manager M (plain manager) leaves: allowed
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"b1000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.tp_test_scalar($$with d as (delete from public.team_managers where team_profile_id = public.tp_test_team_id('Alpha Team') and user_id = auth.uid() returning user_id) select count(*)::text from d$$)::int, 1, 'a plain manager can leave the team');
reset role;
select is((select count(*)::int from public.team_managers where team_profile_id = public.tp_test_team_id('Alpha Team')), 1,
  'after the manager left, the owner row remains');

-- owner deletes a team: cascade removes the managers (Bravo has the owner row only)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a1000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is(public.tp_test_scalar($$with d as (delete from public.team_profiles where name = 'Bravo Team' returning id) select count(*)::text from d$$)::int, 1, 'owner deletes the team');
reset role;
select is((select count(*)::int from public.team_managers where team_profile_id = public.tp_test_team_id('Bravo Team')), 0,
  'the team deletion cascades its team_managers rows');
select is((select count(*)::int from public.team_profiles where name = 'Bravo Team'), 0, 'the deleted team is gone');

--
-- 9. account deletion (as postgres): the rows cascade, a team left without managers is private but still exists
--
update public.team_profiles set is_public = true where name = 'Hotel Team';
insert into public.team_managers (team_profile_id, user_id, role)
  values (public.tp_test_team_id('Hotel Team'), 'c1000000-0000-0000-0000-000000000003', 'manager');

select lives_ok($$ delete from auth.users where id = 'b1000000-0000-0000-0000-000000000002' $$,
  'account deletion of manager M succeeds');
select is((select count(*)::int from public.team_managers where user_id = 'b1000000-0000-0000-0000-000000000002'), 0,
  'the account deletion cascades team_managers rows of M');
select is((select is_public from public.team_profiles where name = 'Echo Team'), false,
  'a team of M left without managers becomes private');
select is((select count(*)::int from public.team_profiles where name = 'Echo Team'), 1,
  'the team left without managers still exists');
select is((select created_by from public.team_profiles where name = 'Echo Team'), null::uuid,
  'created_by is cleared when its creator account is deleted');

select lives_ok($$ delete from auth.users where id = 'a1000000-0000-0000-0000-000000000001' $$,
  'account deletion of the owner succeeds (the last owner rule passes: the account is gone)');
select is((select count(*)::int from public.team_managers where user_id = 'a1000000-0000-0000-0000-000000000001'), 0,
  'the account deletion cascades the owner rows');
select is((select is_public from public.team_profiles where name = 'Alpha Team'), false,
  'the team left without managers becomes private');
select is((select count(*)::int from public.team_profiles where name = 'Alpha Team'), 1,
  'the team left without managers still exists');
select is((select is_public from public.team_profiles where name = 'Hotel Team'), true,
  'a team with a remaining manager stays public after the owner account is deleted');

select * from finish();
rollback;
