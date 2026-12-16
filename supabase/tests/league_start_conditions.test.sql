-- S132: a PLANNED league starts only when its start date is reached and it has at least 4 teams and a match
-- (migration 20261216100000). Covers the predicate and its grants, the cron, the match trigger (as postgres and as
-- the owner), the one-off repair (the same DO block as the migration) and the start date guard per role.
-- Fixed ids: user O (owner) ...0001, A (admin) ...0002, V (viewer) ...0003; league ids 1321000X-...-00000000000X
-- with X one hex digit per league (see the comments); teams 13220000-0000-0000-0000-0000000000<league><n>,
-- matches 13230000-0000-0000-0000-0000000000<league><n>. Everything rolls back.
begin;
create extension if not exists pgtap with schema extensions;
select plan(29);

insert into auth.users (id, email, email_confirmed_at) values
  ('13200000-0000-0000-0000-000000000001', 's132-owner@test.io', now()),
  ('13200000-0000-0000-0000-000000000002', 's132-admin@test.io', now()),
  ('13200000-0000-0000-0000-000000000003', 's132-viewer@test.io', now());

--
-- 0. catalogue: grants, volatility, security definer, guard trigger
--
select ok(not has_function_privilege('anon', 'public.league_start_conditions_met(uuid)', 'execute'),
  'anon cannot execute league_start_conditions_met');
select ok(not exists (
    select 1 from pg_proc p, aclexplode(p.proacl) a
    where p.oid = 'public.league_start_conditions_met(uuid)'::regprocedure and a.grantee = 0 and a.privilege_type = 'EXECUTE'),
  'PUBLIC has no EXECUTE on league_start_conditions_met');
select ok(has_function_privilege('authenticated', 'public.league_start_conditions_met(uuid)', 'execute'),
  'authenticated can execute it (the match trigger runs as the writer)');
select ok((select not prosecdef and provolatile = 's' from pg_proc where oid = 'public.league_start_conditions_met(uuid)'::regprocedure),
  'league_start_conditions_met is security invoker (RLS applies) and stable');
select ok(exists (select 1 from pg_trigger where tgname = 'leagues_guard_start_date' and tgrelid = 'public.leagues'::regclass),
  'start date guard trigger exists on leagues');

--
-- 1. setup as postgres (migration context). Leagues with a past start date unless noted.
--
-- a: 0 teams. b: 3 teams + 1 match. c: 4 teams, no match. d: future start, 4 teams + match (moved to the past later).
-- f: future start, 4 teams + match. e: past start, 4 teams, the owner adds the match.
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by) values
  ('13210000-0000-0000-0000-00000000000a', 'S132 a', '2026', '13200000-0000-0000-0000-000000000001', (current_date - 10)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-00000000000b', 'S132 b', '2026', '13200000-0000-0000-0000-000000000001', (current_date - 10)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-00000000000c', 'S132 c', '2026', '13200000-0000-0000-0000-000000000001', (current_date - 10)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-00000000000d', 'S132 d', '2026', '13200000-0000-0000-0000-000000000001', (current_date + 7)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-00000000000e', 'S132 e', '2026', '13200000-0000-0000-0000-000000000001', (current_date - 1)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-00000000000f', 'S132 f', '2026', '13200000-0000-0000-0000-000000000001', (current_date + 7)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001');

insert into public.teams (id, league_id, name) values
  ('13220000-0000-0000-0000-0000000000b1', '13210000-0000-0000-0000-00000000000b', 'B1'),
  ('13220000-0000-0000-0000-0000000000b2', '13210000-0000-0000-0000-00000000000b', 'B2'),
  ('13220000-0000-0000-0000-0000000000b3', '13210000-0000-0000-0000-00000000000b', 'B3'),
  ('13220000-0000-0000-0000-0000000000c1', '13210000-0000-0000-0000-00000000000c', 'C1'),
  ('13220000-0000-0000-0000-0000000000c2', '13210000-0000-0000-0000-00000000000c', 'C2'),
  ('13220000-0000-0000-0000-0000000000c3', '13210000-0000-0000-0000-00000000000c', 'C3'),
  ('13220000-0000-0000-0000-0000000000c4', '13210000-0000-0000-0000-00000000000c', 'C4'),
  ('13220000-0000-0000-0000-0000000000d1', '13210000-0000-0000-0000-00000000000d', 'D1'),
  ('13220000-0000-0000-0000-0000000000d2', '13210000-0000-0000-0000-00000000000d', 'D2'),
  ('13220000-0000-0000-0000-0000000000d3', '13210000-0000-0000-0000-00000000000d', 'D3'),
  ('13220000-0000-0000-0000-0000000000d4', '13210000-0000-0000-0000-00000000000d', 'D4'),
  ('13220000-0000-0000-0000-0000000000e1', '13210000-0000-0000-0000-00000000000e', 'E1'),
  ('13220000-0000-0000-0000-0000000000e2', '13210000-0000-0000-0000-00000000000e', 'E2'),
  ('13220000-0000-0000-0000-0000000000e3', '13210000-0000-0000-0000-00000000000e', 'E3'),
  ('13220000-0000-0000-0000-0000000000e4', '13210000-0000-0000-0000-00000000000e', 'E4'),
  ('13220000-0000-0000-0000-0000000000f1', '13210000-0000-0000-0000-00000000000f', 'F1'),
  ('13220000-0000-0000-0000-0000000000f2', '13210000-0000-0000-0000-00000000000f', 'F2'),
  ('13220000-0000-0000-0000-0000000000f3', '13210000-0000-0000-0000-00000000000f', 'F3'),
  ('13220000-0000-0000-0000-0000000000f4', '13210000-0000-0000-0000-00000000000f', 'F4');

-- b: 3 teams and a match: the trigger does not start it (not 4 teams)
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('13230000-0000-0000-0000-0000000000b1', '13210000-0000-0000-0000-00000000000b', '13220000-0000-0000-0000-0000000000b1', '13220000-0000-0000-0000-0000000000b2', now());
-- d and f: future start date, 4 teams and a match: the trigger does not start them (date not reached)
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('13230000-0000-0000-0000-0000000000d1', '13210000-0000-0000-0000-00000000000d', '13220000-0000-0000-0000-0000000000d1', '13220000-0000-0000-0000-0000000000d2', now()),
  ('13230000-0000-0000-0000-0000000000f1', '13210000-0000-0000-0000-00000000000f', '13220000-0000-0000-0000-0000000000f1', '13220000-0000-0000-0000-0000000000f2', now());

select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000b'), 'PLANNED',
  'a league with 3 teams and a match stays PLANNED (match write)');
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000d'), 'PLANNED',
  'future start date with 4 teams and a match stays PLANNED (match write)');

-- d: the date is reached (moved to the past; a PLANNED league's start date is editable)
update public.leagues set start_date = (current_date - 1)::timestamptz where id = '13210000-0000-0000-0000-00000000000d';

select public.transition_planned_leagues_to_started();

select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000a'), 'PLANNED',
  'cron: 0 teams does not start a league with a past start date');
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000b'), 'PLANNED',
  'cron: 3 teams and a match do not start a league');
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000c'), 'PLANNED',
  'cron: 4 teams and no match do not start a league');
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000d'), 'STARTED',
  'cron: 4 teams and a match with the date reached start the league');
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000f'), 'PLANNED',
  'cron: a future start date keeps the league PLANNED');

-- e: past start date, 4 teams, no match yet. The owner (authenticated) adds the match: same transaction starts it
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('13230000-0000-0000-0000-0000000000e1', '13210000-0000-0000-0000-00000000000e', '13220000-0000-0000-0000-0000000000e1', '13220000-0000-0000-0000-0000000000e2', now());
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000e'), 'STARTED',
  'the trigger starts a league with a past start date once it has 4 teams and a match (as postgres)');

--
-- 2. match trigger as the owner (authenticated): the predicate's grant and the RLS insert path
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"13200000-0000-0000-0000-000000000001","role":"authenticated"}', true);
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('13230000-0000-0000-0000-0000000000e2', '13210000-0000-0000-0000-00000000000e', '13220000-0000-0000-0000-0000000000e3', '13220000-0000-0000-0000-0000000000e4', now());
reset role;
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000e'), 'STARTED',
  'owner match insert keeps the league STARTED through the trigger (authenticated may call the predicate)');

--
-- 3. repair: the same DO block as the migration. Bad states are built with direct status updates (postgres).
--
-- g: 0 teams, STARTED, not finished -> PLANNED
-- h: 3 teams, one FINISHED match (finished match with a scheduled one left) -> STARTED stays
-- i: 0 teams, STARTED, archived by the owner -> stays
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by) values
  ('13210000-0000-0000-0000-000000000001', 'S132 g', '2026', '13200000-0000-0000-0000-000000000001', (current_date - 10)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-000000000002', 'S132 h', '2026', '13200000-0000-0000-0000-000000000001', (current_date - 10)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-000000000003', 'S132 i', '2026', '13200000-0000-0000-0000-000000000001', (current_date - 10)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001');
insert into public.teams (id, league_id, name) values
  ('13220000-0000-0000-0000-000000000021', '13210000-0000-0000-0000-000000000002', 'H1'),
  ('13220000-0000-0000-0000-000000000022', '13210000-0000-0000-0000-000000000002', 'H2'),
  ('13220000-0000-0000-0000-000000000023', '13210000-0000-0000-0000-000000000002', 'H3');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('13230000-0000-0000-0000-000000000021', '13210000-0000-0000-0000-000000000002', '13220000-0000-0000-0000-000000000021', '13220000-0000-0000-0000-000000000022', now()),
  ('13230000-0000-0000-0000-000000000022', '13210000-0000-0000-0000-000000000002', '13220000-0000-0000-0000-000000000022', '13220000-0000-0000-0000-000000000023', now());
update public.matches set status = 'FINISHED', home_score = 3, away_score = 0 where id = '13230000-0000-0000-0000-000000000021';
-- the trigger already made h STARTED (finished match); g and i are forced into the bad state
update public.leagues set status = 'STARTED' where id in ('13210000-0000-0000-0000-000000000001', '13210000-0000-0000-0000-000000000003');

-- i: archived by the owner (archiving is owner only, leagues_guard_owner_fields)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"13200000-0000-0000-0000-000000000001","role":"authenticated"}', true);
update public.leagues set archived_at = now() where id = '13210000-0000-0000-0000-000000000003';
reset role;

-- repair (copied from the migration, the same statements)
do $$
declare
  v_ids uuid[];
  v_count integer;
begin
  select coalesce(array_agg(l.id order by l.id), '{}'::uuid[])
  into v_ids
  from public.leagues l
  where l.status = 'STARTED'
    and l.archived_at is null
    and l.finished_at is null
    and not exists (select 1 from public.matches m where m.league_id = l.id and m.status = 'FINISHED')
    and not public.league_start_conditions_met(l.id);

  update public.leagues l
  set status = 'PLANNED', updated_at = now()
  where l.status = 'STARTED'
    and l.archived_at is null
    and l.finished_at is null
    and not exists (select 1 from public.matches m where m.league_id = l.id and m.status = 'FINISHED')
    and not public.league_start_conditions_met(l.id);
  get diagnostics v_count = row_count;

  raise notice 'S132 repair: % started league(s) set back to PLANNED, ids: %', v_count, v_ids;
end;
$$;

select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-000000000001'), 'PLANNED',
  'repair: a STARTED league with no teams goes back to PLANNED');
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-000000000002'), 'STARTED',
  'repair: a STARTED league with a FINISHED match stays STARTED, even with 3 teams');
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-000000000003'), 'STARTED',
  'repair: an archived STARTED league is not touched');
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000d'), 'STARTED',
  'repair: a STARTED league that meets the conditions stays STARTED');
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-00000000000e'), 'STARTED',
  'repair: the STARTED league of the owner match stays STARTED');

--
-- 4. start date guard (league_start_date_locked, 42501) and RLS per role
--
-- memberships for the admin (league 7) and the viewer (league 8)
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by) values
  ('13210000-0000-0000-0000-000000000004', 'S132 j', '2026', '13200000-0000-0000-0000-000000000001', (current_date + 30)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-000000000005', 'S132 k', '2026', '13200000-0000-0000-0000-000000000001', (current_date - 10)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-000000000006', 'S132 l', '2026', '13200000-0000-0000-0000-000000000001', (current_date - 10)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-000000000007', 'S132 m', '2026', '13200000-0000-0000-0000-000000000001', (current_date + 30)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001'),
  ('13210000-0000-0000-0000-000000000008', 'S132 n', '2026', '13200000-0000-0000-0000-000000000001', (current_date + 30)::timestamptz, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001');
insert into public.league_members (league_id, user_id, role) values
  ('13210000-0000-0000-0000-000000000007', '13200000-0000-0000-0000-000000000002', 'admin'),
  ('13210000-0000-0000-0000-000000000008', '13200000-0000-0000-0000-000000000003', 'viewer');

-- j: PLANNED, the owner changes the start date (allowed)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"13200000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ update public.leagues set start_date = (current_date + 40)::timestamptz where id = '13210000-0000-0000-0000-000000000004' $$,
  'owner may change start_date while PLANNED');
reset role;
select is((select start_date::date from public.leagues where id = '13210000-0000-0000-0000-000000000004'), current_date + 40,
  'owner start date change is stored while PLANNED');

-- m: PLANNED, the admin changes the start date (allowed)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"13200000-0000-0000-0000-000000000002","role":"authenticated"}', true);
update public.leagues set start_date = (current_date + 41)::timestamptz where id = '13210000-0000-0000-0000-000000000007';
reset role;
select is((select start_date::date from public.leagues where id = '13210000-0000-0000-0000-000000000007'), current_date + 41,
  'admin may change start_date while PLANNED');

-- n: PLANNED, the viewer changes the start date: RLS refuses (no row updated, no error)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"13200000-0000-0000-0000-000000000003","role":"authenticated"}', true);
update public.leagues set start_date = (current_date + 42)::timestamptz where id = '13210000-0000-0000-0000-000000000008';
reset role;
select is((select start_date::date from public.leagues where id = '13210000-0000-0000-0000-000000000008'), current_date + 30,
  'viewer start date change is refused (RLS, value unchanged)');

-- one UPDATE that sets status and start_date together on a PLANNED league: refused (the guard needs PLANNED after too)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"13200000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ update public.leagues set status = 'STARTED', start_date = (current_date + 45)::timestamptz where id = '13210000-0000-0000-0000-000000000007' $$,
  '42501', 'league_start_date_locked', 'a single update that changes status and start_date together is refused');
reset role;

-- k: STARTED, the owner changes the start date: refused by the guard
update public.leagues set status = 'STARTED' where id = '13210000-0000-0000-0000-000000000005';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"13200000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ update public.leagues set start_date = (current_date + 50)::timestamptz where id = '13210000-0000-0000-0000-000000000005' $$,
  '42501', 'league_start_date_locked', 'owner start date change is refused once STARTED');
reset role;

-- l: FINISHED through its matches (3 teams, both matches finished), the owner changes the start date: refused
insert into public.teams (id, league_id, name) values
  ('13220000-0000-0000-0000-000000000061', '13210000-0000-0000-0000-000000000006', 'L1'),
  ('13220000-0000-0000-0000-000000000062', '13210000-0000-0000-0000-000000000006', 'L2'),
  ('13220000-0000-0000-0000-000000000063', '13210000-0000-0000-0000-000000000006', 'L3');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('13230000-0000-0000-0000-000000000061', '13210000-0000-0000-0000-000000000006', '13220000-0000-0000-0000-000000000061', '13220000-0000-0000-0000-000000000062', now()),
  ('13230000-0000-0000-0000-000000000062', '13210000-0000-0000-0000-000000000006', '13220000-0000-0000-0000-000000000062', '13220000-0000-0000-0000-000000000063', now());
update public.matches set status = 'FINISHED', home_score = 3, away_score = 0 where id = '13230000-0000-0000-0000-000000000061';
update public.matches set status = 'FINISHED', home_score = 3, away_score = 1 where id = '13230000-0000-0000-0000-000000000062';
select is((select status::text from public.leagues where id = '13210000-0000-0000-0000-000000000006'), 'FINISHED',
  'league l is FINISHED through its matches');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"13200000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ update public.leagues set start_date = (current_date + 50)::timestamptz where id = '13210000-0000-0000-0000-000000000006' $$,
  '42501', 'league_start_date_locked', 'owner start date change is refused once FINISHED');
reset role;

-- p: private league with 4 teams and a match. A signed-in non-member sees no teams, so the invoker predicate is false
insert into auth.users (id, email, email_confirmed_at) values
  ('13200000-0000-0000-0000-000000000004', 's132-stranger@test.io', now());
insert into public.leagues (id, name, season_name, user_id, start_date, is_public, created_by, updated_by) values
  ('13210000-0000-0000-0000-000000000009', 'S132 p', '2026', '13200000-0000-0000-0000-000000000001', (current_date - 10)::timestamptz, false, '13200000-0000-0000-0000-000000000001', '13200000-0000-0000-0000-000000000001');
insert into public.teams (id, league_id, name) values
  ('13220000-0000-0000-0000-000000000091', '13210000-0000-0000-0000-000000000009', 'P1'),
  ('13220000-0000-0000-0000-000000000092', '13210000-0000-0000-0000-000000000009', 'P2'),
  ('13220000-0000-0000-0000-000000000093', '13210000-0000-0000-0000-000000000009', 'P3'),
  ('13220000-0000-0000-0000-000000000094', '13210000-0000-0000-0000-000000000009', 'P4');
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('13230000-0000-0000-0000-000000000091', '13210000-0000-0000-0000-000000000009', '13220000-0000-0000-0000-000000000091', '13220000-0000-0000-0000-000000000092', now());
select is(public.league_start_conditions_met('13210000-0000-0000-0000-000000000009'), true,
  'the predicate is true for a private league with 4 teams and a match (postgres)');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"13200000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is(public.league_start_conditions_met('13210000-0000-0000-0000-000000000009'), false,
  'a signed-in non-member gets false for a private league (invoker: teams hidden by RLS)');
reset role;

select * from finish();
rollback;
