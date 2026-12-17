-- S93: team_people (roster and staff). Catalogue (grants, RLS, functions, constraint names), every row rule
-- (roles, player fields, one captain, jersey per team, consent fields, enum values), the roster cap (40, also for one
-- multi-row insert), the RLS matrix (anon, stranger, league owner, other team's manager, manager, owner), the consent
-- trigger (consent_by is the caller, client cannot write it), the team_profile_id guard, updated_at, cascade on
-- team profile delete, and team_person_is_minor (checkbox, threshold from app_config, grants).
--
-- Not covered here: the advisory lock under real concurrency (pgTAP runs one session; the file checks the lock in the
-- catalogue only). Manual two-session test against the local stack (after supabase start and supabase db reset):
--   1. session A: begin; insert 40 people into a team as postgres in one statement is not needed; use a team with 39
--      people, then insert the 40th in session A (no commit).
--   2. session B: insert the 40th person into the same team; it blocks on pg_advisory_xact_lock.
--   3. commit A. B then counts 40 and raises team_roster_full (P0001).
-- Users: O owns Alpha and Gamma, M manages Alpha (manager), S is a stranger, L owns a league only, B owns Beta.
begin;
create extension if not exists pgtap with schema extensions;
select plan(83);

-- runs a statement that returns one text value as the current role (invoker rights); DML CTEs go through here
create function public.tr_test_scalar(p_sql text)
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

-- lookups that bypass RLS (test only; the transaction rolls back and the function is dropped with it)
create function public.tr_test_team(p_name text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select id from public.team_profiles where name = p_name;
$$;

create function public.tr_test_person(p_first text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select id from public.team_people where first_name = p_first;
$$;

--
-- 0. catalogue: grants, RLS, functions, indexes, constraint names, policies
--
select ok(not exists (
    select 1
    from unnest(array['anon', 'authenticated']) as r(rol),
         unnest(array['TRUNCATE', 'REFERENCES', 'TRIGGER']) as p(priv)
    where has_table_privilege(r.rol, 'public.team_people', p.priv)),
  'no TRUNCATE, REFERENCES or TRIGGER for anon or authenticated on team_people (S120)');
select ok(not has_table_privilege('anon', 'public.team_people', 'SELECT')
  and not has_table_privilege('anon', 'public.team_people', 'INSERT')
  and not has_table_privilege('anon', 'public.team_people', 'UPDATE')
  and not has_table_privilege('anon', 'public.team_people', 'DELETE'),
  'anon holds no privilege on team_people');
select ok(has_table_privilege('authenticated', 'public.team_people', 'SELECT')
  and has_table_privilege('authenticated', 'public.team_people', 'DELETE'),
  'authenticated holds SELECT and DELETE on team_people');
select ok(not has_column_privilege('authenticated', 'public.team_people', 'public_consent_by', 'INSERT')
  and not has_column_privilege('authenticated', 'public.team_people', 'public_consent_by', 'UPDATE'),
  'the client cannot write public_consent_by (insert or update)');
select ok(not has_column_privilege('authenticated', 'public.team_people', 'id', 'INSERT')
  and not has_column_privilege('authenticated', 'public.team_people', 'id', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.team_people', 'created_at', 'INSERT')
  and not has_column_privilege('authenticated', 'public.team_people', 'created_at', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.team_people', 'updated_at', 'INSERT')
  and not has_column_privilege('authenticated', 'public.team_people', 'updated_at', 'UPDATE'),
  'the client cannot write id, created_at or updated_at');
select ok(has_column_privilege('authenticated', 'public.team_people', 'roles', 'INSERT')
  and has_column_privilege('authenticated', 'public.team_people', 'first_name', 'INSERT')
  and has_column_privilege('authenticated', 'public.team_people', 'public_consent_at', 'UPDATE')
  and has_column_privilege('authenticated', 'public.team_people', 'team_profile_id', 'INSERT'),
  'authenticated may insert and update the roster columns');
select ok(has_function_privilege('authenticated', 'public.team_person_is_minor(public.team_people)', 'execute')
  and not has_function_privilege('anon', 'public.team_person_is_minor(public.team_people)', 'execute'),
  'team_person_is_minor is executable by authenticated and not by anon');
select ok(not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace,
         aclexplode(p.proacl) a
    where n.nspname = 'public'
      and p.proname in ('team_person_is_minor', 'team_people_set_consent', 'team_people_enforce_cap',
                        'team_people_guard_update')
      and a.grantee = 0),
  'no helper or trigger function of team_people is executable by PUBLIC');
select ok(not has_function_privilege('anon', 'public.team_people_set_consent()', 'execute')
  and not has_function_privilege('authenticated', 'public.team_people_set_consent()', 'execute')
  and not has_function_privilege('anon', 'public.team_people_enforce_cap()', 'execute')
  and not has_function_privilege('authenticated', 'public.team_people_enforce_cap()', 'execute')
  and not has_function_privilege('anon', 'public.team_people_guard_update()', 'execute')
  and not has_function_privilege('authenticated', 'public.team_people_guard_update()', 'execute'),
  'trigger functions of team_people are not executable by anon or authenticated');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname in ('team_person_is_minor', 'team_people_set_consent', 'team_people_enforce_cap',
                      'team_people_guard_update')
    and p.prosecdef
    and coalesce(p.proconfig, '{}') @> array['search_path=""']),
  4, 'the four security definer functions have an empty search_path');
select ok((select provolatile = 'i' and coalesce(proconfig, '{}') @> array['search_path=""']
  from pg_proc where proname = 'team_roles_distinct' and pronamespace = 'public'::regnamespace),
  'team_roles_distinct is immutable with an empty search_path');
select ok((select relrowsecurity from pg_class where oid = 'public.team_people'::regclass),
  'RLS is enabled on team_people');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'team_people'
  and 'authenticated' = any (roles)), 4, 'four policies for authenticated (select, insert, update, delete)');
select ok(not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'team_people'
  and ('anon' = any (roles) or 'public' = any (roles))),
  'no policy for anon or PUBLIC on team_people');
select is((select count(*)::int from pg_indexes where schemaname = 'public' and tablename = 'team_people'
  and indexname in ('team_people_jersey_unique', 'team_people_one_captain')), 2,
  'the jersey and captain unique indexes exist');
select is((select count(*)::int from pg_constraint where conrelid = 'public.team_people'::regclass
  and conname in ('team_people_roles_not_empty', 'team_people_roles_distinct', 'team_people_roles_no_null',
                  'team_people_player_fields', 'team_people_captain_is_player', 'team_people_consent_fields')), 6,
  'the six named table constraints exist');
select ok((select prosrc like '%pg_advisory_xact_lock%' and prosrc like '%team_roster_full%'
  from pg_proc where proname = 'team_people_enforce_cap' and pronamespace = 'public'::regnamespace),
  'the cap trigger takes pg_advisory_xact_lock and raises team_roster_full');

--
-- 1. users, teams, roster (as postgres)
--
insert into auth.users (id, email, email_confirmed_at) values
  ('f9300000-0000-0000-0000-000000000001', 'tr-owner@test.io', now()),
  ('f9300000-0000-0000-0000-000000000002', 'tr-manager@test.io', now()),
  ('f9300000-0000-0000-0000-000000000003', 'tr-stranger@test.io', now()),
  ('f9300000-0000-0000-0000-000000000004', 'tr-league-owner@test.io', now()),
  ('f9300000-0000-0000-0000-000000000005', 'tr-other-manager@test.io', now());

insert into public.team_profiles (name, declaration_version, created_by) values
  ('Roster Alpha', 'team-declaration-2027-01', 'f9300000-0000-0000-0000-000000000001'),
  ('Roster Beta', 'team-declaration-2027-01', 'f9300000-0000-0000-0000-000000000005'),
  ('Roster Gamma', 'team-declaration-2027-01', 'f9300000-0000-0000-0000-000000000001');

insert into public.team_managers (team_profile_id, user_id, role) values
  (public.tr_test_team('Roster Alpha'), 'f9300000-0000-0000-0000-000000000002', 'manager');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('f9300000-0000-0000-0000-000000000100', 'Roster test league', '2027', 'f9300000-0000-0000-0000-000000000004',
   now() + interval '30 days', 'f9300000-0000-0000-0000-000000000004', 'f9300000-0000-0000-0000-000000000004', false, 'PLANNED');

insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position, alias) values
  (public.tr_test_team('Roster Alpha'), 'Ana', 'Roster', '{player,captain}', 7, 'setter', 'Spike'),
  (public.tr_test_team('Roster Alpha'), 'Bea', 'Roster', '{player}', 8, 'outside_hitter', null),
  (public.tr_test_team('Roster Alpha'), 'Cyn', 'Roster', '{head_coach}', null, null, null);

--
-- 2. row rules (as postgres: the constraints, not the RLS, are under test)
--
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, position)
    values (public.tr_test_team('Roster Alpha'), 'K1', 'X', '{player}', 'setter') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_player_fields"',
  'player without a jersey number is refused (team_people_player_fields)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number)
    values (public.tr_test_team('Roster Alpha'), 'K2', 'X', '{player}', 9) $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_player_fields"',
  'player without a position is refused (team_people_player_fields)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position)
    values (public.tr_test_team('Roster Alpha'), 'K3', 'X', '{head_coach}', 9, 'setter') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_player_fields"',
  'a jersey number without player is refused (team_people_player_fields)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, position)
    values (public.tr_test_team('Roster Alpha'), 'K4', 'X', '{head_coach}', 'setter') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_player_fields"',
  'a position without player is refused (team_people_player_fields)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    values (public.tr_test_team('Roster Alpha'), 'K5', 'X', '{captain}') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_captain_is_player"',
  'a captain without player is refused (team_people_captain_is_player)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position)
    values (public.tr_test_team('Roster Alpha'), 'K6', 'X', '{player,captain}', 10, 'opposite') $$,
  '23505', 'duplicate key value violates unique constraint "team_people_one_captain"',
  'a second captain in one team is refused (team_people_one_captain)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    values (public.tr_test_team('Roster Alpha'), 'K7', 'X', '{}') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_roles_not_empty"',
  'empty roles are refused (team_people_roles_not_empty)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position)
    values (public.tr_test_team('Roster Alpha'), 'K8', 'X', '{player,player}', 11, 'setter') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_roles_distinct"',
  'duplicated roles are refused (team_people_roles_distinct)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position)
    values (public.tr_test_team('Roster Alpha'), 'K13', 'X', '{NULL}', 13, 'setter') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_roles_no_null"',
  'a NULL role element alone is refused (team_people_roles_no_null)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position)
    values (public.tr_test_team('Roster Alpha'), 'K14', 'X', '{NULL,captain}', 14, 'setter') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_roles_no_null"',
  'a NULL next to captain is refused (the captain check cannot see it)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    values (public.tr_test_team('Roster Alpha'), 'K15', 'X', '{NULL,head_coach}') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_roles_no_null"',
  'a NULL next to head_coach is refused');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position)
    values (public.tr_test_team('Roster Alpha'), 'K9', 'X', '{player}', 100, 'setter') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_jersey_number_check"',
  'jersey number 100 is refused (range 0 to 99)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, public_consent_at)
    values (public.tr_test_team('Roster Alpha'), 'K10', 'X', '{head_coach}', now()) $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_consent_fields"',
  'consent without a consent text version is refused (team_people_consent_fields)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position)
    values (public.tr_test_team('Roster Alpha'), 'K11', 'X', '{player}', 7, 'libero') $$,
  '23505', 'duplicate key value violates unique constraint "team_people_jersey_unique"',
  'the same jersey number twice in one team is refused (team_people_jersey_unique)');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    values (public.tr_test_team('Roster Alpha'), 'K12', 'X', '{board_member,nobody}') $$,
  '22P02', 'invalid input value for enum team_role: "nobody"',
  'a role outside the enum is refused');
select lives_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position)
    values (public.tr_test_team('Roster Beta'), 'Dora', 'Roster', '{player,captain}', 7, 'libero') $$,
  'the same jersey number and a captain are allowed in another team');
select lives_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position)
    values (public.tr_test_team('Roster Alpha'), 'Multi', 'Role', '{board_member,statistician,player}', 12, 'middle_blocker') $$,
  'a person with board_member, statistician and player (number and position) is accepted');
select ok(public.team_roles_distinct('{player,captain}') and not public.team_roles_distinct('{player,player}'),
  'team_roles_distinct tells a distinct array from a duplicated one');

--
-- 3. RLS matrix (authenticated as each actor; anon as anon)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select count(*)::int from public.team_people where team_profile_id = public.tr_test_team('Roster Alpha')), 4,
  'the owner reads the Alpha roster (4 people)');
reset role;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.team_people where team_profile_id = public.tr_test_team('Roster Alpha')), 4,
  'a manager of the team reads the roster');
select is((select public.team_person_is_minor(p) from public.team_people p where p.first_name = 'Ana'), false,
  'team_person_is_minor is callable by a manager');
select lives_ok($$ update public.team_people set alias = 'Spike' where first_name = 'Ana' $$,
  'a manager updates a roster row of her team');
select lives_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    values (public.tr_test_team('Roster Alpha'), 'Lena', 'Roster', '{assistant_coach}') $$,
  'a manager inserts a person into her team');
select lives_ok($$ delete from public.team_people where first_name = 'Lena' $$,
  'a manager deletes a person of her team (hard delete)');
select throws_ok($$ update public.team_people set team_profile_id = public.tr_test_team('Roster Beta') where first_name = 'Ana' $$,
  '42501', 'team_profile_immutable', 'a manager cannot move a person to another team (trigger, team_profile_id fixed)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*)::int from public.team_people where team_profile_id = public.tr_test_team('Roster Alpha')), 0,
  'a stranger reads nothing of the Alpha roster');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    values (public.tr_test_team('Roster Alpha'), 'Stray', 'X', '{assistant_coach}') $$,
  '42501', 'new row violates row-level security policy for table "team_people"',
  'a stranger cannot insert into the roster');
select is(public.tr_test_scalar($$with u as (update public.team_people set first_name = 'Hacked'
  where team_profile_id = public.tr_test_team('Roster Alpha') returning id) select count(*)::text from u$$), '0',
  'a stranger updates no roster row');
select is(public.tr_test_scalar($$with d as (delete from public.team_people
  where team_profile_id = public.tr_test_team('Roster Alpha') returning id) select count(*)::text from d$$), '0',
  'a stranger deletes no roster row');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.team_people where team_profile_id = public.tr_test_team('Roster Alpha')), 0,
  'the league owner (no team manager row) reads nothing of the roster');
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    values (public.tr_test_team('Roster Alpha'), 'League', 'X', '{assistant_coach}') $$,
  '42501', 'new row violates row-level security policy for table "team_people"',
  'the league owner cannot insert into a team roster');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select count(*)::int from public.team_people where team_profile_id = public.tr_test_team('Roster Alpha')), 0,
  'the manager of another team reads nothing of Alpha');
select is((select count(*)::int from public.team_people), 1,
  'the manager of Beta reads only her own roster (Dora)');
select is(public.tr_test_scalar($$with u as (update public.team_people set first_name = 'Hacked'
  where team_profile_id = public.tr_test_team('Roster Alpha') returning id) select count(*)::text from u$$), '0',
  'the manager of another team updates no Alpha row');
reset role;

set local role anon;
select throws_like($$ select count(*) from public.team_people $$, '%permission denied%',
  'anon cannot read team_people (no privilege)');
select throws_like($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    values (public.tr_test_team('Roster Alpha'), 'Anon', 'X', '{assistant_coach}') $$, '%permission denied%',
  'anon cannot insert into team_people');
reset role;

--
-- 4. consent: the attesting account is the caller; the client cannot write public_consent_by
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, public_consent_at, consent_text_version)
    values (public.tr_test_team('Roster Alpha'), 'Kim', 'Consent', '{head_coach}', now(), 'consent-2027-01') $$,
  'a manager records public consent for a person');
select lives_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, public_consent_at, consent_text_version)
    values (public.tr_test_team('Roster Alpha'), 'Past Stamp', 'Consent', '{head_coach}', '2001-01-01 00:00:00+00', 'consent-2027-01') $$,
  'a client-sent consent timestamp from the past is accepted by the insert');
select throws_like($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, public_consent_at, consent_text_version, public_consent_by)
    values (public.tr_test_team('Roster Alpha'), 'Forged', 'Consent', '{head_coach}', now(), 'consent-2027-01',
      'f9300000-0000-0000-0000-000000000001') $$, '%permission denied%',
  'the client cannot insert public_consent_by');
select throws_like($$ update public.team_people set public_consent_by = 'f9300000-0000-0000-0000-000000000001'
  where first_name = 'Kim' $$, '%permission denied%', 'the client cannot update public_consent_by');
reset role;
select is((select public_consent_by from public.team_people where first_name = 'Kim'),
  'f9300000-0000-0000-0000-000000000002'::uuid, 'public_consent_by is the caller (the manager)');
select is((select public_consent_at > '2020-01-01 00:00:00+00'::timestamptz from public.team_people where first_name = 'Past Stamp'), true,
  'the server replaces a client-sent past consent timestamp with now()');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ update public.team_people set public_consent_at = now() + interval '1 second'
  where first_name = 'Kim' $$, 'the owner re-attests the consent (timestamp changes)');
reset role;
select is((select public_consent_by from public.team_people where first_name = 'Kim'),
  'f9300000-0000-0000-0000-000000000001'::uuid, 'a new attestation sets public_consent_by to the new caller');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ update public.team_people set consent_text_version = 'consent-2028-01' where first_name = 'Kim' $$,
  'a changed consent text version is a new attestation by the manager');
reset role;
select is((select public_consent_by from public.team_people where first_name = 'Kim'),
  'f9300000-0000-0000-0000-000000000002'::uuid, 'the text version change sets public_consent_by to the manager');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ update public.team_people set public_consent_at = null, consent_text_version = null
  where first_name = 'Kim' $$, 'the owner withdraws the consent');
reset role;
select is((select public_consent_by from public.team_people where first_name = 'Kim'), null::uuid,
  'withdrawing the consent clears public_consent_by');

--
-- 5. roster cap: 40 per team, also for one multi-row statement (as postgres; Gamma belongs to the owner)
--
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    select public.tr_test_team('Roster Gamma'), 'Cap' || g, 'Test', '{assistant_coach}'
    from generate_series(1, 41) g $$,
  'P0001', 'team_roster_full', 'a single statement with 41 people is refused (no bypass by a bulk insert)');
select is((select count(*)::int from public.team_people where team_profile_id = public.tr_test_team('Roster Gamma')), 0,
  'the refused bulk insert leaves no person behind');
select lives_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    select public.tr_test_team('Roster Gamma'), 'Cap' || g, 'Test', '{assistant_coach}'
    from generate_series(1, 40) g $$,
  'a single statement with 40 people is accepted');
select is((select count(*)::int from public.team_people where team_profile_id = public.tr_test_team('Roster Gamma')), 40,
  'the team holds 40 people');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles)
    values (public.tr_test_team('Roster Gamma'), 'Cap 41', 'Test', '{assistant_coach}') $$,
  'P0001', 'team_roster_full', 'the 41st person is refused by the owner');
reset role;

--
-- 6. team_person_is_minor (S90 D5): checkbox, birth year against app_config minor_age_threshold
--
insert into public.team_people (team_profile_id, first_name, last_name, roles, is_minor) values
  (public.tr_test_team('Roster Alpha'), 'Minor Box', 'Minor', '{assistant_coach}', true),
  (public.tr_test_team('Roster Alpha'), 'Minor Old', 'Minor', '{assistant_coach}', true);
update public.team_people set birth_year = extract(year from now())::int - 40 where first_name = 'Minor Old';
insert into public.team_people (team_profile_id, first_name, last_name, roles, birth_year) values
  (public.tr_test_team('Roster Alpha'), 'Age Fifteen', 'Minor', '{assistant_coach}', extract(year from now())::int - 15),
  (public.tr_test_team('Roster Alpha'), 'Age Sixteen', 'Minor', '{assistant_coach}', extract(year from now())::int - 16),
  (public.tr_test_team('Roster Alpha'), 'No Year', 'Minor', '{assistant_coach}', null);

select is((select public.team_person_is_minor(p) from public.team_people p where p.first_name = 'Minor Box'), true,
  'the checkbox makes a minor without any birth year');
select is((select public.team_person_is_minor(p) from public.team_people p where p.first_name = 'Minor Old'), true,
  'the checkbox makes a minor at any age (age 40 with the box set)');
select is((select public.team_person_is_minor(p) from public.team_people p where p.first_name = 'Age Fifteen'), true,
  'age 15 with threshold 15 is a minor');
select is((select public.team_person_is_minor(p) from public.team_people p where p.first_name = 'Age Sixteen'), false,
  'age 16 with threshold 15 is not a minor');
select is((select public.team_person_is_minor(p) from public.team_people p where p.first_name = 'No Year'), false,
  'no birth year and no checkbox is not a minor');

update public.app_config set value = '18'::jsonb where key = 'minor_age_threshold';
insert into public.team_people (team_profile_id, first_name, last_name, roles, birth_year) values
  (public.tr_test_team('Roster Alpha'), 'Age Nineteen', 'Minor', '{assistant_coach}', extract(year from now())::int - 19);
select is((select public.team_person_is_minor(p) from public.team_people p where p.first_name = 'Age Sixteen'), true,
  'threshold changed to 18 in app_config: age 16 becomes a minor, no migration');
select is((select public.team_person_is_minor(p) from public.team_people p where p.first_name = 'Age Nineteen'), false,
  'threshold 18: age 19 is not a minor');
select is((select public.team_person_is_minor(p) from public.team_people p where p.first_name = 'Age Fifteen'), true,
  'threshold 18: age 15 is still a minor');
select is((select public.team_person_is_minor(p) from public.team_people p where p.first_name = 'No Year'), false,
  'threshold 18: no birth year and no checkbox is still not a minor');

--
-- 7. updated_at and the team_profile_id guard (as postgres)
--
update public.team_people set updated_at = '2000-01-01 00:00:00+00'::timestamptz, alias = 'Nick' where first_name = 'Bea';
select ok((select updated_at > '2000-01-01 00:00:00+00'::timestamptz from public.team_people where first_name = 'Bea'),
  'updated_at is set by the trigger on update');
select throws_ok($$ update public.team_people set team_profile_id = public.tr_test_team('Roster Beta') where first_name = 'Bea' $$,
  '42501', 'team_profile_immutable', 'team_profile_id cannot change (trigger, as postgres too)');

--
-- 8. cascade: the owner of Beta deletes the team; its people go with it
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f9300000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select lives_ok($$ delete from public.team_profiles where name = 'Roster Beta' $$,
  'the owner of Beta deletes the team');
reset role;
select is((select count(*)::int from public.team_people where first_name = 'Dora'), 0,
  'deleting the team profile deletes its people (cascade)');

select * from finish();
rollback;
