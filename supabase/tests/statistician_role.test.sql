-- S108: statistician role from a team staff declaration (team_people account link, staff links, derived role).
-- Catalogue (grants, RLS, no policy, functions, constraints), the derived role (is_statistician, has_capability,
-- is_match_statistician), the link rules (role removal clears the link, deleting the entry, unlinking, the team losing
-- its last manager), the manager self link, the single-use staff link (hash only, 7 days, rate limit, every error
-- code), unlink and my_staff_links (no other roster read opened for the linked user).
-- Users (uuid suffix): 01 owner of Alpha, 02 manager of Alpha, 03 stranger, 04 Stan's account, 05 creator of Delta,
-- 06 Sol's account, 07 league owner, 08 manager of Delta, 09 account set directly on Sid, 10 second stranger,
-- 11 Tom's account (Delta).
begin;
create extension if not exists pgtap with schema extensions;
select plan(118);

--
-- 0. catalogue
--
select ok(not exists (
    select 1
    from unnest(array['anon', 'authenticated']) as r(rol),
         unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER']) as p(priv)
    where has_table_privilege(r.rol, 'public.team_staff_links', p.priv)
       or has_table_privilege(r.rol, 'public.team_staff_link_attempts', p.priv)),
  'anon and authenticated hold no privilege on the staff link tables (RPC only, S120)');
select ok((select relrowsecurity from pg_class where oid = 'public.team_staff_links'::regclass)
  and (select relrowsecurity from pg_class where oid = 'public.team_staff_link_attempts'::regclass),
  'RLS is enabled on both staff link tables');
select is((select count(*)::int from pg_policies where schemaname = 'public'
  and tablename in ('team_staff_links', 'team_staff_link_attempts')), 0, 'no policy on the staff link tables');
select ok(not has_column_privilege('authenticated', 'public.team_people', 'user_id', 'INSERT')
  and not has_column_privilege('authenticated', 'public.team_people', 'user_id', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.team_people', 'user_linked_at', 'INSERT')
  and not has_column_privilege('authenticated', 'public.team_people', 'user_linked_at', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.team_people', 'user_declaration_version', 'INSERT')
  and not has_column_privilege('authenticated', 'public.team_people', 'user_declaration_version', 'UPDATE'),
  'clients cannot write the account link columns of team_people');
select ok(not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace,
         aclexplode(p.proacl) a
    where n.nspname = 'public'
      and p.proname in ('is_statistician', 'is_match_statistician', 'link_staff_self', 'create_staff_link',
                        'claim_staff_link', 'unlink_staff', 'my_staff_links', 'team_people_clear_link')
      and a.grantee = 0),
  'no statistician function is executable by PUBLIC');
select ok(has_function_privilege('authenticated', 'public.claim_staff_link(text, text)', 'execute')
  and has_function_privilege('authenticated', 'public.create_staff_link(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.link_staff_self(uuid, text)', 'execute')
  and has_function_privilege('authenticated', 'public.unlink_staff(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.my_staff_links()', 'execute')
  and has_function_privilege('authenticated', 'public.is_statistician(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.is_match_statistician(uuid)', 'execute'),
  'the RPCs and the two helpers are executable by authenticated');
select ok(not has_function_privilege('anon', 'public.claim_staff_link(text, text)', 'execute')
  and not has_function_privilege('anon', 'public.create_staff_link(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.link_staff_self(uuid, text)', 'execute')
  and not has_function_privilege('anon', 'public.unlink_staff(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.my_staff_links()', 'execute')
  and not has_function_privilege('anon', 'public.is_statistician(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.is_match_statistician(uuid)', 'execute'),
  'anon cannot execute the statistician functions');
select ok(not has_function_privilege('authenticated', 'public.team_people_clear_link()', 'execute')
  and not has_function_privilege('anon', 'public.team_people_clear_link()', 'execute'),
  'the trigger function team_people_clear_link has no API execute');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname in ('is_statistician', 'is_match_statistician', 'link_staff_self', 'create_staff_link',
                      'claim_staff_link', 'unlink_staff', 'my_staff_links', 'team_people_clear_link')
    and p.prosecdef
    and coalesce(p.proconfig, '{}') @> array['search_path=""']), 8,
  'the eight new functions are security definer with an empty search_path');
select ok(not exists (select 1 from pg_enum e join pg_type t on t.oid = e.enumtypid
  where t.typname = 'user_capability' and e.enumlabel = 'statistician'),
  'statistician is not a stored capability value (derived, S108 Backtrack)');
select is((select count(*)::int from pg_constraint where conrelid = 'public.team_people'::regclass
  and conname in ('team_people_user_link_statistician', 'team_people_user_link_fields', 'team_people_user_unique')), 3,
  'the three named account link constraints exist on team_people');
select ok(exists (select 1 from pg_constraint where conrelid = 'public.team_staff_links'::regclass
  and conname = 'team_staff_links_seven_days'), 'the seven-day rule is a named constraint on team_staff_links');

--
-- 1. users, teams, entries, matches (as postgres: rows and constraints are under test here, not RLS)
--
insert into auth.users (id, email, email_confirmed_at) values
  ('c1080000-0000-0000-0000-000000000001', 'sw-01@test.io', now()),
  ('c1080000-0000-0000-0000-000000000002', 'sw-02@test.io', now()),
  ('c1080000-0000-0000-0000-000000000003', 'sw-03@test.io', now()),
  ('c1080000-0000-0000-0000-000000000004', 'sw-04@test.io', now()),
  ('c1080000-0000-0000-0000-000000000005', 'sw-05@test.io', now()),
  ('c1080000-0000-0000-0000-000000000006', 'sw-06@test.io', now()),
  ('c1080000-0000-0000-0000-000000000007', 'sw-07@test.io', now()),
  ('c1080000-0000-0000-0000-000000000008', 'sw-08@test.io', now()),
  ('c1080000-0000-0000-0000-000000000009', 'sw-09@test.io', now()),
  ('c1080000-0000-0000-0000-000000000010', 'sw-10@test.io', now()),
  ('c1080000-0000-0000-0000-000000000011', 'sw-11@test.io', now());

-- Alpha: created by 01 (owner row by trigger), 02 added as manager. Delta: created by 05, 08 added as manager.
insert into public.team_profiles (id, name, declaration_version, created_by) values
  ('c1081000-0000-0000-0000-000000000001', 'Stat Alpha', 'team-declaration-2027-01', 'c1080000-0000-0000-0000-000000000001'),
  ('c1081000-0000-0000-0000-000000000002', 'Stat Delta', 'team-declaration-2027-01', 'c1080000-0000-0000-0000-000000000005');

insert into public.team_managers (team_profile_id, user_id, role) values
  ('c1081000-0000-0000-0000-000000000001', 'c1080000-0000-0000-0000-000000000002', 'manager'),
  ('c1081000-0000-0000-0000-000000000002', 'c1080000-0000-0000-0000-000000000008', 'manager');

-- roster: Mia (02 links herself), Stan (04), Pia (player), Cody (coach), Sol (06), Sid (added later), Tom (Delta)
insert into public.team_people (id, team_profile_id, first_name, last_name, roles, jersey_number, position) values
  ('c1082000-0000-0000-0000-000000000001', 'c1081000-0000-0000-0000-000000000001', 'Mia', 'Stat', '{statistician}', null, null),
  ('c1082000-0000-0000-0000-000000000002', 'c1081000-0000-0000-0000-000000000001', 'Stan', 'Stat', '{statistician,assistant_coach}', null, null),
  ('c1082000-0000-0000-0000-000000000003', 'c1081000-0000-0000-0000-000000000001', 'Pia', 'Player', '{player}', 5, 'setter'),
  ('c1082000-0000-0000-0000-000000000004', 'c1081000-0000-0000-0000-000000000001', 'Cody', 'Coach', '{head_coach}', null, null),
  ('c1082000-0000-0000-0000-000000000005', 'c1081000-0000-0000-0000-000000000001', 'Sol', 'Stat', '{statistician}', null, null),
  ('c1082000-0000-0000-0000-000000000006', 'c1081000-0000-0000-0000-000000000001', 'Sid', 'Stat', '{statistician}', null, null),
  ('c1082000-0000-0000-0000-000000000007', 'c1081000-0000-0000-0000-000000000002', 'Tom', 'Stat', '{statistician}', null, null);

-- league entries (league PLANNED); entries linked to a profile are inserted with the link (no guard on insert)
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('c1085000-0000-0000-0000-000000000001', 'Statistician league', '2027', 'c1080000-0000-0000-0000-000000000007',
   now() + interval '30 days', 'c1080000-0000-0000-0000-000000000007', 'c1080000-0000-0000-0000-000000000007', false, 'PLANNED');

insert into public.teams (id, league_id, name, team_profile_id) values
  ('c1083000-0000-0000-0000-000000000001', 'c1085000-0000-0000-0000-000000000001', 'Home entry', 'c1081000-0000-0000-0000-000000000001'),
  ('c1083000-0000-0000-0000-000000000002', 'c1085000-0000-0000-0000-000000000001', 'Unlinked entry', null),
  ('c1083000-0000-0000-0000-000000000003', 'c1085000-0000-0000-0000-000000000001', 'Away entry', 'c1081000-0000-0000-0000-000000000001'),
  ('c1083000-0000-0000-0000-000000000004', 'c1085000-0000-0000-0000-000000000001', 'Delta entry', 'c1081000-0000-0000-0000-000000000002'),
  ('c1083000-0000-0000-0000-000000000005', 'c1085000-0000-0000-0000-000000000001', 'Other unlinked entry', null);

insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('c1084000-0000-0000-0000-000000000001', 'c1085000-0000-0000-0000-000000000001', 'c1083000-0000-0000-0000-000000000001', 'c1083000-0000-0000-0000-000000000002', now() + interval '2 days'),
  ('c1084000-0000-0000-0000-000000000002', 'c1085000-0000-0000-0000-000000000001', 'c1083000-0000-0000-0000-000000000002', 'c1083000-0000-0000-0000-000000000003', now() + interval '3 days'),
  ('c1084000-0000-0000-0000-000000000003', 'c1085000-0000-0000-0000-000000000001', 'c1083000-0000-0000-0000-000000000004', 'c1083000-0000-0000-0000-000000000002', now() + interval '4 days'),
  ('c1084000-0000-0000-0000-000000000004', 'c1085000-0000-0000-0000-000000000001', 'c1083000-0000-0000-0000-000000000002', 'c1083000-0000-0000-0000-000000000005', now() + interval '5 days');

--
-- 2. row rules (as postgres)
--
select throws_ok($$ insert into public.team_people (team_profile_id, first_name, last_name, roles, jersey_number, position, user_id, user_linked_at, user_declaration_version)
    values ('c1081000-0000-0000-0000-000000000001', 'K1', 'X', '{player}', 9, 'setter', 'c1080000-0000-0000-0000-000000000003', now(), 'v1') $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_user_link_statistician"',
  'a player entry cannot carry an account on insert (team_people_user_link_statistician)');
-- an update of a non-statistician row clears the link in the BEFORE trigger, so the row never carries an account
select lives_ok($$ update public.team_people set user_id = 'c1080000-0000-0000-0000-000000000003', user_linked_at = now(), user_declaration_version = 'v1'
    where id = 'c1082000-0000-0000-0000-000000000003' $$,
  'an update that gives a player-only entry an account does not fail');
select is((select user_id from public.team_people where id = 'c1082000-0000-0000-0000-000000000003'), null::uuid,
  'a player-only entry does not carry an account after the update (cleared, S108 Backtrack)');
select lives_ok($$ update public.team_people set user_id = 'c1080000-0000-0000-0000-000000000003', user_linked_at = now(), user_declaration_version = 'v1'
    where id = 'c1082000-0000-0000-0000-000000000004' $$,
  'an update that gives a coach-only entry an account does not fail');
select is((select user_id from public.team_people where id = 'c1082000-0000-0000-0000-000000000004'), null::uuid,
  'a coach-only entry does not carry an account after the update');
select throws_ok($$ update public.team_people set user_id = 'c1080000-0000-0000-0000-000000000010'
    where id = 'c1082000-0000-0000-0000-000000000006' $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_user_link_fields"',
  'an account without its link time and declaration is refused (team_people_user_link_fields)');
select throws_ok($$ update public.team_people set user_linked_at = now()
    where id = 'c1082000-0000-0000-0000-000000000006' $$,
  '23514', 'new row for relation "team_people" violates check constraint "team_people_user_link_fields"',
  'a link time without an account is refused');

--
-- 3. manager self link (link_staff_self)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select public.link_staff_self('c1082000-0000-0000-0000-000000000001', 'team-statement-2027-01') $$,
  '42501', 'not_team_manager', 'a stranger cannot link a statistician entry (not_team_manager)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select public.link_staff_self('c1082000-0000-0000-0000-000000000003', 'team-statement-2027-01') $$,
  'P0001', 'not_a_statistician_entry', 'a player entry cannot be linked (not_a_statistician_entry)');
select throws_ok($$ select public.link_staff_self('c1082000-0000-0000-0000-000000000001', '') $$,
  '22023', 'declaration_version_required', 'an empty declaration version is refused');
select throws_ok($$ select public.link_staff_self('c1082000-0000-0000-0000-0000000000ff', 'team-statement-2027-01') $$,
  'P0002', 'person_not_found', 'an unknown entry is person_not_found (P0002)');
select lives_ok($$ select public.link_staff_self('c1082000-0000-0000-0000-000000000001', 'team-statement-2027-01') $$,
  'a manager links their own statistician entry (Mia)');
select throws_ok($$ select public.link_staff_self('c1082000-0000-0000-0000-000000000001', 'team-statement-2027-01') $$,
  'P0001', 'already_linked', 'an entry that already has an account is already_linked');
select throws_ok($$ select public.link_staff_self('c1082000-0000-0000-0000-000000000005', 'team-statement-2027-01') $$,
  'P0001', 'already_linked', 'a second entry of the same team for the same account is already_linked');
reset role;

select set_config('request.jwt.claims', '', true);
select throws_ok($$ select public.link_staff_self('c1082000-0000-0000-0000-000000000002', 'team-statement-2027-01') $$,
  '42501', 'not_authenticated', 'without a session link_staff_self is not_authenticated');
select is((select user_id from public.team_people where id = 'c1082000-0000-0000-0000-000000000001'),
  'c1080000-0000-0000-0000-000000000002'::uuid, 'Mia is linked to the manager account');
select is((select user_declaration_version from public.team_people where id = 'c1082000-0000-0000-0000-000000000001'),
  'team-statement-2027-01', 'the declaration version of the self link is stored');
select ok((select user_linked_at is not null from public.team_people where id = 'c1082000-0000-0000-0000-000000000001'),
  'the link time of the self link is stored');
select ok(public.is_statistician('c1080000-0000-0000-0000-000000000002'),
  'the manager who linked Mia is a statistician (the team has a manager)');

--
-- 4. staff links by a manager (create_staff_link) and their claim (claim_staff_link)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select public.create_staff_link('c1082000-0000-0000-0000-000000000005') $$,
  '42501', 'not_team_manager', 'a stranger cannot create a staff link (not_team_manager)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select public.create_staff_link('c1082000-0000-0000-0000-000000000003') $$,
  'P0001', 'not_a_statistician_entry', 'a staff link needs a statistician entry (not_a_statistician_entry)');
select throws_ok($$ select public.create_staff_link('c1082000-0000-0000-0000-000000000001') $$,
  'P0001', 'already_linked', 'a staff link for a linked entry is already_linked');
select throws_ok($$ select public.create_staff_link('c1082000-0000-0000-0000-0000000000ff') $$,
  'P0002', 'person_not_found', 'a staff link for an unknown entry is person_not_found (P0002)');
select set_config('sw.tok_sol1', public.create_staff_link('c1082000-0000-0000-0000-000000000005')->>'token', true);
select set_config('sw.tok_sol2', public.create_staff_link('c1082000-0000-0000-0000-000000000005')->>'token', true);
reset role;

select isnt(current_setting('sw.tok_sol1'), '', 'the first token is returned once to the manager');
select is(length(current_setting('sw.tok_sol2')), 48, 'a token is 24 random bytes in hex (48 characters)');
select is((select count(*)::int from public.team_staff_links
  where token_hash = convert_to(current_setting('sw.tok_sol2'), 'UTF8')), 0,
  'the plain token is not stored (no row has it as token_hash)');
select is((select count(*)::int from public.team_staff_links
  where token_hash = extensions.digest(convert_to(current_setting('sw.tok_sol2'), 'UTF8'), 'sha256')), 1,
  'the sha256 of the token is stored');
select is((select length(token_hash)::int from public.team_staff_links
  where token_hash = extensions.digest(convert_to(current_setting('sw.tok_sol2'), 'UTF8'), 'sha256')), 32,
  'the stored hash is 32 bytes');
select is((select count(*)::int from information_schema.columns
  where table_schema = 'public' and table_name = 'team_staff_links'
    and column_name like '%token%' and column_name <> 'token_hash'), 0,
  'team_staff_links has no plain token column');
select is((select expires_at - created_at from public.team_staff_links
  where token_hash = extensions.digest(convert_to(current_setting('sw.tok_sol2'), 'UTF8'), 'sha256')),
  interval '7 days', 'a staff link is valid for 7 days');
select ok((select revoked_at is not null from public.team_staff_links
  where token_hash = extensions.digest(convert_to(current_setting('sw.tok_sol1'), 'UTF8'), 'sha256')),
  'a new link revokes the open link of the same entry');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select is(public.claim_staff_link(current_setting('sw.tok_sol1'), 'team-statement-2027-01')->>'error',
  'invalid_or_expired_claim', 'a revoked token is invalid_or_expired_claim');
select is(public.claim_staff_link(current_setting('sw.tok_sol2'), 'team-statement-2027-01')->>'team_name',
  'Stat Alpha', 'a valid token links the entry and returns the team name');
select is(public.claim_staff_link(current_setting('sw.tok_sol2'), 'team-statement-2027-01')->>'error',
  'invalid_or_expired_claim', 'a used token is single use (invalid_or_expired_claim)');
reset role;

select is((select user_id from public.team_people where id = 'c1082000-0000-0000-0000-000000000005'),
  'c1080000-0000-0000-0000-000000000006'::uuid, 'Sol is linked to the claiming account');
select is((select claimed_by from public.team_staff_links
  where token_hash = extensions.digest(convert_to(current_setting('sw.tok_sol2'), 'UTF8'), 'sha256')),
  'c1080000-0000-0000-0000-000000000006'::uuid, 'the staff link records who claimed it');
select ok(public.is_statistician('c1080000-0000-0000-0000-000000000006'), 'the claiming account is a statistician');

--
-- 5. claim errors: not authenticated, declaration, invalid tokens, rate limit, expiry, entry already linked
--
select set_config('request.jwt.claims', '', true);
select throws_ok($$ select public.claim_staff_link('nope', 'team-statement-2027-01') $$,
  '42501', 'not_authenticated', 'claim without a session is not_authenticated');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.claim_staff_link('nope', '') $$,
  '22023', 'declaration_version_required', 'a claim without a declaration version is refused');
reset role;

-- Stan's staff link: the manager creates it, a stranger spends five failed attempts, then the stranger is rate limited
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select set_config('sw.tok_stan', public.create_staff_link('c1082000-0000-0000-0000-000000000002')->>'token', true);
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.claim_staff_link('wrong-1', 'team-statement-2027-01')->>'error', 'invalid_or_expired_claim', 'wrong token 1 is invalid_or_expired_claim');
select is(public.claim_staff_link('wrong-2', 'team-statement-2027-01')->>'error', 'invalid_or_expired_claim', 'wrong token 2 is invalid_or_expired_claim');
select is(public.claim_staff_link('wrong-3', 'team-statement-2027-01')->>'error', 'invalid_or_expired_claim', 'wrong token 3 is invalid_or_expired_claim');
select is(public.claim_staff_link('wrong-4', 'team-statement-2027-01')->>'error', 'invalid_or_expired_claim', 'wrong token 4 is invalid_or_expired_claim');
select is(public.claim_staff_link('wrong-5', 'team-statement-2027-01')->>'error', 'invalid_or_expired_claim', 'wrong token 5 is invalid_or_expired_claim');
select is(public.claim_staff_link(current_setting('sw.tok_stan'), 'team-statement-2027-01')->>'error', 'rate_limited',
  'after five failed attempts in ten minutes a valid token is rate_limited');
reset role;

select is((select user_id from public.team_people where id = 'c1082000-0000-0000-0000-000000000002'), null::uuid,
  'a rate-limited claim links nothing and the token stays unused');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.claim_staff_link(current_setting('sw.tok_stan'), 'team-statement-2027-01')->>'team_name', 'Stat Alpha',
  'Stan accepts the staff link (the rate limit is per user)');
select is(public.claim_staff_link(current_setting('sw.tok_stan'), 'team-statement-2027-01')->>'error', 'invalid_or_expired_claim',
  'Stan cannot reuse the link');
reset role;

select is((select user_declaration_version from public.team_people where id = 'c1082000-0000-0000-0000-000000000002'),
  'team-statement-2027-01', 'Stan keeps the declaration version of the claim');

-- Sid: an expired link, then a valid one; the entry already has an account, has no role, or is already linked
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select set_config('sw.tok_sid_exp', public.create_staff_link('c1082000-0000-0000-0000-000000000006')->>'token', true);
reset role;

update public.team_staff_links
set created_at = now() - interval '8 days', expires_at = now() - interval '1 day'
where token_hash = extensions.digest(convert_to(current_setting('sw.tok_sid_exp'), 'UTF8'), 'sha256');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000010","role":"authenticated"}', true);
select is(public.claim_staff_link(current_setting('sw.tok_sid_exp'), 'team-statement-2027-01')->>'error', 'invalid_or_expired_claim',
  'an expired token is invalid_or_expired_claim');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select set_config('sw.tok_sid', public.create_staff_link('c1082000-0000-0000-0000-000000000006')->>'token', true);
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.claim_staff_link(current_setting('sw.tok_sid'), 'team-statement-2027-01') $$,
  'P0001', 'already_linked', 'an account that already holds an entry of the team cannot take a second one (already_linked)');
reset role;

-- entry-level: Sid is linked to account 09 directly (as postgres), so a claim is already_linked
update public.team_people
set user_id = 'c1080000-0000-0000-0000-000000000009', user_linked_at = now(), user_declaration_version = 'team-statement-2027-01'
where id = 'c1082000-0000-0000-0000-000000000006';

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000010","role":"authenticated"}', true);
select throws_ok($$ select public.claim_staff_link(current_setting('sw.tok_sid'), 'team-statement-2027-01') $$,
  'P0001', 'already_linked', 'a valid token for an entry that already has an account is already_linked');
reset role;

-- the role is removed by the manager: the link is cleared by the trigger (the edit succeeds)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ update public.team_people set roles = '{assistant_coach}' where id = 'c1082000-0000-0000-0000-000000000006' $$,
  'the manager removes the statistician role (the edit does not fail)');
reset role;

select is((select user_id from public.team_people where id = 'c1082000-0000-0000-0000-000000000006'), null::uuid,
  'removing the statistician role clears user_id');
select ok((select user_linked_at is null and user_declaration_version is null
  from public.team_people where id = 'c1082000-0000-0000-0000-000000000006'),
  'removing the statistician role clears the link time and the declaration');
select ok(not public.is_statistician('c1080000-0000-0000-0000-000000000009'),
  'the account of the entry without the role is no statistician');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000010","role":"authenticated"}', true);
select is(public.claim_staff_link(current_setting('sw.tok_sid'), 'team-statement-2027-01')->>'error', 'invalid_or_expired_claim',
  'a valid token for an entry without the statistician role is invalid_or_expired_claim');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ update public.team_people set roles = '{statistician}' where id = 'c1082000-0000-0000-0000-000000000006' $$,
  'the manager gives the statistician role back to Sid');
reset role;

-- unique per team and account (as postgres): Stan's account cannot also take Sid on Alpha
select throws_ok($$ update public.team_people set user_id = 'c1080000-0000-0000-0000-000000000004', user_linked_at = now(), user_declaration_version = 'v1'
    where id = 'c1082000-0000-0000-0000-000000000006' $$,
  '23505', 'duplicate key value violates unique constraint "team_people_user_unique"',
  'one account holds at most one entry per team (team_people_user_unique)');

--
-- 6. derived role: is_statistician, has_capability, role removal by the client, entry deletion
--
select is(public.is_statistician('c1080000-0000-0000-0000-000000000004'), true, 'Stan''s account is a statistician while linked and the team has a manager');
select is(public.is_statistician(null::uuid), false, 'is_statistician(null) is false');
select is(public.is_statistician('c1080000-0000-0000-0000-000000000003'), false, 'a stranger is not a statistician');
select is(public.has_capability('c1080000-0000-0000-0000-000000000004', 'statistician'), true, 'has_capability(statistician) delegates to is_statistician');
select is(public.has_capability('c1080000-0000-0000-0000-000000000003', 'statistician'), false, 'has_capability(statistician) is false for a stranger');
select is(public.has_capability(null::uuid, 'statistician'), false, 'has_capability(statistician) for a null user is false, not an error');
select is(public.has_capability('c1080000-0000-0000-0000-000000000004', 'referee'), false, 'the referee capability is unchanged (no role row)');
select is(public.has_capability('c1080000-0000-0000-0000-000000000004', 'nonsense'), false, 'an unknown capability is false, not an error');

-- the manager removes the role of Stan: the link is revoked at once
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ update public.team_people set roles = '{assistant_coach}' where id = 'c1082000-0000-0000-0000-000000000002' $$,
  'the manager removes statistician from Stan (assistant coach stays)');
reset role;
select is(public.is_statistician('c1080000-0000-0000-0000-000000000004'), false, 'removing the role revokes the statistician role at once');
select is((select user_id from public.team_people where id = 'c1082000-0000-0000-0000-000000000002'), null::uuid,
  'Stan is unlinked by the trigger');
select is(public.has_capability('c1080000-0000-0000-0000-000000000004', 'statistician'), false, 'has_capability follows the derived role');

-- restore Stan's role and let him claim a fresh link, then the manager deletes the entry: the role is revoked
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ update public.team_people set roles = '{statistician,assistant_coach}' where id = 'c1082000-0000-0000-0000-000000000002' $$,
  'the manager restores the role on Stan');
select set_config('sw.tok_stan2', public.create_staff_link('c1082000-0000-0000-0000-000000000002')->>'token', true);
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.claim_staff_link(current_setting('sw.tok_stan2'), 'team-statement-2027-01')->>'team_name', 'Stat Alpha',
  'Stan accepts a second staff link after the role came back');
reset role;
select is(public.is_statistician('c1080000-0000-0000-0000-000000000004'), true, 'Stan is a statistician again');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ delete from public.team_people where id = 'c1082000-0000-0000-0000-000000000002' $$,
  'the manager deletes the statistician entry');
reset role;
select is(public.is_statistician('c1080000-0000-0000-0000-000000000004'), false, 'deleting the entry revokes the role at once');

--
-- 7. is_match_statistician and my_staff_links (Mia on Alpha, Sol on Alpha, Tom on Delta come later)
--
-- match 1: home Alpha (linked), away unlinked; match 2: home unlinked, away Alpha; match 3: home Delta; match 4: none
select set_config('request.jwt.claims', '', true);
select is(public.is_match_statistician('c1084000-0000-0000-0000-000000000001'), false, 'without a session the match check is false');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.is_match_statistician('c1084000-0000-0000-0000-000000000001'), true, 'the statistician of the home team may use the match (match 1)');
select is(public.is_match_statistician('c1084000-0000-0000-0000-000000000002'), true, 'the statistician of the away team may use the match (match 2)');
select is(public.is_match_statistician('c1084000-0000-0000-0000-000000000003'), false, 'a statistician of another team may not use the match (match 3)');
select is(public.is_match_statistician('c1084000-0000-0000-0000-000000000004'), false, 'a match between unlinked entries gives nothing (match 4)');
select is(public.is_match_statistician('c1084000-0000-0000-0000-0000000000ff'), false, 'an unknown match is false');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is(public.is_match_statistician('c1084000-0000-0000-0000-000000000001'), false, 'a stranger is not a match statistician');
reset role;

-- Sol's account (06) claims the Alpha entry: it is a statistician of the home and away side
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select is(public.is_match_statistician('c1084000-0000-0000-0000-000000000002'), true, 'a linked statistician of the away side may use the match');
select is((select count(*)::int from public.my_staff_links()), 1, 'my_staff_links returns the linked entry of the caller');
select is((select team_name from public.my_staff_links()), 'Stat Alpha', 'my_staff_links returns the team name');
select is((select is_active from public.my_staff_links()), true, 'my_staff_links reports the team has a manager');
select is((select count(*)::int from public.team_people), 0, 'a linked user reads no other roster row (no read policy on team_people)');
select throws_ok($$ select count(*) from public.team_staff_links $$, '42501', 'permission denied for table team_staff_links',
  'a linked user cannot read the staff link table');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*)::int from public.my_staff_links()), 0, 'a user without links gets no rows from my_staff_links');
select throws_ok($$ select public.unlink_staff('c1082000-0000-0000-0000-000000000005') $$,
  '42501', 'not_allowed', 'a stranger cannot unlink an entry (not_allowed)');
reset role;

--
-- 8. unlink: the linked user, a manager, and the error codes
--
select set_config('request.jwt.claims', '', true);
select throws_ok($$ select public.unlink_staff('c1082000-0000-0000-0000-000000000005') $$,
  '42501', 'not_authenticated', 'unlink without a session is not_authenticated');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000006","role":"authenticated"}', true);
select lives_ok($$ select public.unlink_staff('c1082000-0000-0000-0000-000000000005') $$,
  'the linked account unlinks its own entry');
select throws_ok($$ select public.unlink_staff('c1082000-0000-0000-0000-0000000000ff') $$,
  'P0002', 'person_not_found', 'unlinking an unknown entry is person_not_found');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select public.unlink_staff('c1082000-0000-0000-0000-000000000005') $$,
  'P0001', 'not_linked', 'unlinking an unlinked entry is not_linked (for a manager of the team)');
reset role;

select is(public.is_statistician('c1080000-0000-0000-0000-000000000006'), false, 'unlinking revokes the role at once');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select public.unlink_staff('c1082000-0000-0000-0000-000000000001') $$,
  'the team owner unlinks Mia as a manager');
reset role;
select is(public.is_statistician('c1080000-0000-0000-0000-000000000002'), false, 'after the unlink Mia''s manager is no statistician');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is(public.is_match_statistician('c1084000-0000-0000-0000-000000000001'), false, 'with Mia unlinked the manager no longer may use the home match');
reset role;

--
-- 9. team loses its last manager (Delta): the statistician role follows the managers
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000008","role":"authenticated"}', true);
select set_config('sw.tok_tom', public.create_staff_link('c1082000-0000-0000-0000-000000000007')->>'token', true);
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select is(public.claim_staff_link(current_setting('sw.tok_tom'), 'team-statement-2027-01')->>'team_name', 'Stat Delta',
  'Tom''s account claims the Delta entry (the other manager created the link)');
reset role;

select is(public.is_statistician('c1080000-0000-0000-0000-000000000011'), true, 'Tom''s account is a statistician while Delta has managers');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select is(public.is_match_statistician('c1084000-0000-0000-0000-000000000003'), true, 'the Delta statistician may use the match of Delta (home side)');
reset role;

-- Delta loses all managers (the owner row is demoted first so that the last-owner guard passes)
update public.team_managers set role = 'manager'
where team_profile_id = 'c1081000-0000-0000-0000-000000000002' and user_id = 'c1080000-0000-0000-0000-000000000005';
delete from public.team_managers
where team_profile_id = 'c1081000-0000-0000-0000-000000000002'
  and user_id in ('c1080000-0000-0000-0000-000000000005', 'c1080000-0000-0000-0000-000000000008');

select is((select count(*)::int from public.team_managers where team_profile_id = 'c1081000-0000-0000-0000-000000000002'), 0,
  'Delta has no manager left');
select is(public.is_statistician('c1080000-0000-0000-0000-000000000011'), false,
  'the team losing its last manager makes the statistician role false at once');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"c1080000-0000-0000-0000-000000000011","role":"authenticated"}', true);
select is(public.is_match_statistician('c1084000-0000-0000-0000-000000000003'), false,
  'and the statistics access of the match is gone with it');
reset role;

-- teams with a manager again: the entry stays linked and the role comes back with the manager
insert into public.team_managers (team_profile_id, user_id, role) values
  ('c1081000-0000-0000-0000-000000000002', 'c1080000-0000-0000-0000-000000000008', 'manager');
select is(public.is_statistician('c1080000-0000-0000-0000-000000000011'), true,
  'when the team gets a manager again, the link works again');

select finish();
rollback;
