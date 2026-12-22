-- S124: finished matches are guarded against delete, team and league changes and inserts with a result.
-- Triggers (migration 20261214190000_finished_match_guards.sql), for current_user authenticated or anon only:
--   guard_finished_match_delete  BEFORE DELETE: a FINISHED match cannot be deleted (P0001 finished_match_protected),
--                                except in a cascade from a deleted league (the league row is gone)
--   guard_match_identity         BEFORE UPDATE: league_id never changes (42501 match_league_immutable);
--                                teams of a FINISHED match cannot change (P0001 finished_match_teams_locked)
--   guard_match_insert           BEFORE INSERT: only SCHEDULED matches without scores (P0001 match_insert_not_scheduled)
-- Actors: anon, stranger, viewer, admin, owner, referee (match_referees row on the referee match only).
-- The matrix cells run as the real database role with request.jwt.claims (pg_temp.attempt); writes are rolled back per cell.
-- The BEFORE triggers run before the RLS check, so a refused insert with a result gives P0001 for every actor.
begin;
create extension if not exists pgtap with schema extensions;
select plan(66);

-- one attempt as a database role; writes never persist. Returns rows:N, ok:<value> or error:<SQLSTATE>.
create function pg_temp.attempt(p_mode text, p_role text, p_uid text, p_sql text)
returns text
language plpgsql
as $$
declare
  v text := null;
  v_n bigint;
begin
  perform set_config('request.jwt.claims',
    case when p_uid is null then json_build_object('role', p_role)::text
         else json_build_object('sub', p_uid, 'role', p_role)::text end, true);
  execute format('set local role %I', p_role);
  begin
    execute p_sql;
    get diagnostics v_n = row_count;
    v := 'rows:' || v_n;
    raise exception 'matrix rollback' using errcode = 'P0001';
  exception
    when sqlstate 'P0001' then
      if v is null then
        v := 'error:P0001';
      end if;
    when others then
      v := 'error:' || sqlstate;
  end;
  execute 'reset role';
  return v;
end;
$$;

-- users: O owns L and LD and LS; A admin of L; V viewer of L; S stranger; R referee of M_REF; P owns LP (profile deletion)
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'fmg-owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'fmg-admin@test.io'),
  ('cccccccc-0000-0000-0000-000000000003', 'fmg-viewer@test.io'),
  ('dddddddd-0000-0000-0000-000000000004', 'fmg-stranger@test.io'),
  ('eeeeeeee-0000-0000-0000-000000000005', 'fmg-referee@test.io'),
  ('ffffffff-0000-0000-0000-000000000006', 'fmg-profile@test.io');

-- private leagues (anon sees none of them)
insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('11111111-1111-1111-1111-111111111111', 'L', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('33333333-3333-3333-3333-333333333333', 'LD', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('55555555-5555-5555-5555-555555555555', 'LS', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('22222222-2222-2222-2222-222222222222', 'LP', '2026', 'ffffffff-0000-0000-0000-000000000006', now() + interval '30 days', 'ffffffff-0000-0000-0000-000000000006', 'ffffffff-0000-0000-0000-000000000006', false, 'PLANNED');
insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'viewer');
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'T1'),
  ('a2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'T2'),
  ('a3333333-3333-3333-3333-333333333333', '11111111-1111-1111-1111-111111111111', 'T3'),
  ('a4444444-4444-4444-4444-444444444444', '11111111-1111-1111-1111-111111111111', 'T4'),
  ('a7777777-7777-7777-7777-777777777777', '33333333-3333-3333-3333-333333333333', 'D1'),
  ('a8888888-8888-8888-8888-888888888888', '33333333-3333-3333-3333-333333333333', 'D2'),
  ('a9999999-9999-9999-9999-999999999999', '55555555-5555-5555-5555-555555555555', 'S1'),
  ('a0000000-0000-0000-0000-000000000001', '55555555-5555-5555-5555-555555555555', 'S2'),
  ('a0000000-0000-0000-0000-000000000002', '55555555-5555-5555-5555-555555555555', 'S3'),
  ('a5555555-5555-5555-5555-555555555555', '22222222-2222-2222-2222-222222222222', 'P1'),
  ('a6666666-6666-6666-6666-666666666666', '22222222-2222-2222-2222-222222222222', 'P2');

-- M_FIN: FINISHED in L (T1 3:0 T2); M_SCH: SCHEDULED (T3 v T4); M_SW: SCHEDULED (T1 v T3); M_REF: SCHEDULED (T1 v T4), referee R
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score, set_scores) values
  ('e1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '2 days', 'FINISHED', 3, 0, '{"sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}]}'),
  ('e2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'a3333333-3333-3333-3333-333333333333', 'a4444444-4444-4444-4444-444444444444', now() + interval '3 days', 'SCHEDULED', null, null, null),
  ('e3333333-3333-3333-3333-333333333333', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a3333333-3333-3333-3333-333333333333', now() + interval '4 days', 'SCHEDULED', null, null, null),
  ('e5555555-5555-5555-5555-555555555555', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a4444444-4444-4444-4444-444444444444', now() + interval '5 days', 'SCHEDULED', null, null, null);
insert into public.match_referees (match_id, referee_user_id, source, status)
  values ('e5555555-5555-5555-5555-555555555555', 'eeeeeeee-0000-0000-0000-000000000005', 'owner', 'confirmed');

-- LD: a FINISHED match (cascade by the league delete). LP: a FINISHED match of a profile that gets deleted.
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score) values
  ('e7777777-7777-7777-7777-777777777777', '33333333-3333-3333-3333-333333333333', 'a7777777-7777-7777-7777-777777777777', 'a8888888-8888-8888-8888-888888888888', now() + interval '2 days', 'FINISHED', 3, 1),
  ('e8888888-8888-8888-8888-888888888888', '22222222-2222-2222-2222-222222222222', 'a5555555-5555-5555-5555-555555555555', 'a6666666-6666-6666-6666-666666666666', now() + interval '2 days', 'FINISHED', 3, 2);
-- LS: a FINISHED match that a schedule generation must keep
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score) values
  ('e9999999-9999-9999-9999-999999999999', '55555555-5555-5555-5555-555555555555', 'a9999999-9999-9999-9999-999999999999', 'a0000000-0000-0000-0000-000000000001', now() + interval '2 days', 'FINISHED', 2, 1);

-- fixtures: four matches in L, and the matrix starts from them
select is((select count(*)::int from public.matches where league_id = '11111111-1111-1111-1111-111111111111'), 4,
  'fixtures: four matches in L before the matrix');

-- matrix: 8 operations x 6 actors (anon, stranger, viewer, admin, owner, referee)
create temp table actors (ord int, label text, uid text, dbrole text);
insert into actors values
  (1, 'anon',     null,                                   'anon'),
  (2, 'stranger', 'dddddddd-0000-0000-0000-000000000004', 'authenticated'),
  (3, 'viewer',   'cccccccc-0000-0000-0000-000000000003', 'authenticated'),
  (4, 'admin',    'bbbbbbbb-0000-0000-0000-000000000002', 'authenticated'),
  (5, 'owner',    'aaaaaaaa-0000-0000-0000-000000000001', 'authenticated'),
  (6, 'referee',  'eeeeeeee-0000-0000-0000-000000000005', 'authenticated');

create temp table ops (id serial, op text, mode text, sql text, exp text[]);
insert into ops (op, mode, sql, exp) values
('delete FINISHED M_FIN', 'dml',
  $q$delete from public.matches where id = 'e1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:P0001', 'error:P0001', 'rows:0']),
('delete SCHEDULED M_SCH', 'dml',
  $q$delete from public.matches where id = 'e2222222-2222-2222-2222-222222222222'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
('swap teams of FINISHED M_FIN', 'dml',
  $q$update public.matches set home_team_id = away_team_id, away_team_id = home_team_id where id = 'e1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:P0001', 'error:P0001', 'rows:0']),
('swap teams of SCHEDULED M_SW', 'dml',
  $q$update public.matches set home_team_id = away_team_id, away_team_id = home_team_id where id = 'e3333333-3333-3333-3333-333333333333'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
('move SCHEDULED M_SCH to league LD', 'dml',
  $q$update public.matches set league_id = '33333333-3333-3333-3333-333333333333' where id = 'e2222222-2222-2222-2222-222222222222'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:42501', 'error:42501', 'rows:0']),
('insert FINISHED match with a result', 'dml',
  $q$insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score) values ('e6666666-6666-6666-6666-666666666666', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '6 days', 'FINISHED', 3, 0)$q$,
  array['error:P0001', 'error:P0001', 'error:P0001', 'error:P0001', 'error:P0001', 'error:P0001']),
('insert SCHEDULED match with a score', 'dml',
  $q$insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score) values ('e6666666-6666-6666-6666-666666666667', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '6 days', 'SCHEDULED', 1, 0)$q$,
  array['error:P0001', 'error:P0001', 'error:P0001', 'error:P0001', 'error:P0001', 'error:P0001']),
('insert SCHEDULED match without a result (own teams)', 'dml',
  $q$insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values ('e6666666-6666-6666-6666-666666666668', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '6 days')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'rows:1', 'rows:1', 'error:42501']);

-- each cell: actual result of the actor against the expected one (the refusal comes from the guard, not from RLS)
create function pg_temp.matrix_cells()
returns setof text
language plpgsql
as $$
declare
  r record;
begin
  for r in
    select o.id, o.op, a.label, o.exp[a.ord] as expected,
           pg_temp.attempt(o.mode, a.dbrole, a.uid, o.sql) as actual
    from ops o cross join actors a
    order by o.id, a.ord
  loop
    return next ok(r.actual = r.expected, format('matrix: %s, %s: expected %s, got %s', r.op, r.label, r.expected, r.actual));
  end loop;
end;
$$;
select * from pg_temp.matrix_cells();

-- no state left behind by the refused and allowed cells: the four matches and the FINISHED result are unchanged
reset role;
select is((select count(*)::int from public.matches where league_id = '11111111-1111-1111-1111-111111111111'), 4,
  'no state left behind: the four matches of L are still there');
select ok(
  (select status = 'FINISHED' and home_team_id = 'a1111111-1111-1111-1111-111111111111' and away_team_id = 'a2222222-2222-2222-2222-222222222222'
          and home_score = 3 and away_score = 0
   from public.matches where id = 'e1111111-1111-1111-1111-111111111111')
  and (select home_team_id = 'a3333333-3333-3333-3333-333333333333' and away_team_id = 'a4444444-4444-4444-4444-444444444444'
       from public.matches where id = 'e2222222-2222-2222-2222-222222222222'),
  'no state left behind: M_FIN keeps its teams and result, M_SCH keeps its teams');

-- structure of the guards
select has_trigger('matches', 'trigger_guard_finished_match_delete', 'matches has the FINISHED delete guard');
select has_trigger('matches', 'trigger_guard_match_identity', 'matches has the team and league guard');
select has_trigger('matches', 'trigger_guard_match_insert', 'matches has the insert guard');
select ok(
  not has_function_privilege('anon', 'public.guard_finished_match_delete()', 'execute')
  and not has_function_privilege('authenticated', 'public.guard_finished_match_delete()', 'execute')
  and not has_function_privilege('anon', 'public.guard_match_identity()', 'execute')
  and not has_function_privilege('authenticated', 'public.guard_match_identity()', 'execute')
  and not has_function_privilege('anon', 'public.guard_match_insert()', 'execute')
  and not has_function_privilege('authenticated', 'public.guard_match_insert()', 'execute'),
  'the guard functions are not executable by clients');

-- owner: the correction RPC still works on the FINISHED match, and keeps the teams
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select public.correct_match_result('e1111111-1111-1111-1111-111111111111', 3::smallint, 1::smallint,
  '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":25,"away":22}]}'::jsonb, 'score typo') $$,
  'owner: the correction RPC still corrects the FINISHED match');
select throws_ok($$ update public.matches set home_team_id = away_team_id, away_team_id = home_team_id where id = 'e1111111-1111-1111-1111-111111111111' $$,
  'P0001', 'finished_match_teams_locked', 'owner: swapping the teams of the corrected FINISHED match is refused with the code');
select throws_ok($$ update public.matches set league_id = '33333333-3333-3333-3333-333333333333' where id = 'e2222222-2222-2222-2222-222222222222' $$,
  '42501', 'match_league_immutable', 'owner: a match cannot change its league');
select throws_ok($$ insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score)
  values ('11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '6 days', 'FINISHED', 3, 0) $$,
  'P0001', 'match_insert_not_scheduled', 'owner: a match cannot be inserted with a result');

-- owner: schedule generation in LS (a FINISHED match present) works and keeps the FINISHED match
select is((select matches_created from public.generate_league_schedule('55555555-5555-5555-5555-555555555555',
  '[{"home_team_id":"a9999999-9999-9999-9999-999999999999","away_team_id":"a0000000-0000-0000-0000-000000000002","scheduled_at":"2030-01-01T10:00:00Z"},{"home_team_id":"a0000000-0000-0000-0000-000000000002","away_team_id":"a0000000-0000-0000-0000-000000000001","scheduled_at":"2030-01-02T10:00:00Z"}]'::jsonb)),
  2, 'owner: generate_league_schedule inserts two SCHEDULED matches');
select ok((select success from public.generate_league_schedule('55555555-5555-5555-5555-555555555555',
  '[{"home_team_id":"a9999999-9999-9999-9999-999999999999","away_team_id":"a0000000-0000-0000-0000-000000000002","scheduled_at":"2030-01-01T10:00:00Z"}]'::jsonb)),
  'owner: regenerating the schedule succeeds');
reset role;
select is((select count(*)::int from public.matches where league_id = '55555555-5555-5555-5555-555555555555' and status = 'FINISHED'), 1,
  'schedule generation keeps the FINISHED match of LS and replaces the SCHEDULED ones');

-- league delete by the owner: the cascade removes the FINISHED match of LD
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ delete from public.leagues where id = '33333333-3333-3333-3333-333333333333' $$,
  'owner deletes a league that has a FINISHED match (cascade allowed)');
reset role;
select is((select count(*)::int from public.matches where league_id = '33333333-3333-3333-3333-333333333333'), 0,
  'the cascade removed the FINISHED match of the deleted league');

-- profile deletion (archiving path, runs as the privileged role): the league and its FINISHED match stay
select lives_ok($$ delete from auth.users where id = 'ffffffff-0000-0000-0000-000000000006' $$,
  'profile deletion of the owner of LP with a FINISHED match succeeds');
select ok(
  (select count(*) = 1 from public.matches where league_id = '22222222-2222-2222-2222-222222222222' and status = 'FINISHED')
  and (select user_id = '00000000-0000-0000-0000-000000000002'::uuid from public.leagues where id = '22222222-2222-2222-2222-222222222222'),
  'profile deletion keeps the FINISHED match and hands the league to the archive user');

select * from finish();
rollback;
