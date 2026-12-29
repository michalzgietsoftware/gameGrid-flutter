-- league_standings view: volleyball points, set balance, and RLS of the caller.
begin;
create extension if not exists pgtap with schema extensions;
select plan(8);

insert into auth.users (id, email) values ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@test.io');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('11111111-1111-1111-1111-111111111111', 'Private', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false),
  ('22222222-2222-2222-2222-222222222222', 'Public', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', true);
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'A'),
  ('a1111111-1111-1111-1111-222222222222', '11111111-1111-1111-1111-111111111111', 'B'),
  ('a1111111-1111-1111-1111-333333333333', '11111111-1111-1111-1111-111111111111', 'C'),
  ('a2222222-2222-2222-2222-111111111111', '22222222-2222-2222-2222-222222222222', 'U1');
-- A beats B 3:0, C beats A 3:2, B-C still scheduled.
-- S124: a client inserts matches only as SCHEDULED without scores; the two results are entered by update.
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score) values
  ('11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-222222222222', now(), 'SCHEDULED', null, null),
  ('11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-333333333333', 'a1111111-1111-1111-1111-111111111111', now(), 'SCHEDULED', null, null),
  ('11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-222222222222', 'a1111111-1111-1111-1111-333333333333', now(), 'SCHEDULED', null, null);
update public.matches set status = 'FINISHED', home_score = 3, away_score = 0
  where home_team_id = 'a1111111-1111-1111-1111-111111111111' and away_team_id = 'a1111111-1111-1111-1111-222222222222';
update public.matches set status = 'FINISHED', home_score = 3, away_score = 2
  where home_team_id = 'a1111111-1111-1111-1111-333333333333' and away_team_id = 'a1111111-1111-1111-1111-111111111111';

select results_eq($$ select team_id::text, matches_played::int, wins::int, losses::int, points::int, sets_won::int, sets_lost::int
  from public.league_standings where team_id = 'a1111111-1111-1111-1111-111111111111' $$,
  $$ values ('a1111111-1111-1111-1111-111111111111', 2, 1, 1, 4, 5, 3) $$, 'A: 3-0 win (3 pts) + 2-3 loss (1 pt)');
select results_eq($$ select coalesce(points, 0)::int, matches_played::int from public.league_standings where team_id = 'a1111111-1111-1111-1111-222222222222' $$,
  $$ values (0, 1) $$, 'B: 0-3 loss = 0 pts (view yields NULL, not 0, for a team without points), scheduled match not counted as played');
select results_eq($$ select points::int, sets_won::int, sets_lost::int from public.league_standings where team_id = 'a1111111-1111-1111-1111-333333333333' $$,
  $$ values (2, 3, 2) $$, 'C: 3-2 win = 2 pts');
select is((select count(*)::int from public.league_standings), 4, 'owner sees standings of all own teams');

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select is((select count(*)::int from public.league_standings), 1, 'anon sees standings of public leagues only (view runs with caller RLS)');
select is((select count(*)::int from public.league_standings where league_id = '11111111-1111-1111-1111-111111111111'), 0, 'anon does not see private league standings');

reset role;
select is((select reloptions::text from pg_class where oid = 'public.league_standings'::regclass), '{security_invoker=true}', 'view is security_invoker');
select is((select relrowsecurity from pg_class where oid = 'public.matches'::regclass), true, 'rls enabled on matches');

select * from finish();
rollback;
