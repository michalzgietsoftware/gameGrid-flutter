-- S69: one-time result entry and owner-only correction.
-- A FINISHED result is write-once for clients (trigger guard_finished_result, P0001 result_already_submitted).
-- Only the league owner corrects it, through correct_match_result (reason required, logged as corrected).
-- Schedule columns of a FINISHED match stay editable.
-- Actors: anon, stranger, viewer, admin, owner, referee (match_referees row on M2 only).
-- Matrix cells run as the real database role with request.jwt.claims (pg_temp.attempt); writes are rolled back.
begin;
create extension if not exists pgtap with schema extensions;
select plan(90);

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
    if p_mode = 'read' then
      execute 'select count(*) from (' || p_sql || ') as q' into v_n;
      v := 'rows:' || v_n;
    else
      execute p_sql;
      get diagnostics v_n = row_count;
      v := 'rows:' || v_n;
    end if;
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

-- users: O owns L; A is admin of L; V is viewer of L; D is a stranger; R is referee of M2
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'ore-owner@test.io'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'ore-admin@test.io'),
  ('cccccccc-0000-0000-0000-000000000003', 'ore-viewer@test.io'),
  ('dddddddd-0000-0000-0000-000000000004', 'ore-stranger@test.io'),
  ('eeeeeeee-0000-0000-0000-000000000005', 'ore-referee@test.io');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('11111111-1111-1111-1111-111111111111', 'L', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED');
insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'viewer');
insert into public.teams (id, league_id, name) values
  ('a1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'T1'),
  ('a2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'T2'),
  ('a3333333-3333-3333-3333-333333333333', '11111111-1111-1111-1111-111111111111', 'T3'),
  ('a4444444-4444-4444-4444-444444444444', '11111111-1111-1111-1111-111111111111', 'T4');

-- M1: entered by the owner (first result, logged as entered); M2: referee match; M3: no result yet; M4: finished, deleted later
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('e1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', now() + interval '2 days'),
  ('e2222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'a3333333-3333-3333-3333-333333333333', 'a4444444-4444-4444-4444-444444444444', now() + interval '3 days'),
  ('e3333333-3333-3333-3333-333333333333', '11111111-1111-1111-1111-111111111111', 'a1111111-1111-1111-1111-111111111111', 'a3333333-3333-3333-3333-333333333333', now() + interval '4 days'),
  ('e4444444-4444-4444-4444-444444444444', '11111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', 'a4444444-4444-4444-4444-444444444444', now() + interval '5 days');

insert into public.match_referees (match_id, referee_user_id, source, status)
  values ('e2222222-2222-2222-2222-222222222222', 'eeeeeeee-0000-0000-0000-000000000005', 'owner', 'confirmed');

-- kind is checked by the S70 table (corrected added by S69)
select throws_ok($$ insert into public.match_result_log (match_id, league_id, kind, new_status) values
  ('e1111111-1111-1111-1111-111111111111', '11111111-1111-1111-1111-111111111111', 'bogus', 'SCHEDULED') $$,
  '23514', null, 'match_result_log refuses an unknown kind');

-- the owner enters the first result of M1 and M4 (auth.uid() set, kind entered)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}]}'::jsonb
  where id = 'e1111111-1111-1111-1111-111111111111' $$, 'owner enters the first result of M1');
select lives_ok($$ update public.matches set status = 'FINISHED', home_score = 3, away_score = 0,
  set_scores = '{"sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}]}'::jsonb
  where id = 'e4444444-4444-4444-4444-444444444444' $$, 'owner enters the first result of M4');
reset role;
select is((select count(*)::int from public.match_result_log where match_id = 'e1111111-1111-1111-1111-111111111111' and kind = 'entered'),
  1, 'the first result is logged as entered');

-- schema and grants of the new objects
select has_trigger('matches', 'trigger_guard_finished_result', 'matches has the one-time result guard trigger');
select ok((select prosecdef from pg_proc where proname = 'correct_match_result'), 'correct_match_result is security definer');
select ok((select 'search_path=""' = any(proconfig) from pg_proc where proname = 'correct_match_result'), 'correct_match_result pins an empty search_path');
select ok(not has_function_privilege('anon', 'public.correct_match_result(uuid, smallint, smallint, jsonb, text)', 'execute'), 'anon has no EXECUTE on correct_match_result');
select ok(has_function_privilege('authenticated', 'public.correct_match_result(uuid, smallint, smallint, jsonb, text)', 'execute'), 'authenticated has EXECUTE on correct_match_result');
select ok(not has_function_privilege('anon', 'public.guard_finished_result()', 'execute'), 'the guard trigger function is not executable by clients');

-- matrix: 11 operations x 6 actors (anon, stranger, viewer, admin, owner, referee)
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
('direct home_score overwrite of FINISHED M1', 'dml',
  $q$update public.matches set home_score = 1 where id = 'e1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:P0001', 'error:P0001', 'rows:0']),
('direct set_scores change of FINISHED M1', 'dml',
  $q$update public.matches set set_scores = '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":10}]}' where id = 'e1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:P0001', 'error:P0001', 'rows:0']),
('direct status change FINISHED to SCHEDULED (M1)', 'dml',
  $q$update public.matches set status = 'SCHEDULED' where id = 'e1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:P0001', 'error:P0001', 'rows:0']),
('direct bypass forged with set_config (M1)', 'dml',
  $q$with s as (select set_config('app.result_correction', 'on', true) as v) update public.matches m set away_score = 2 from s where m.id = 'e1111111-1111-1111-1111-111111111111' and s.v = 'on'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'error:P0001', 'error:P0001', 'rows:0']),
('schedule change of FINISHED M1 (not a result column)', 'dml',
  $q$update public.matches set scheduled_at = scheduled_at + interval '1 day' where id = 'e1111111-1111-1111-1111-111111111111'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
('first result entry of SCHEDULED M3', 'dml',
  $q$update public.matches set status = 'FINISHED', home_score = 3, away_score = 2, set_scores = '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":10}]}' where id = 'e3333333-3333-3333-3333-333333333333'$q$,
  array['rows:0', 'rows:0', 'rows:0', 'rows:1', 'rows:1', 'rows:0']),
('correct FINISHED M1 with a reason (RPC)', 'dml',
  $q$select public.correct_match_result('e1111111-1111-1111-1111-111111111111', 3::smallint, 2::smallint, '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":10}]}'::jsonb, 'wrong away score')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'rows:1', 'error:42501']),
('correct M1 with an empty reason (RPC)', 'dml',
  $q$select public.correct_match_result('e1111111-1111-1111-1111-111111111111', 3::smallint, 2::smallint, '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":10}]}'::jsonb, '')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:22023', 'error:42501']),
('correct M1 with a blank reason (RPC)', 'dml',
  $q$select public.correct_match_result('e1111111-1111-1111-1111-111111111111', 3::smallint, 2::smallint, '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":10}]}'::jsonb, '   ')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:22023', 'error:42501']),
('correct a SCHEDULED match M3 (RPC)', 'dml',
  $q$select public.correct_match_result('e3333333-3333-3333-3333-333333333333', 3::smallint, 0::smallint, '{"sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}]}'::jsonb, 'not finished yet')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:P0001', 'error:42501']),
('correct M1 with unchanged values (RPC)', 'dml',
  $q$select public.correct_match_result('e1111111-1111-1111-1111-111111111111', 3::smallint, 0::smallint, '{"sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}]}'::jsonb, 'same result')$q$,
  array['error:42501', 'error:42501', 'error:42501', 'error:42501', 'error:P0001', 'error:42501']);

-- each cell: actual result of the actor against the expected one, one assertion per (operation, actor)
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

-- the real owner correction (not rolled back): kind corrected, changed_by, reason, old and new values
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select public.correct_match_result('e1111111-1111-1111-1111-111111111111', 3::smallint, 2::smallint,
  '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":10}]}'::jsonb, 'wrong away score') $$,
  'owner corrects M1 with a reason');
select throws_ok($$ select public.correct_match_result('e1111111-1111-1111-1111-111111111111', 3::smallint, 2::smallint,
  '{"sets":[{"home":25,"away":20},{"home":20,"away":25},{"home":25,"away":20},{"home":20,"away":25},{"home":15,"away":10}]}'::jsonb, 'again') $$,
  'P0001', 'correction_no_change', 'a correction without a change is refused');
reset role;
select is((select count(*)::int from public.match_result_log where match_id = 'e1111111-1111-1111-1111-111111111111' and kind = 'corrected'
  and changed_by = 'aaaaaaaa-0000-0000-0000-000000000001'::uuid and old_away_score = 0 and new_away_score = 2
  and old_home_score = 3 and new_home_score = 3),
  1, 'the correction logs one corrected row with changed_by and old and new values');
select is((select reason from public.match_result_log where match_id = 'e1111111-1111-1111-1111-111111111111' and kind = 'corrected'),
  'wrong away score', 'the corrected row keeps the reason');
select ok((select changed_at is not null from public.match_result_log where match_id = 'e1111111-1111-1111-1111-111111111111' and kind = 'corrected'),
  'the corrected row has changed_at');
select is((select count(*)::int from public.match_result_log where match_id = 'e1111111-1111-1111-1111-111111111111'),
  2, 'refused corrections and direct overwrites wrote no rows (entered and corrected only)');
select is((select away_score from public.matches where id = 'e1111111-1111-1111-1111-111111111111'), 2::smallint,
  'the corrected score is stored');

-- referee path: the assigned referee submits M2 once; the DB refuses a second change even when hand-crafted
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"eeeeeeee-0000-0000-0000-000000000005","role":"authenticated"}', true);
select lives_ok($$ select public.start_match('e2222222-2222-2222-2222-222222222222', true) $$, 'the referee starts M2');
select lives_ok($$ select public.submit_match_result('e2222222-2222-2222-2222-222222222222', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}]}'::jsonb) $$, 'the referee submits the M2 result');
select throws_ok($$ select public.submit_match_result('e2222222-2222-2222-2222-222222222222', 3::smallint, 0::smallint,
  '{"sets":[{"home":25,"away":10},{"home":25,"away":12},{"home":25,"away":14}]}'::jsonb) $$, 'P0001', 'result_pending', 'the referee cannot submit a second result while it is pending (S65)');
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select public.approve_match_result('e2222222-2222-2222-2222-222222222222') $$, 'the owner approves the M2 result');
select throws_ok($$ update public.matches set home_score = 0 where id = 'e2222222-2222-2222-2222-222222222222' $$,
  'P0001', 'result_already_submitted', 'the owner cannot change the referee result of M2 directly');
reset role;

-- S124: a FINISHED match cannot be deleted by the owner (the log would go with it); see finished_match_guards
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ delete from public.matches where id = 'e4444444-4444-4444-4444-444444444444' $$, 'P0001', 'finished_match_protected', 'the owner cannot delete a FINISHED match');
reset role;
select is((select count(*)::int from public.match_result_log where match_id = 'e4444444-4444-4444-4444-444444444444'),
  1, 'the refused delete leaves the log row of the FINISHED match');

select * from finish();
rollback;
