-- league lifecycle triggers, optimistic-locking RPC, cron target, execute grants, account deletion, RLS enabled everywhere.
begin;
create extension if not exists pgtap with schema extensions;
select plan(28);

insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'other@test.io');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted');

select is((select count(*)::int from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and not c.relrowsecurity),
  0, 'RLS is enabled on every public table');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
-- L1: start date in the past, driven by match results; L2: future, driven by the RPC
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by) values
  ('11111111-1111-1111-1111-111111111111', 'L1', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() - interval '10 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001'),
  ('22222222-2222-2222-2222-222222222222', 'L2', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001');
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'A'),
  ('a1111111-1111-1111-1111-222222222222', '11111111-1111-1111-1111-111111111111', 'B'),
  ('a1111111-1111-1111-1111-333333333333', '11111111-1111-1111-1111-111111111111', 'C'),
  ('a1111111-1111-1111-1111-444444444444', '11111111-1111-1111-1111-111111111111', 'D');
select is((select status::text from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 'PLANNED', 'new league is PLANNED');

insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('c1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-222222222222', now()),
  ('c2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-222222222222', 'a1111111-1111-1111-1111-333333333333', now());
select is((select status::text from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 'STARTED', 'a match write on a league whose start_date passed starts it');
update public.matches set status = 'FINISHED', home_score = 3, away_score = 0 where id = 'c1111111-1111-1111-1111-111111111111';
select is((select status::text from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 'STARTED', 'still STARTED while a match is scheduled');
update public.matches set status = 'FINISHED', home_score = 3, away_score = 2 where id = 'c2222222-2222-2222-2222-222222222222';
select is((select status::text from public.leagues where id = '11111111-1111-1111-1111-111111111111'), 'FINISHED', 'last finished match finishes the league');
select isnt((select finished_at from public.leagues where id = '11111111-1111-1111-1111-111111111111'), null, 'finished_at is set');

-- optimistic locking RPC
select is((select success from public.transition_league_status_safe('22222222-2222-2222-2222-222222222222', 1, 'STARTED')), true, 'RPC transitions with the expected version');
select is((select success from public.transition_league_status_safe('22222222-2222-2222-2222-222222222222', 1, 'FINISHED')), false, 'RPC rejects a stale version');
select is((select error_message from public.transition_league_status_safe('22222222-2222-2222-2222-222222222222', 2, 'PLANNED')), 'Invalid status transition - cannot move backward', 'RPC rejects backward transitions');
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select * from public.transition_league_status_safe('22222222-2222-2222-2222-222222222222', 2, 'FINISHED') $$, '42501', 'not_league_admin', 'RPC is owner or admin only (raises for a stranger, S56)');

-- execute grants
set local role anon;
select throws_ok($$ select public.transition_planned_leagues_to_started() $$, '42501', null, 'anon cannot run the cron function');
select throws_ok($$ select * from public.generate_league_schedule('11111111-1111-1111-1111-111111111111', '[]') $$, '42501', null, 'anon cannot generate schedules');

-- account deletion hands leagues to the archive user
reset role;

-- S71 edge cases (leagues owned by the other user, so the archive count below is unaffected)
-- quirk 1: one write moves a PLANNED league with a finished last match straight to FINISHED
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by) values
  ('33333333-3333-3333-3333-333333333333', 'L3', '2026', 'bbbbbbbb-0000-0000-0000-000000000002', now() - interval '1 day', 'bbbbbbbb-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-000000000002');
insert into public.teams (id, league_id, name) values
  ('d3000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'A'),
  ('d3000000-0000-0000-0000-000000000002', '33333333-3333-3333-3333-333333333333', 'B');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score) values
  ('e3000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'd3000000-0000-0000-0000-000000000001', 'd3000000-0000-0000-0000-000000000002', now(), 'FINISHED', 3, 0);
select is((select status::text from public.leagues where id = '33333333-3333-3333-3333-333333333333'), 'FINISHED', 'one finished match in a PLANNED league finishes it in one write');
select ok((select finished_at > start_date from public.leagues where id = '33333333-3333-3333-3333-333333333333'), 'finished_at is after start_date (past start)');

-- quirk 2: future start_date, last result entered: no leagues_dates_logical violation
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by) values
  ('44444444-4444-4444-4444-444444444444', 'L4', '2026', 'bbbbbbbb-0000-0000-0000-000000000002', now() + interval '30 days', 'bbbbbbbb-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-000000000002');
insert into public.teams (id, league_id, name) values
  ('d4000000-0000-0000-0000-000000000001', '44444444-4444-4444-4444-444444444444', 'A'),
  ('d4000000-0000-0000-0000-000000000002', '44444444-4444-4444-4444-444444444444', 'B');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('e4000000-0000-0000-0000-000000000001', '44444444-4444-4444-4444-444444444444', 'd4000000-0000-0000-0000-000000000001', 'd4000000-0000-0000-0000-000000000002', now());
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0 where id = 'e4000000-0000-0000-0000-000000000001' $$, 'finishing the last match of a future-start league does not raise');
select is((select status::text from public.leagues where id = '44444444-4444-4444-4444-444444444444'), 'FINISHED', 'future-start league is FINISHED after its last result');
select ok((select finished_at > start_date from public.leagues where id = '44444444-4444-4444-4444-444444444444'), 'finished_at is after a future start_date');

-- quirk 3: day boundary, trigger and cron use the same predicate (start_date <= current_date)
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by) values
  ('55555555-5555-5555-5555-555555555555', 'L5', '2026', 'bbbbbbbb-0000-0000-0000-000000000002', (current_date + 1)::timestamptz, 'bbbbbbbb-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-000000000002'),
  ('66666666-6666-6666-6666-666666666666', 'L6', '2026', 'bbbbbbbb-0000-0000-0000-000000000002', current_date::timestamptz, 'bbbbbbbb-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-000000000002'),
  ('77777777-7777-7777-7777-777777777777', 'L7', '2026', 'bbbbbbbb-0000-0000-0000-000000000002', current_date::timestamptz, 'bbbbbbbb-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-000000000002');
insert into public.teams (id, league_id, name) values
  ('d5000000-0000-0000-0000-000000000001', '55555555-5555-5555-5555-555555555555', 'A'),
  ('d5000000-0000-0000-0000-000000000002', '55555555-5555-5555-5555-555555555555', 'B'),
  ('d6000000-0000-0000-0000-000000000001', '66666666-6666-6666-6666-666666666666', 'A'),
  ('d6000000-0000-0000-0000-000000000002', '66666666-6666-6666-6666-666666666666', 'B'),
  ('d6000000-0000-0000-0000-000000000003', '66666666-6666-6666-6666-666666666666', 'C'),
  ('d6000000-0000-0000-0000-000000000004', '66666666-6666-6666-6666-666666666666', 'D'),
  ('d7000000-0000-0000-0000-000000000001', '77777777-7777-7777-7777-777777777777', 'A'),
  ('d7000000-0000-0000-0000-000000000002', '77777777-7777-7777-7777-777777777777', 'B'),
  ('d7000000-0000-0000-0000-000000000003', '77777777-7777-7777-7777-777777777777', 'C'),
  ('d7000000-0000-0000-0000-000000000004', '77777777-7777-7777-7777-777777777777', 'D');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('e5000000-0000-0000-0000-000000000001', '55555555-5555-5555-5555-555555555555', 'd5000000-0000-0000-0000-000000000001', 'd5000000-0000-0000-0000-000000000002', now()),
  ('e6000000-0000-0000-0000-000000000001', '66666666-6666-6666-6666-666666666666', 'd6000000-0000-0000-0000-000000000001', 'd6000000-0000-0000-0000-000000000002', now()),
  ('e7000000-0000-0000-0000-000000000001', '77777777-7777-7777-7777-777777777777', 'd7000000-0000-0000-0000-000000000001', 'd7000000-0000-0000-0000-000000000002', now());
-- L7 got a match, which the trigger already starts (start today); back to PLANNED so the cron test below starts it
update public.leagues set status = 'PLANNED' where id = '77777777-7777-7777-7777-777777777777';
select is((select status::text from public.leagues where id = '55555555-5555-5555-5555-555555555555'), 'PLANNED', 'trigger: start_date tomorrow does not start the league');
select is((select status::text from public.leagues where id = '66666666-6666-6666-6666-666666666666'), 'STARTED', 'trigger: start_date today (midnight) starts the league');
select public.transition_planned_leagues_to_started();
select is((select status::text from public.leagues where id = '55555555-5555-5555-5555-555555555555'), 'PLANNED', 'cron: start_date tomorrow does not start the league');
select is((select status::text from public.leagues where id = '77777777-7777-7777-7777-777777777777'), 'STARTED', 'cron: start_date today (midnight) starts the league');

-- S151: a league with a knockout stage finishes after its final, not after its last regular match
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by) values
  ('88888888-8888-8888-8888-888888888888', 'L8', '2026', 'bbbbbbbb-0000-0000-0000-000000000002', now() - interval '3 days', 'bbbbbbbb-0000-0000-0000-000000000002', 'bbbbbbbb-0000-0000-0000-000000000002');
insert into public.teams (id, league_id, name) values
  ('d8000000-0000-0000-0000-000000000001', '88888888-8888-8888-8888-888888888888', 'A'),
  ('d8000000-0000-0000-0000-000000000002', '88888888-8888-8888-8888-888888888888', 'B'),
  ('d8000000-0000-0000-0000-000000000003', '88888888-8888-8888-8888-888888888888', 'C'),
  ('d8000000-0000-0000-0000-000000000004', '88888888-8888-8888-8888-888888888888', 'D');
insert into public.league_stages (id, league_id, kind, position, playoff_qualifiers) values
  ('f8000000-0000-0000-0000-000000000001', '88888888-8888-8888-8888-888888888888', 'knockout', 2, 2);
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('e8000000-0000-0000-0000-000000000001', '88888888-8888-8888-8888-888888888888', 'd8000000-0000-0000-0000-000000000001', 'd8000000-0000-0000-0000-000000000002', now());
update public.matches set status = 'FINISHED', home_score = 3, away_score = 0 where id = 'e8000000-0000-0000-0000-000000000001';
select is((select status::text from public.leagues where id = '88888888-8888-8888-8888-888888888888'), 'STARTED', 'a playoff is configured: the last regular match does not finish the league');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, stage_id) values
  ('e8000000-0000-0000-0000-000000000002', '88888888-8888-8888-8888-888888888888', 'd8000000-0000-0000-0000-000000000001', 'd8000000-0000-0000-0000-000000000003', now(), 'f8000000-0000-0000-0000-000000000001');
insert into public.bracket_nodes (id, stage_id, round, position, kind, home_source, away_source, home_team_id, away_team_id, match_id) values
  ('a8000000-0000-0000-0000-000000000001', 'f8000000-0000-0000-0000-000000000001', 1, 1, 'main', 'table:1', 'table:2', 'd8000000-0000-0000-0000-000000000001', 'd8000000-0000-0000-0000-000000000003', 'e8000000-0000-0000-0000-000000000002');
select is((select status::text from public.leagues where id = '88888888-8888-8888-8888-888888888888'), 'STARTED', 'a SCHEDULED final keeps the league STARTED');
update public.matches set status = 'FINISHED', home_score = 3, away_score = 1, set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":20,"away":25},{"home":25,"away":18}]}' where id = 'e8000000-0000-0000-0000-000000000002';
select is((select status::text from public.leagues where id = '88888888-8888-8888-8888-888888888888'), 'FINISHED', 'the finished final finishes the league');
select isnt((select finished_at from public.leagues where id = '88888888-8888-8888-8888-888888888888'), null, 'finished_at is set');
select is((select winner_team_id from public.bracket_nodes where id = 'a8000000-0000-0000-0000-000000000001'), 'd8000000-0000-0000-0000-000000000001'::uuid, 'the advancement trigger stored the winner of the final');
select is((select count(*)::int from public.matches where league_id = '88888888-8888-8888-8888-888888888888'), 2, 'no further match was created after the final');

delete from auth.users where id = 'aaaaaaaa-0000-0000-0000-000000000001';
select is((select count(*)::int from public.leagues where user_id = '00000000-0000-0000-0000-000000000002'), 2, 'deleting a user reassigns the leagues to the archive user');

select * from finish();
rollback;
