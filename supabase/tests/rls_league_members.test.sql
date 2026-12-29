-- S56 slice A: RLS on league_members roles (owner, admin, viewer, stranger, anon), team lifecycle guard,
-- league ownership field guard, membership reads and the match result log.
begin;
create extension if not exists pgtap with schema extensions;
select plan(57);

-- users: A owns P (private, PLANNED), S (STARTED, private) and PUB (public, PLANNED)
-- B is admin of P and S, C is viewer of P, D is a stranger
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'rlm-owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'rlm-admin@test.io'),
  ('cccccccc-0000-0000-0000-000000000003', 'rlm-viewer@test.io'),
  ('dddddddd-0000-0000-0000-000000000004', 'rlm-stranger@test.io');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted');

-- fixtures as the superuser (no auth.uid(): the owner rows come from the insert trigger)
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('11111111-1111-1111-1111-111111111111', 'P', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('22222222-2222-2222-2222-222222222222', 'S', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('33333333-3333-3333-3333-333333333333', 'PUB', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', true, 'PLANNED');
insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'viewer'),
  ('22222222-2222-2222-2222-222222222222', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin');
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'P1'),
  ('a2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'P2'),
  ('a3333333-3333-3333-3333-333333333333', '22222222-2222-2222-2222-222222222222', 'S1');
-- S becomes STARTED after its team is in place (the team guard refuses team writes once it is not PLANNED)
update public.leagues set status = 'STARTED' where id = '22222222-2222-2222-2222-222222222222';

-- 1-2: catalog. Only leagues_insert (creator), leagues_select (creator read back) and league_members_select_own (own row) may read user_id.
select is_empty($$ select policyname::text from pg_policies
  where schemaname = 'public'
    and tablename in ('leagues', 'teams', 'matches', 'match_result_log', 'match_referees', 'match_live', 'league_members')
    and (coalesce(qual, '') || coalesce(with_check, '')) ~ '\muser_id\M'
    and policyname not in ('leagues_insert', 'leagues_select', 'league_members_select_own') $$,
  'no policy on the league tables reads user_id except leagues_insert, leagues_select and league_members_select_own');
select ok(exists (select 1 from pg_policies where schemaname = 'public' and policyname = 'leagues_insert'
  and with_check ~ '\muser_id\M'),
  'leagues_insert keeps the creator check (the only policy that reads user_id)');

-- 3-13: writes in the PLANNED private league P
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ insert into public.teams (id, league_id, name) values ('a4444444-4444-4444-4444-444444444444', '11111111-1111-1111-1111-111111111111', 'P4') $$,
  'admin inserts a team in a PLANNED league');
select lives_ok($$ update public.teams set name = 'P1 renamed' where id = 'a1111111-1111-1111-1111-111111111111' $$,
  'admin updates a team in a PLANNED league');
select is((select name from public.teams where id = 'a1111111-1111-1111-1111-111111111111'), 'P1 renamed',
  'the admin rename is stored');
select lives_ok($$ delete from public.teams where id = 'a4444444-4444-4444-4444-444444444444' $$,
  'admin deletes a team in a PLANNED league');
select lives_ok($$ insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at)
  values ('e1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '1 day') $$,
  'admin inserts a match between two teams of the league');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ insert into public.teams (league_id, name) values ('11111111-1111-1111-1111-111111111111', 'viewer team') $$,
  '42501', null, 'viewer cannot insert a team');
select is_empty($$ update public.teams set name = 'hacked' where id = 'a1111111-1111-1111-1111-111111111111' returning id $$,
  'viewer updates no team');
select is_empty($$ delete from public.teams where id = 'a2222222-2222-2222-2222-222222222222' returning id $$,
  'viewer deletes no team');

select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ insert into public.teams (league_id, name) values ('11111111-1111-1111-1111-111111111111', 'intruder') $$,
  '42501', null, 'stranger cannot insert a team in a private league');
select is_empty($$ update public.teams set name = 'hacked' where id = 'a1111111-1111-1111-1111-111111111111' returning id $$,
  'stranger updates no team of a private league');

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ insert into public.teams (league_id, name) values ('33333333-3333-3333-3333-333333333333', 'anon team') $$,
  '42501', null, 'anon cannot insert a team');
select throws_ok($$ insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at)
  values ('33333333-3333-3333-3333-333333333333', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now()) $$,
  '42501', null, 'anon cannot insert a match');
reset role;

-- 14-21: visibility. A private league follows membership; a public league is read by everyone.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*)::int from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 1,
  'viewer reads the private league');
select is((select count(*)::int from public.teams where league_id = '11111111-1111-1111-1111-111111111111'), 2,
  'viewer reads the teams of the private league');

select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 1,
  'admin reads the private league');

select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 0,
  'stranger does not read the private league');
select is((select count(*)::int from public.teams where league_id = '11111111-1111-1111-1111-111111111111'), 0,
  'stranger does not read the teams of the private league');
select is((select count(*)::int from public.leagues where id = '33333333-3333-3333-3333-333333333333'), 1,
  'stranger reads the public league');

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select is((select count(*)::int from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 0,
  'anon does not read the private league');
select is((select count(*)::int from public.leagues where id = '33333333-3333-3333-3333-333333333333'), 1,
  'anon reads the public league');
reset role;

-- 22-27: team writes refused unless the league is PLANNED (STARTED league S, owner A and admin B)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ insert into public.teams (league_id, name) values ('22222222-2222-2222-2222-222222222222', 'late team') $$,
  '42501', null, 'owner cannot insert a team in a STARTED league');
select throws_ok($$ update public.teams set name = 'late rename' where id = 'a3333333-3333-3333-3333-333333333333' $$,
  '42501', null, 'owner cannot update a team in a STARTED league');
select throws_ok($$ delete from public.teams where id = 'a3333333-3333-3333-3333-333333333333' $$,
  '42501', null, 'owner cannot delete a team in a STARTED league');

select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ insert into public.teams (league_id, name) values ('22222222-2222-2222-2222-222222222222', 'late team') $$,
  '42501', null, 'admin cannot insert a team in a STARTED league');
select throws_ok($$ update public.teams set name = 'late rename' where id = 'a3333333-3333-3333-3333-333333333333' $$,
  '42501', null, 'admin cannot update a team in a STARTED league');
select throws_ok($$ delete from public.teams where id = 'a3333333-3333-3333-3333-333333333333' $$,
  '42501', null, 'admin cannot delete a team in a STARTED league');

-- 28-29: a team cannot move to another league
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ update public.teams set league_id = '11111111-1111-1111-1111-111111111111' where id = 'a3333333-3333-3333-3333-333333333333' $$,
  '42501', null, 'a team of a STARTED league cannot move to a PLANNED league');
select throws_ok($$ update public.teams set league_id = '22222222-2222-2222-2222-222222222222' where id = 'a1111111-1111-1111-1111-111111111111' $$,
  '42501', null, 'a team of a PLANNED league cannot move to a STARTED league');

-- 30-35: league settings. Admin may change name and visibility, never archive, creator or delete.
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ update public.leagues set name = 'P admin' where id = '11111111-1111-1111-1111-111111111111' $$,
  'admin updates the league name');
select throws_ok($$ update public.leagues set archived_at = now() where id = '11111111-1111-1111-1111-111111111111' $$,
  '42501', null, 'admin cannot archive a league');
select is_empty($$ delete from public.leagues where id = '11111111-1111-1111-1111-111111111111' returning id $$,
  'admin deletes no league');
select lives_ok($$ update public.leagues set is_public = true where id = '11111111-1111-1111-1111-111111111111' $$,
  'admin changes the visibility of the league');
select is((select is_public from public.leagues where id = '11111111-1111-1111-1111-111111111111'), true,
  'the visibility change is stored');

select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ update public.leagues set user_id = 'bbbbbbbb-0000-0000-0000-000000000002' where id = '11111111-1111-1111-1111-111111111111' $$,
  '42501', null, 'the owner cannot change the creator of a league');
select lives_ok($$ update public.leagues set archived_at = now() where id = '33333333-3333-3333-3333-333333333333' $$,
  'owner archives a league');
select isnt((select archived_at from public.leagues where id = '33333333-3333-3333-3333-333333333333'), null,
  'the archive timestamp is stored');

-- 36-38: membership reads
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.league_members where league_id = '11111111-1111-1111-1111-111111111111'), 3,
  'admin reads every membership row of the league (owner, admin, viewer)');
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*)::int from public.league_members), 1,
  'viewer reads only the own membership row');
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.league_members where league_id = '11111111-1111-1111-1111-111111111111'), 0,
  'stranger reads no membership row of the league');

-- 39-41: match result log: written by the trigger on a score change; owner and admin read it
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ update public.matches set home_score = 3, away_score = 1 where id = 'e1111111-1111-1111-1111-111111111111' $$,
  'admin enters a score');
select is((select count(*)::int from public.match_result_log where league_id = '11111111-1111-1111-1111-111111111111'), 1,
  'admin reads the result log of the league');
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*)::int from public.match_result_log where league_id = '11111111-1111-1111-1111-111111111111'), 0,
  'viewer reads no result log');

-- 42-46: the owner of a league with an extra admin keeps full access end to end
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ insert into public.teams (id, league_id, name) values ('a5555555-5555-5555-5555-555555555555', '11111111-1111-1111-1111-111111111111', 'P5') $$,
  'owner inserts a team in a league that has an extra admin');
select lives_ok($$ insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at)
  values ('e2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'a5555555-5555-5555-5555-555555555555', 'a1111111-1111-1111-1111-111111111111', now() + interval '2 days') $$,
  'owner inserts a match with the new team');
select lives_ok($$ update public.leagues set name = 'P owner' where id = '11111111-1111-1111-1111-111111111111' $$,
  'owner updates the league name');
select is((select count(*)::int from public.match_result_log where league_id = '11111111-1111-1111-1111-111111111111'), 1,
  'owner reads the result log');
select lives_ok($$ delete from public.leagues where id = '22222222-2222-2222-2222-222222222222' $$,
  'owner deletes a STARTED league; its teams go with it (the league row is gone, the team guard allows the cascade)');

-- 47-48: the deletion above removed league S and its team
select is((select count(*)::int from public.teams where league_id = '22222222-2222-2222-2222-222222222222'), 0,
  'the teams of the deleted league are gone');
select is((select count(*)::int from public.leagues where id = '22222222-2222-2222-2222-222222222222'), 0,
  'the owner deleted the STARTED league');

reset role;
-- 51-55: the creator inserts a PRIVATE league with insert ... returning and reads it back; a stranger cannot read it
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public)
  values ('55555555-5555-5555-5555-555555555555', 'Created private', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false)
  returning id, name $$, 'creator inserts a private league with insert ... returning');
select is((select name from public.leagues where id = '55555555-5555-5555-5555-555555555555'), 'Created private'::text,
  'creator reads back the new private league');
select is((select count(*)::int from public.league_members where league_id = '55555555-5555-5555-5555-555555555555' and role = 'owner'), 1,
  'the creator gets the owner row of the new private league');
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.leagues where id = '55555555-5555-5555-5555-555555555555'), 0,
  'stranger cannot read the new private league');

-- 56-57: the creator id is immutable for a client, even when the client sets the archiving flag itself
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select set_config('app.archiving_profile', 'on', true);
select throws_ok($$ update public.leagues set user_id = 'bbbbbbbb-0000-0000-0000-000000000002' where id = '55555555-5555-5555-5555-555555555555' $$,
  '42501', 'league_creator_immutable', 'owner cannot change leagues.user_id, even with app.archiving_profile = on set by the client');
select is((select user_id::text from public.leagues where id = '55555555-5555-5555-5555-555555555555'), 'aaaaaaaa-0000-0000-0000-000000000001',
  'the creator id is unchanged after the refused update');
select set_config('app.archiving_profile', 'off', true);

select * from finish();
rollback;
