-- RLS on leagues/teams/profiles: owner vs other user vs anon, private vs public leagues, archive user.
begin;
create extension if not exists pgtap with schema extensions;
select plan(15);

insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'other@test.io');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted');

select is((select full_name from public.profiles where id = 'aaaaaaaa-0000-0000-0000-000000000001'), 'owner', 'signup creates a profile named after the email prefix');

-- fixtures as owner: one private + one public league, a team in each
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('11111111-1111-1111-1111-111111111111', 'Private', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false),
  ('22222222-2222-2222-2222-222222222222', 'Public', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', true);
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'P1'),
  ('a2222222-2222-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'U1');

select is((select count(*)::int from public.leagues), 2, 'owner sees both own leagues');
select is((select created_by from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 'aaaaaaaa-0000-0000-0000-000000000001'::uuid, 'audit trigger sets created_by');
select is((select version from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 1, 'new league starts at version 1');
update public.leagues set name = 'Private 2' where id = '11111111-1111-1111-1111-111111111111';
select is((select version from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 2, 'update bumps version');

-- other authenticated user
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.leagues), 1, 'other user sees only the public league');
select is((select count(*)::int from public.teams), 1, 'other user sees only teams of the public league');
select throws_ok($$ insert into public.leagues (name, season_name, user_id, start_date, created_by, updated_by)
  values ('X', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now(), 'bbbbbbbb-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-000000000002') $$,
  '42501', null, 'other user cannot create a league owned by someone else');
select is_empty($$ update public.leagues set name = 'hacked' where id = '22222222-2222-2222-2222-222222222222' returning 1 $$, 'other user cannot update a public league');
select is_empty($$ delete from public.leagues where id = '22222222-2222-2222-2222-222222222222' returning 1 $$, 'other user cannot delete a public league');
select throws_ok($$ insert into public.teams (league_id, name) values ('22222222-2222-2222-2222-222222222222', 'intruder') $$,
  '42501', null, 'other user cannot add a team to a public league');
select is((select count(*)::int from public.profiles), 1, 'a user sees only their own profile');

-- anon
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select is((select count(*)::int from public.leagues), 1, 'anon sees only public leagues');
select is((select count(*)::int from public.teams), 1, 'anon sees only teams of public leagues');
select is((select count(*)::int from public.profiles), 0, 'anon sees no profiles');

select * from finish();
rollback;
