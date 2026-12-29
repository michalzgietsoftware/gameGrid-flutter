-- generate_league_schedule RPC: 6 teams round robin = 30 matches, atomic replace, owner only.
begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'other@test.io');
-- account roles (S137): granted by the owner, never by the app; the fixture creates leagues or teams as authenticated
insert into public.user_capabilities (user_id, capability, source) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'organizer', 'granted');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by) values
  ('11111111-1111-1111-1111-111111111111', 'L', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001');
insert into public.teams (id, league_id, name)
  select ('a000000' || i || '-0000-0000-0000-000000000000')::uuid, '11111111-1111-1111-1111-111111111111', 'T' || i from generate_series(1, 6) i;

create temp table sched as
  select jsonb_agg(jsonb_build_object(
    'league_id', '11111111-1111-1111-1111-111111111111',
    'home_team_id', ('a000000' || h || '-0000-0000-0000-000000000000'),
    'away_team_id', ('a000000' || a || '-0000-0000-0000-000000000000'),
    'scheduled_at', (now() + interval '31 days' + (h * 7 + a) * interval '1 day'))) as m
  from generate_series(1, 6) h, generate_series(1, 6) a where h <> a;
grant select on sched to authenticated;

select is((select matches_created from public.generate_league_schedule('11111111-1111-1111-1111-111111111111', (select m from sched))), 30, '6 teams generate 30 matches (home and away)');
select is((select count(*)::int from public.matches where league_id = '11111111-1111-1111-1111-111111111111'), 30, '30 matches stored');
select is((select matches_created from public.generate_league_schedule('11111111-1111-1111-1111-111111111111', (select m from sched))), 30, 'regenerating replaces, not appends');
select is((select count(*)::int from public.matches), 30, 'still 30 matches after regeneration');
select is((select success from public.generate_league_schedule('11111111-1111-1111-1111-111111111111',
  '[{"home_team_id":"a0000001-0000-0000-0000-000000000000","away_team_id":"a0000001-0000-0000-0000-000000000000","scheduled_at":"2026-01-01T18:00:00Z"}]')), false, 'invalid payload returns success=false');
select is((select count(*)::int from public.matches), 30, 'failed generation rolled back (old schedule intact)');

select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select * from public.generate_league_schedule('11111111-1111-1111-1111-111111111111', (select m from sched)) $$, '42501', 'not_league_admin', 'non-owner cannot generate a schedule (raised, S56)');

select * from finish();
rollback;
