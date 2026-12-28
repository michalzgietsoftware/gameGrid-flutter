-- RLS on matches: visibility follows the league, only the owner writes, teams must belong to the match league.
begin;
create extension if not exists pgtap with schema extensions;
select plan(9);

insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'other@test.io');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('11111111-1111-1111-1111-111111111111', 'Private', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false),
  ('22222222-2222-2222-2222-222222222222', 'Public', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', true);
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'P1'),
  ('a1111111-1111-1111-1111-222222222222', '11111111-1111-1111-1111-111111111111', 'P2'),
  ('a2222222-2222-2222-2222-111111111111', '22222222-2222-2222-2222-222222222222', 'U1'),
  ('a2222222-2222-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'U2');

select lives_ok($$ insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('c1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-222222222222', now() + interval '31 days'),
  ('c2222222-2222-2222-2222-222222222222', '22222222-2222-2222-2222-222222222222', 'a2222222-2222-2222-2222-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '31 days') $$,
  'owner can create matches in own leagues');
select throws_ok($$ insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values
  ('11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-111111111111', now()) $$,
  '42501', null, 'a match cannot reference a team of another league');
select throws_ok($$ insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values
  ('11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', now()) $$,
  '23514', null, 'a team cannot play itself');
select throws_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":10},{"home":25,"away":10},{"home":24,"away":10}]}'
  where id = 'c1111111-1111-1111-1111-111111111111' $$, 'P0001', null, 'invalid set_scores are rejected by the validation trigger');

select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select count(*)::int from public.matches), 1, 'other user sees only matches of public leagues');
select is_empty($$ update public.matches set home_score = 3 where id = 'c2222222-2222-2222-2222-222222222222' returning 1 $$, 'other user cannot update matches');
select is_empty($$ delete from public.matches where id = 'c2222222-2222-2222-2222-222222222222' returning 1 $$, 'other user cannot delete matches');

set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select is((select count(*)::int from public.matches), 1, 'anon sees only matches of public leagues');
select throws_ok($$ insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values
  ('22222222-2222-2222-2222-222222222222', 'a2222222-2222-2222-2222-111111111111', 'a2222222-2222-2222-2222-222222222222', now()) $$,
  '42501', null, 'anon cannot insert matches');

select * from finish();
rollback;
