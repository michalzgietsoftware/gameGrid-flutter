-- league_members (S54): enum, table, PK, one owner per league, RLS (own rows only), anon refused,
-- backfill and owner trigger, cascade on league delete, profile deletion (archive user).
begin;
create extension if not exists pgtap with schema extensions;
select plan(29);

-- users: A owns L1 and L3, B is admin of L1, C is viewer of L1, D is a stranger, E owns L2 and is deleted later
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'lm-owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'lm-admin@test.io'),
  ('cccccccc-0000-0000-0000-000000000003', 'lm-viewer@test.io'),
  ('dddddddd-0000-0000-0000-000000000004', 'lm-stranger@test.io'),
  ('55555555-0000-0000-0000-000000000005', 'lm-deleted@test.io');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted');

-- 1-8: schema
select is((select array_agg(enumlabel::text order by enumsortorder) from pg_enum where enumtypid = 'public.league_role'::regtype),
  array['owner', 'admin', 'viewer'], 'league_role has owner, admin, viewer (no referee)');
select has_table('public', 'league_members', 'league_members table exists');
select is((select array_agg(a.attname::text order by a.attnum) from pg_index i
  join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any (i.indkey)
  where i.indrelid = 'public.league_members'::regclass and i.indisprimary),
  array['league_id', 'user_id'], 'primary key is (league_id, user_id)');
select ok(exists (select 1 from pg_indexes where tablename = 'league_members' and indexname = 'idx_league_members_user_id' and indexdef like '%(user_id)%'),
  'index on user_id exists');
select ok(exists (select 1 from pg_indexes where tablename = 'league_members' and indexname = 'league_members_one_owner_idx'
  and indexdef like 'CREATE UNIQUE INDEX%' and indexdef like '%WHERE (role = ''owner''::league_role)%'),
  'partial unique index allows one owner per league');
select ok((select relrowsecurity from pg_class where oid = 'public.league_members'::regclass), 'RLS is enabled on league_members');
select ok(exists (select 1 from pg_trigger where tgrelid = 'public.leagues'::regclass and tgname = 'trigger_add_league_owner_member'),
  'owner trigger is attached to leagues');
select ok(not has_table_privilege('anon', 'public.league_members', 'select') and not has_table_privilege('authenticated', 'public.league_members', 'insert'),
  'anon has no privilege; authenticated cannot insert');

-- 9: the owner trigger function is not callable by clients
select ok(not has_function_privilege('authenticated', 'public.add_league_owner_member()', 'execute'),
  'authenticated cannot execute the owner trigger function');

-- 10-11: backfill (the seed and the migration leave every league with exactly its owner row)
select is((select count(*)::int from public.leagues l where not exists (
  select 1 from public.league_members m where m.league_id = l.id and m.user_id = l.user_id and m.role = 'owner')),
  0, 'every league has an owner row equal to leagues.user_id');
select is((select count(*)::int from public.league_members where role = 'owner'),
  (select count(*)::int from public.leagues), 'owner rows count equals leagues count');

-- 12-13: a league created by an authenticated user gets its owner row in the same transaction
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('11111111-1111-1111-1111-111111111111', 'L1', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false);
reset role;
select is((select user_id from public.league_members where league_id = '11111111-1111-1111-1111-111111111111' and role = 'owner'),
  'aaaaaaaa-0000-0000-0000-000000000001'::uuid, 'insert trigger creates the owner row for a new league');
select is((select count(*)::int from public.league_members where league_id = '11111111-1111-1111-1111-111111111111'), 1,
  'a new league has exactly one membership row');

-- fixtures as the superuser: L2 owned by E, L3 owned by A, extra memberships
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('22222222-2222-2222-2222-222222222222', 'L2', '2026', '55555555-0000-0000-0000-000000000005', now() + interval '30 days', '55555555-0000-0000-0000-000000000005', '55555555-0000-0000-0000-000000000005', false),
  ('33333333-3333-3333-3333-333333333333', 'L3', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false);
insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'viewer'),
  ('11111111-1111-1111-1111-111111111111', '55555555-0000-0000-0000-000000000005', 'viewer'),
  ('22222222-2222-2222-2222-222222222222', 'aaaaaaaa-0000-0000-0000-000000000001', 'admin'),
  ('33333333-3333-3333-3333-333333333333', '55555555-0000-0000-0000-000000000005', 'admin');

-- 14-15: exactly one owner per league
select throws_ok($$ insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000002', 'owner') $$,
  '23505', null, 'a second owner in the same league is refused');
select is((select count(*)::int from public.league_members where league_id = '11111111-1111-1111-1111-111111111111' and role = 'owner'), 1,
  'league L1 still has exactly one owner');

-- 16-21: read rules for clients
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
-- S56: admins read every membership row of their league (league_members_select_admin); L1 has four rows
select is((select count(*)::int from public.league_members), 4, 'admin B reads all rows of L1 (owner, admin, two viewers), S56 admin read');

select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
-- S56: owner A reads all rows of L1 (4), L2 (2, A is admin) and L3 (2, A is owner): 8
select is((select count(*)::int from public.league_members), 8, 'owner A reads the rows of every league where A is owner or admin (S56)');
select is((select count(*)::int from public.league_members where league_id = '33333333-3333-3333-3333-333333333333' and user_id <> 'aaaaaaaa-0000-0000-0000-000000000001'), 1,
  'owner A reads the other member of L3 (E, admin) because A is its owner (S56)');

select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.league_members), 0, 'stranger D reads no membership rows');

select throws_ok($$ insert into public.league_members (league_id, user_id, role) values
  ('33333333-3333-3333-3333-333333333333', 'dddddddd-0000-0000-0000-000000000004', 'viewer') $$,
  '42501', null, 'client cannot insert a membership row');

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ select count(*) from public.league_members $$, '42501', null, 'anon cannot read league_members');
reset role;

-- 22-27: profile deletion of E (owner of L2; viewer of L1; admin of L3)
select is((select count(*)::int from public.league_members where user_id = '55555555-0000-0000-0000-000000000005'), 3,
  'deleted user E has three memberships before the profile is deleted');
select lives_ok($$ delete from public.profiles where id = '55555555-0000-0000-0000-000000000005' $$,
  'deleting the profile of E succeeds');
select is((select user_id from public.league_members where league_id = '22222222-2222-2222-2222-222222222222' and role = 'owner'),
  '00000000-0000-0000-0000-000000000002'::uuid, 'owner row of L2 moves to the archive user');
select is((select user_id from public.leagues where id = '22222222-2222-2222-2222-222222222222'),
  '00000000-0000-0000-0000-000000000002'::uuid, 'leagues.user_id of L2 moves to the archive user (unchanged behaviour)');
select is((select count(*)::int from public.league_members where user_id = '55555555-0000-0000-0000-000000000005'), 0,
  'viewer and admin memberships of E are removed');
select is((select count(*)::int from public.league_members where league_id = '11111111-1111-1111-1111-111111111111' and role = 'owner'
  and user_id = 'aaaaaaaa-0000-0000-0000-000000000001'), 1, 'owner of L1 (not deleted) is unchanged');

-- 28-29: cascade on league delete
select ok((select count(*) from public.league_members where league_id = '33333333-3333-3333-3333-333333333333') > 0,
  'league L3 has memberships before the delete');
delete from public.leagues where id = '33333333-3333-3333-3333-333333333333';
select is((select count(*)::int from public.league_members where league_id = '33333333-3333-3333-3333-333333333333'), 0,
  'deleting a league cascades to its memberships');

select * from finish();
rollback;
