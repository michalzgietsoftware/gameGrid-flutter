-- system/archive users: guarded rows exist, are banned, have no password, cannot be used as
-- audit owners by clients, and account deletion still reassigns leagues to the archive user.
begin;
create extension if not exists pgtap with schema extensions;
select plan(11);

-- 1-3: rows from the guarded block (migration 20260101000400)
select is((select count(*)::int from auth.users where id in ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002')),
  2, 'system and archive users exist');
select is((select count(*)::int from auth.users where id in ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002') and banned_until = 'infinity'),
  2, 'system and archive users are banned forever');
select is((select count(*)::int from auth.users where id in ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002') and encrypted_password is not null),
  0, 'system and archive users have no password');

-- 4: re-running the guard's insert changes nothing
insert into auth.users (id, email, banned_until) values
  ('00000000-0000-0000-0000-000000000001', 'system@example.com', 'infinity'),
  ('00000000-0000-0000-0000-000000000002', 'archive@example.com', 'infinity')
on conflict do nothing;
select is((select count(*)::int from auth.users where id in ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002')),
  2, 'guard insert is idempotent');

-- 5: profiles of both system users exist with their names
select is((select string_agg(full_name, ',' order by full_name) from public.profiles where id in ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002')),
  'Archive User,System User', 'system and archive profiles are named');

-- fixture: a normal owner with one league
insert into auth.users (id, email) values ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@test.io');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- 6: a client cannot set the system user as created_by/updated_by (audit trigger uses auth.uid())
select lives_ok($$ insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by)
  values ('11111111-1111-1111-1111-111111111111', 'Audit', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days',
          '00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000001') $$,
  'client insert naming the system user as audit owner is accepted');
select isnt((select created_by from public.leagues where id = '11111111-1111-1111-1111-111111111111'),
  '00000000-0000-0000-0000-000000000001'::uuid, 'created_by is not the system user');
select isnt((select updated_by from public.leagues where id = '11111111-1111-1111-1111-111111111111'),
  '00000000-0000-0000-0000-000000000001'::uuid, 'updated_by is not the system user');

-- 7: a client cannot reassign a league to the archive user (RLS: user_id must be auth.uid())
select throws_ok($$ update public.leagues set user_id = '00000000-0000-0000-0000-000000000002'
  where id = '11111111-1111-1111-1111-111111111111' $$, '42501', null, 'client cannot hand a league to the archive user');

-- 8-9: deleting a normal user reassigns its leagues to the archive user (handle_profile_deletion)
reset role;
delete from auth.users where id = 'aaaaaaaa-0000-0000-0000-000000000001';
select is((select count(*)::int from public.leagues where id = '11111111-1111-1111-1111-111111111111' and user_id = '00000000-0000-0000-0000-000000000002'),
  1, 'deleted user league is reassigned to the archive user');
select is((select count(*)::int from public.leagues where id = '11111111-1111-1111-1111-111111111111' and created_by = '00000000-0000-0000-0000-000000000002'),
  1, 'audit columns of the reassigned league point to the archive user');

select * from finish();
rollback;
