-- S56 slice B: the five league RPCs check the league role (owner or admin) instead of leagues.user_id.
-- Functions: create_referee_invite and abort_live_match (SECURITY DEFINER), generate_league_schedule,
-- transition_league_status_safe and anonymize_team (SECURITY INVOKER, the role check is inside the function).
-- Users: A owns every league; B is admin of P and Q; C is viewer of P and Q; D is a stranger; anon has no EXECUTE.
-- Leagues: P (private, matches for the referee RPCs), Q (private, schedule, team and status RPCs), PUB (public).
begin;
create extension if not exists pgtap with schema extensions;
select plan(35);

insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'rpc-owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'rpc-admin@test.io'),
  ('cccccccc-0000-0000-0000-000000000003', 'rpc-viewer@test.io'),
  ('dddddddd-0000-0000-0000-000000000004', 'rpc-stranger@test.io');

-- fixtures as the superuser (no auth.uid(): the owner rows come from the insert trigger)
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('11111111-1111-1111-1111-111111111111', 'P', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('44444444-4444-4444-4444-444444444444', 'Q', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('33333333-3333-3333-3333-333333333333', 'PUB', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', true, 'PLANNED');
insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'viewer'),
  ('44444444-4444-4444-4444-444444444444', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('44444444-4444-4444-4444-444444444444', 'cccccccc-0000-0000-0000-000000000003', 'viewer');
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'P1'),
  ('a2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'P2'),
  ('a4444444-4444-4444-4444-444444444444', '44444444-4444-4444-4444-444444444444', 'Q1'),
  ('a5555555-5555-5555-5555-555555555555', '44444444-4444-4444-4444-444444444444', 'Q2'),
  ('a6666666-6666-6666-6666-666666666666', '33333333-3333-3333-3333-333333333333', 'U1'),
  ('a7777777-7777-7777-7777-777777777777', '33333333-3333-3333-3333-333333333333', 'U2');
-- P: m1 is not started (invite target); m2 and m3 are live (abort targets). The live flag is set through
-- the RPC bypass, which the superuser may use (current_user is not a client role).
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('e1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '2 days'),
  ('e2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '3 days'),
  ('e3333333-3333-3333-3333-333333333333', '11111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', 'a1111111-1111-1111-1111-111111111111', now() + interval '4 days');
select set_config('app.referee_rpc', 'on', true);
update public.matches set started_at = now() where id in ('e2222222-2222-2222-2222-222222222222', 'e3333333-3333-3333-3333-333333333333');
select set_config('app.referee_rpc', 'off', true);

select set_config('test.q_payload', '[{"home_team_id":"a4444444-4444-4444-4444-444444444444","away_team_id":"a5555555-5555-5555-5555-555555555555","scheduled_at":"2027-03-01T10:00:00Z"}]', true);
select set_config('test.pub_payload', '[{"home_team_id":"a6666666-6666-6666-6666-666666666666","away_team_id":"a7777777-7777-7777-7777-777777777777","scheduled_at":"2027-03-01T10:00:00Z"}]', true);

-- 1-3: catalog. The five functions exist, none reads leagues.user_id, each checks the league role.
select is((select count(*)::int from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('create_referee_invite', 'abort_live_match', 'generate_league_schedule',
                      'transition_league_status_safe', 'anonymize_team')),
  5, 'all five league RPCs exist');
select is_empty($$ select p.proname::text from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('create_referee_invite', 'abort_live_match', 'generate_league_schedule',
                      'transition_league_status_safe', 'anonymize_team')
    and p.prosrc like '%user_id%' $$,
  'no league RPC reads leagues.user_id');
select is((select count(*)::int from pg_proc p
  where p.pronamespace = 'public'::regnamespace
    and p.proname in ('create_referee_invite', 'abort_live_match', 'generate_league_schedule',
                      'transition_league_status_safe', 'anonymize_team')
    and p.prosrc like '%has_league_role(%'),
  5, 'each league RPC checks the league role with has_league_role');

-- 4-8: create_referee_invite on m1 (P, not started). Owner and admin may, viewer, stranger and anon may not.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select ok((public.create_referee_invite('e1111111-1111-1111-1111-111111111111') ->> 'token') is not null,
  'owner creates a referee invite');
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select ok((public.create_referee_invite('e1111111-1111-1111-1111-111111111111') ->> 'token') is not null,
  'admin creates a referee invite');
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select public.create_referee_invite('e1111111-1111-1111-1111-111111111111') $$, '42501', 'not_league_owner',
  'viewer cannot create a referee invite');
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.create_referee_invite('e1111111-1111-1111-1111-111111111111') $$, '42501', 'not_league_owner',
  'stranger cannot create a referee invite');
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ select public.create_referee_invite('e1111111-1111-1111-1111-111111111111') $$, '42501', null,
  'anon cannot create a referee invite');
reset role;

-- 9-15: abort_live_match on m2 and m3 (P, live). Viewer, stranger and anon are refused; owner and admin abort.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select public.abort_live_match('e2222222-2222-2222-2222-222222222222') $$, '42501', 'not_league_owner',
  'viewer cannot abort a live match');
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.abort_live_match('e2222222-2222-2222-2222-222222222222') $$, '42501', 'not_league_owner',
  'stranger cannot abort a live match');
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ select public.abort_live_match('e2222222-2222-2222-2222-222222222222') $$, '42501', null,
  'anon cannot abort a live match');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select public.abort_live_match('e2222222-2222-2222-2222-222222222222') $$, 'owner aborts a live match');
select ok((select started_at from public.matches where id = 'e2222222-2222-2222-2222-222222222222') is null,
  'the owner abort clears the start of m2');
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ select public.abort_live_match('e3333333-3333-3333-3333-333333333333') $$, 'admin aborts a live match');
select ok((select started_at from public.matches where id = 'e3333333-3333-3333-3333-333333333333') is null,
  'the admin abort clears the start of m3');
reset role;

-- 16-23: generate_league_schedule on Q (owner and admin regenerate; viewer, stranger and anon are refused;
-- a stranger is refused on the public league PUB and PUB gets no matches).
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select success from public.generate_league_schedule('44444444-4444-4444-4444-444444444444', current_setting('test.q_payload')::jsonb)),
  true, 'owner generates the schedule');
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select success from public.generate_league_schedule('44444444-4444-4444-4444-444444444444', current_setting('test.q_payload')::jsonb)),
  true, 'admin generates the schedule');
select is((select count(*)::int from public.matches where league_id = '44444444-4444-4444-4444-444444444444'), 1,
  'the admin regeneration replaces the SCHEDULED matches of the league');
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select * from public.generate_league_schedule('44444444-4444-4444-4444-444444444444', current_setting('test.q_payload')::jsonb) $$,
  '42501', 'not_league_admin', 'viewer cannot generate a schedule (raised, not success = false)');
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select * from public.generate_league_schedule('44444444-4444-4444-4444-444444444444', current_setting('test.q_payload')::jsonb) $$,
  '42501', 'not_league_admin', 'stranger cannot generate a schedule in a private league');
select throws_ok($$ select * from public.generate_league_schedule('33333333-3333-3333-3333-333333333333', current_setting('test.pub_payload')::jsonb) $$,
  '42501', 'not_league_admin', 'stranger cannot generate a schedule in a public league');
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ select * from public.generate_league_schedule('44444444-4444-4444-4444-444444444444', current_setting('test.q_payload')::jsonb) $$,
  '42501', null, 'anon cannot generate a schedule');
reset role;
select is((select count(*)::int from public.matches where league_id = '33333333-3333-3333-3333-333333333333'), 0,
  'the refused stranger schedule creates no matches in the public league');

-- 24-29: anonymize_team on Q (teams Q1 and Q2 while Q is PLANNED). Owner and admin anonymize; viewer, stranger
-- and anon are refused.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select public.anonymize_team('a4444444-4444-4444-4444-444444444444') $$, 'owner anonymizes a team');
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select lives_ok($$ select public.anonymize_team('a5555555-5555-5555-5555-555555555555') $$, 'admin anonymizes a team');
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select public.anonymize_team('a4444444-4444-4444-4444-444444444444') $$, '42501', 'not_league_admin',
  'viewer cannot anonymize a team');
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.anonymize_team('a4444444-4444-4444-4444-444444444444') $$, '42501', 'not_league_admin',
  'stranger cannot anonymize a team');
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ select public.anonymize_team('a4444444-4444-4444-4444-444444444444') $$, '42501', null,
  'anon cannot anonymize a team');
reset role;
select is((select count(*)::int from public.teams where league_id = '44444444-4444-4444-4444-444444444444' and left(name, 5) = 'Team_'), 2,
  'both anonymized teams of Q carry the anonymized name and the refused calls changed nothing');

-- 30-35: transition_league_status_safe on PUB (stranger, refused) and Q (viewer, anon refused;
-- owner and admin move the league on). Versions are read inside the call, so the expected version is current.
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"dddddddd-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select * from public.transition_league_status_safe('33333333-3333-3333-3333-333333333333', 1, 'STARTED') $$, '42501', 'not_league_admin',
  'stranger cannot change the status of a public league (raised, not success = true with a NULL version)');
reset role;
select is((select status::text || ':' || version::text from public.leagues where id = '33333333-3333-3333-3333-333333333333'), 'PLANNED:1',
  'the public league is unchanged after the refused stranger transition');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"cccccccc-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select * from public.transition_league_status_safe('44444444-4444-4444-4444-444444444444', 1, 'STARTED') $$, '42501', 'not_league_admin',
  'viewer cannot change the status of a league');
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select throws_ok($$ select * from public.transition_league_status_safe('44444444-4444-4444-4444-444444444444', 1, 'STARTED') $$, '42501', null,
  'anon cannot change the status of a league');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select success from public.transition_league_status_safe('44444444-4444-4444-4444-444444444444',
  (select version from public.leagues where id = '44444444-4444-4444-4444-444444444444'), 'STARTED')), true,
  'owner moves the league to STARTED');
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select success from public.transition_league_status_safe('44444444-4444-4444-4444-444444444444',
  (select version from public.leagues where id = '44444444-4444-4444-4444-444444444444'), 'FINISHED',
  (select start_date + interval '1 day' from public.leagues where id = '44444444-4444-4444-4444-444444444444'))), true,
  'admin moves the league to FINISHED (finished_at after start_date, leagues_dates_logical)');

select * from finish();
rollback;
