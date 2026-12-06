-- league lifecycle triggers, optimistic-locking RPC, cron target, execute grants, account deletion, RLS enabled everywhere.
begin;
create extension if not exists pgtap with schema extensions;
select plan(13);

insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'other@test.io');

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
  ('a1111111-1111-1111-1111-333333333333', '11111111-1111-1111-1111-111111111111', 'C');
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
select is((select error_message from public.transition_league_status_safe('22222222-2222-2222-2222-222222222222', 2, 'FINISHED')), 'League not found', 'RPC is owner-only (RLS)');

-- execute grants
set local role anon;
select throws_ok($$ select public.transition_planned_leagues_to_started() $$, '42501', null, 'anon cannot run the cron function');
select throws_ok($$ select * from public.generate_league_schedule('11111111-1111-1111-1111-111111111111', '[]') $$, '42501', null, 'anon cannot generate schedules');

-- account deletion hands leagues to the archive user
reset role;
delete from auth.users where id = 'aaaaaaaa-0000-0000-0000-000000000001';
select is((select count(*)::int from public.leagues where user_id = '00000000-0000-0000-0000-000000000002'), 2, 'deleting a user reassigns the leagues to the archive user');

select * from finish();
rollback;
