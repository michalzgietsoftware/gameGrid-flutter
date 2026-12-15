-- S126: leagues.name holds no control character (migration 20261215120000).
-- Covers: the CHECK exists under its name, inserts and updates with a newline, a carriage return, a tab, a NUL-free
-- DEL (U+007F) and U+0001 are refused with 23514, and ordinary names (spaces, Polish letters, emoji, punctuation)
-- are accepted. Every write runs in the test transaction, which is rolled back at the end.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- fixtures: owner profiles come from the auth.users trigger (handle_new_user)
insert into auth.users (id, email, email_confirmed_at) values
  ('c1260000-0000-0000-0000-000000000001', 'cn-owner@test.io', now());

-- 1. the constraint exists under its name on public.leagues
select is(
  (select count(*)::int from pg_constraint c
     join pg_class t on t.oid = c.conrelid
     join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public' and t.relname = 'leagues' and c.conname = 'leagues_name_no_control_chars' and c.contype = 'c'),
  1,
  'the CHECK leagues_name_no_control_chars exists on public.leagues');

-- 2-5. inserts with a control character are refused
select throws_ok(
  $$ insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status)
     values ('21111111-1111-1111-1111-111111111111', 'Summer' || chr(10) || 'League', '2026', 'c1260000-0000-0000-0000-000000000001',
             now() + interval '30 days', 'c1260000-0000-0000-0000-000000000001', 'c1260000-0000-0000-0000-000000000001', false, 'PLANNED') $$,
  '23514', null, 'an insert with a newline is refused (23514)');

select throws_ok(
  $$ insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status)
     values ('21111111-1111-1111-1111-111111111112', 'Summer' || chr(9) || 'League', '2026', 'c1260000-0000-0000-0000-000000000001',
             now() + interval '30 days', 'c1260000-0000-0000-0000-000000000001', 'c1260000-0000-0000-0000-000000000001', false, 'PLANNED') $$,
  '23514', null, 'an insert with a tab is refused (23514)');

select throws_ok(
  $$ insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status)
     values ('21111111-1111-1111-1111-111111111113', 'Summer' || chr(13) || 'League', '2026', 'c1260000-0000-0000-0000-000000000001',
             now() + interval '30 days', 'c1260000-0000-0000-0000-000000000001', 'c1260000-0000-0000-0000-000000000001', false, 'PLANNED') $$,
  '23514', null, 'an insert with a carriage return is refused (23514)');

select throws_ok(
  $$ insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status)
     values ('21111111-1111-1111-1111-111111111114', 'Summer' || chr(127) || 'League', '2026', 'c1260000-0000-0000-0000-000000000001',
             now() + interval '30 days', 'c1260000-0000-0000-0000-000000000001', 'c1260000-0000-0000-0000-000000000001', false, 'PLANNED') $$,
  '23514', null, 'an insert with DEL (U+007F) is refused (23514)');

-- a valid row to update
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('21111111-1111-1111-1111-111111111120', 'Clean', '2026', 'c1260000-0000-0000-0000-000000000001',
   now() + interval '30 days', 'c1260000-0000-0000-0000-000000000001', 'c1260000-0000-0000-0000-000000000001', false, 'PLANNED');

-- 6-7. updates with a control character are refused
select throws_ok(
  $$ update public.leagues set name = 'Bad' || chr(10) || 'name' where id = '21111111-1111-1111-1111-111111111120' $$,
  '23514', null, 'an update with a newline is refused (23514)');

select throws_ok(
  $$ update public.leagues set name = 'Bad' || chr(1) || 'name' where id = '21111111-1111-1111-1111-111111111120' $$,
  '23514', null, 'an update with U+0001 is refused (23514)');

-- 8. the stored value did not change
select is(
  (select name from public.leagues where id = '21111111-1111-1111-1111-111111111120'),
  'Clean', 'a refused update leaves the name unchanged');

-- 9-12. ordinary names are accepted (spaces, Polish letters, emoji, punctuation)
select lives_ok(
  $$ update public.leagues set name = 'Liga  Łódzka & Co. (2026)' where id = '21111111-1111-1111-1111-111111111120' $$,
  'a name with double spaces, Polish letters and punctuation is accepted');

select lives_ok(
  $$ update public.leagues set name = '🏐 Liga Pól' where id = '21111111-1111-1111-1111-111111111120' $$,
  'a name with an emoji is accepted');

select lives_ok(
  $$ update public.leagues set name = 'Liga Żółć ąęśćźńł' where id = '21111111-1111-1111-1111-111111111120' $$,
  'a name with Polish diacritics is accepted');

select is(
  (select name from public.leagues where id = '21111111-1111-1111-1111-111111111120'),
  'Liga Żółć ąęśćźńł', 'the accepted name is stored as given');

-- the rollback at the end leaves no state behind
select * from finish();
rollback;
