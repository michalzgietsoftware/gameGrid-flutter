-- S151: tournament RPCs (migration 20261231100200): permission matrix, draws, stages, group schedule, manual ranks, bracket checks,
-- locks and undo. Everything runs as postgres (the RPCs read auth.uid() from request.jwt.claims; the matrix switches to the real
-- roles and rolls every cell back) and rolls back. Ids: users 51000000-..., leagues 5110kkkk-..., teams 5120kkkk-...
begin;
create extension if not exists pgtap with schema extensions;
-- test helpers (pg_temp): ids, actors, the matrix call, a bracket builder in the shape of S148
create function pg_temp.uid(n int) returns uuid language sql as $$ select ('51000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.lid(k int) returns uuid language sql as $$ select ('5110' || lpad(k::text, 4, '0') || '-0000-0000-0000-000000000000')::uuid $$;
create function pg_temp.tid(k int, n int) returns uuid language sql as $$ select ('5120' || lpad(k::text, 4, '0') || '-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;

-- acts as a user at the SQL level only (the RPCs read auth.uid() from the claims); the role stays postgres
create function pg_temp.act(p_uid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
end $$;

-- one scalar call as a real database role; the write is rolled back. Returns ok:<value> or error:<SQLSTATE>
create function pg_temp.call_as(p_role text, p_uid text, p_sql text) returns text language plpgsql as $$
declare v text := null;
begin
  perform set_config('request.jwt.claims',
    case when p_uid is null then json_build_object('role', p_role)::text
         else json_build_object('sub', p_uid, 'role', p_role)::text end, true);
  execute format('set local role %I', p_role);
  begin
    execute 'select (' || p_sql || ')::text' into v;
    v := 'ok:' || coalesce(v, 'null');
    raise exception 'matrix rollback' using errcode = 'P0001';
  exception
    when sqlstate 'P0001' then
      if v is null then v := 'error:P0001'; end if;
    when others then
      v := 'error:' || sqlstate;
  end;
  execute 'reset role';
  return v;
end $$;

-- the match of a main node of a league (round, position)
create function pg_temp.node_match_of(k int, p_round int, p_pos int) returns uuid language sql as $$
  select n.match_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id
  where s.league_id = pg_temp.lid(k) and n.round = p_round and n.position = p_pos and n.kind = 'main' $$;

-- the generate_bracket payload for the given teams in seed order (standard seeding, byes for the top seeds)
create function pg_temp.mk_bracket(p_teams uuid[], p_third boolean default true, p_src text default 'seed', p_force_third boolean default false) returns jsonb
language plpgsql as $$
declare
  q int := array_length(p_teams, 1); r int := 1; p int; m int := 2; ord int[] := array[1, 2]; nxt int[]; s int;
  i int; rd int; res jsonb := '[]'::jsonb; hs int; aws int; cnt int;
begin
  -- no third place node for fewer than 4 teams (owner decision 2026-12-30, like the S148 builder); p_force_third builds the refused shape
  p_third := p_third and (q >= 4 or p_force_third);
  while power(2, r) < q loop r := r + 1; end loop;
  p := power(2, r)::int;
  while m < p loop
    nxt := '{}';
    foreach s in array ord loop nxt := nxt || s || (2 * m + 1 - s); end loop;
    ord := nxt; m := m * 2;
  end loop;
  for i in 1 .. p / 2 loop
    hs := ord[2 * i - 1]; aws := ord[2 * i];
    res := res || jsonb_build_object('round', 1, 'position', i, 'kind', 'main',
      'home_source', case when hs <= q then p_src || ':' || hs else 'bye' end,
      'away_source', case when aws <= q then p_src || ':' || aws else 'bye' end,
      'home_team_id', case when hs <= q then to_jsonb(p_teams[hs]) else 'null'::jsonb end,
      'away_team_id', case when aws <= q then to_jsonb(p_teams[aws]) else 'null'::jsonb end,
      'next', case when r > 1 then jsonb_build_object('round', 2, 'position', (i + 1) / 2, 'slot', case when i % 2 = 1 then 'home' else 'away' end) else 'null'::jsonb end,
      'loser_next', case when r = 2 and p_third then jsonb_build_object('round', r, 'position', 1, 'slot', case when i % 2 = 1 then 'home' else 'away' end) else 'null'::jsonb end);
  end loop;
  for rd in 2 .. r loop
    cnt := p / power(2, rd)::int;
    for i in 1 .. cnt loop
      res := res || jsonb_build_object('round', rd, 'position', i, 'kind', 'main',
        'home_source', 'winner:' || (rd - 1) || ':' || (2 * i - 1), 'away_source', 'winner:' || (rd - 1) || ':' || (2 * i),
        'next', case when rd < r then jsonb_build_object('round', rd + 1, 'position', (i + 1) / 2, 'slot', case when i % 2 = 1 then 'home' else 'away' end) else 'null'::jsonb end,
        'loser_next', case when rd = r - 1 and rd >= 2 and p_third then jsonb_build_object('round', r, 'position', 1, 'slot', case when i % 2 = 1 then 'home' else 'away' end) else 'null'::jsonb end);
    end loop;
  end loop;
  if p_third and r >= 2 then
    res := res || jsonb_build_object('round', r, 'position', 1, 'kind', 'third_place',
      'home_source', 'loser:' || (r - 1) || ':1', 'away_source', 'loser:' || (r - 1) || ':2');
  end if;
  return res;
end $$;

-- the seed order of the latest seeding draw of a league
create function pg_temp.seed_order(p_league uuid) returns uuid[] language sql as $$
  select array(select (e ->> 'team_id')::uuid from public.league_draws d
    join public.league_stages s on s.id = d.stage_id,
    jsonb_array_elements(d.result -> 'seeds') e
    where s.league_id = p_league and d.kind = 'seeding' and d.reset_at is null
      and d.number = (select max(number) from public.league_draws where stage_id = s.id)
    order by (e ->> 'seed')::int)
$$;

-- a result (final score only, home wins 3:0 or away wins 0:3) written like an owner entry
create function pg_temp.finish(p_match uuid, p_home_wins boolean default true) returns void language sql as $$
  update public.matches set status = 'FINISHED', home_score = case when p_home_wins then 3 else 0 end,
    away_score = case when p_home_wins then 0 else 3 end where id = p_match
$$;
create function pg_temp.mk_league(k int, p_format text, p_teams int, p_status text default 'PLANNED', p_days int default 30) returns void language plpgsql as $$
begin
  insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, status, format)
  values (pg_temp.lid(k), 'S151 L' || k, '2026', pg_temp.uid(1), now() + make_interval(days => p_days), pg_temp.uid(1), pg_temp.uid(1), p_status::public.league_status, p_format::public.competition_format);
  insert into public.league_members (league_id, user_id, role) values (pg_temp.lid(k), pg_temp.uid(2), 'admin'), (pg_temp.lid(k), pg_temp.uid(3), 'viewer');
  insert into public.teams (id, league_id, name) select pg_temp.tid(k, n), pg_temp.lid(k), 'T' || k || '-' || lpad(n::text, 2, '0') from generate_series(1, p_teams) n;
end $$;

insert into auth.users (id, email) values
  (pg_temp.uid(1), 's151-owner@test.io'), (pg_temp.uid(2), 's151-admin@test.io'),
  (pg_temp.uid(3), 's151-viewer@test.io'), (pg_temp.uid(4), 's151-stranger@test.io');

-- 1 LG: 15 teams groups_knockout (draw); 2 LK: 5 teams knockout; 5 LS: 6 teams groups_knockout drawn (2 groups of 3);
-- 6 LB: 4 teams knockout drawn; 7 LD: 4 teams knockout with a bracket; 8 LR: groups_knockout with a knockout stage;
-- 9 LI: 4 teams with a pending invitation entry; 10 LJ: declined entry; 11 LX: 51 teams (17 groups); 12 LT: 3 teams;
-- 13 LF: league format PLANNED, no stage; 14 LE: groups_knockout, 6 teams, undrawn, no knockout stage;
-- 15 LQ: groups_knockout, 15 teams (q = 3); 16 LW: groups_knockout, 8 teams (q and k probes); 17 LP: league with a playoff stage
-- (tie order); 18 LN: knockout, 4 teams, no stage; 19 LH: knockout STARTED; 20 LU: knockout, 3 teams; 21 LV: knockout, 4 teams plus
-- an entry whose link request is no longer pending; 22 LZ: groups_knockout, 65 teams; 23 LA: groups_knockout, 8 teams, start date
-- passed (the start rule); 26 LK2: knockout, 4 teams, start date passed, seeding drawn but no bracket; 24 LC: knockout, 4 teams, start date passed (a stage-less match is injected); 25 LO: league, 5 teams, playoff
select pg_temp.mk_league(1, 'groups_knockout', 15);
select pg_temp.mk_league(2, 'knockout', 5);
select pg_temp.mk_league(5, 'groups_knockout', 6);
select pg_temp.mk_league(6, 'knockout', 4);
select pg_temp.mk_league(7, 'knockout', 4);
select pg_temp.mk_league(8, 'groups_knockout', 6);
select pg_temp.mk_league(9, 'groups_knockout', 4);
select pg_temp.mk_league(10, 'knockout', 4);
select pg_temp.mk_league(11, 'groups_knockout', 51);
select pg_temp.mk_league(12, 'groups_knockout', 3);
select pg_temp.mk_league(13, 'league', 4, 'PLANNED');
select pg_temp.mk_league(14, 'groups_knockout', 6);
select pg_temp.mk_league(15, 'groups_knockout', 15);
select pg_temp.mk_league(16, 'groups_knockout', 8);
select pg_temp.mk_league(17, 'league', 4);
select pg_temp.mk_league(18, 'knockout', 4);
select pg_temp.mk_league(19, 'knockout', 4, 'PLANNED', -10);
-- a fixture only: an undrawn tournament cannot be started (guard_tournament_start), so the guard is off for this one update
alter table public.leagues disable trigger guard_tournament_start;
update public.leagues set status = 'STARTED' where id = pg_temp.lid(19);
alter table public.leagues enable trigger guard_tournament_start;
select pg_temp.mk_league(20, 'knockout', 3);
select pg_temp.mk_league(21, 'knockout', 4);
select pg_temp.mk_league(22, 'groups_knockout', 65);
select pg_temp.mk_league(23, 'groups_knockout', 8, 'PLANNED', -5);
select pg_temp.mk_league(24, 'knockout', 4, 'PLANNED', -5);
select pg_temp.mk_league(25, 'league', 5);
select pg_temp.mk_league(26, 'knockout', 4, 'PLANNED', -5);

-- LS fixture: drawn, groups A (teams 1-3) and B (teams 4-6)
insert into public.league_stages (id, league_id, kind, position, drawn_at, drawn_by) values
  ('51300000-0000-0000-0000-000000000005', pg_temp.lid(5), 'groups', 1, now(), pg_temp.uid(1));
insert into public.league_groups (id, stage_id, name, position) values
  ('51400000-0000-0000-0000-00000000005a', '51300000-0000-0000-0000-000000000005', 'A', 1),
  ('51400000-0000-0000-0000-00000000005b', '51300000-0000-0000-0000-000000000005', 'B', 2);
insert into public.league_group_teams (team_id, group_id) select pg_temp.tid(5, n), case when n <= 3 then '51400000-0000-0000-0000-00000000005a'::uuid else '51400000-0000-0000-0000-00000000005b'::uuid end from generate_series(1, 6) n;
-- LB and LD fixtures: knockout stage drawn with a seeding draw (seed order = team order)
insert into public.league_stages (id, league_id, kind, position, drawn_at, drawn_by) values
  ('51300000-0000-0000-0000-000000000006', pg_temp.lid(6), 'knockout', 1, now(), pg_temp.uid(1)),
  ('51300000-0000-0000-0000-000000000007', pg_temp.lid(7), 'knockout', 1, now(), pg_temp.uid(1));
insert into public.league_draws (stage_id, number, kind, options, result, drawn_by)
select s.id, 1, 'seeding', '{"protected":[]}'::jsonb,
  jsonb_build_object('seeds', (select jsonb_agg(jsonb_build_object('seed', n, 'team_id', pg_temp.tid(k, n)) order by n) from generate_series(1, 4) n)), pg_temp.uid(1)
from (values (6, '51300000-0000-0000-0000-000000000006'::uuid), (7, '51300000-0000-0000-0000-000000000007'::uuid)) as v(k, sid)
join public.league_stages s on s.id = v.sid;
select pg_temp.act(pg_temp.uid(1));
select public.generate_bracket(pg_temp.lid(7), pg_temp.mk_bracket(array[pg_temp.tid(7,1), pg_temp.tid(7,2), pg_temp.tid(7,3), pg_temp.tid(7,4)]));
-- LR: groups_knockout with a configured knockout stage (remove_stage target)
select public.configure_stage(pg_temp.lid(8), 'knockout', '{"qualifiers_per_group":1}');
-- the draws need the knockout stage: LG (q = 2) and LK (defaults) are configured first; LP gets its playoff stage
select public.configure_stage(pg_temp.lid(1), 'knockout', '{"qualifiers_per_group":2}');
select public.configure_stage(pg_temp.lid(2), 'knockout', '{}');
select public.configure_stage(pg_temp.lid(17), 'knockout', '{"playoff_qualifiers":4,"auto_generate":false}');
select public.configure_stage(pg_temp.lid(20), 'knockout', '{}');
select public.configure_stage(pg_temp.lid(21), 'knockout', '{}');
-- LI: pending invitation entry; LJ: declined entry
insert into public.teams (id, league_id, name, added_for_link) values (pg_temp.tid(9, 99), pg_temp.lid(9), 'Pending entry', true);
insert into public.team_profiles (id, name, city, is_public, declaration_version, created_by) values
  ('51500000-0000-0000-0000-000000000001', 'S151 club', null, false, 'team-declaration-2027-01', pg_temp.uid(1));
insert into public.team_link_requests (team_id, team_profile_id, requested_by) values (pg_temp.tid(9, 99), '51500000-0000-0000-0000-000000000001', pg_temp.uid(1));
insert into public.teams (id, league_id, name, added_for_link, link_declined_at) values (pg_temp.tid(10, 99), pg_temp.lid(10), 'Declined entry', true, now());
-- LV: an entry added for a link request that was decided (not pending): it does not block the draw
insert into public.teams (id, league_id, name, added_for_link) values (pg_temp.tid(21, 99), pg_temp.lid(21), 'Decided entry', true);
insert into public.team_link_requests (team_id, team_profile_id, requested_by, status, decided_at)
  values (pg_temp.tid(21, 99), '51500000-0000-0000-0000-000000000001', pg_temp.uid(1), 'revoked', now());
select pg_temp.act(null);

select plan(251);

--
-- 1. permission matrix: every RPC for anon, stranger, viewer, admin, owner (each cell rolled back)
--
create temp table actors (ord int, label text, uid text, dbrole text);
insert into actors values
  (1, 'anon', null, 'anon'), (2, 'stranger', pg_temp.uid(4)::text, 'authenticated'), (3, 'viewer', pg_temp.uid(3)::text, 'authenticated'),
  (4, 'admin', pg_temp.uid(2)::text, 'authenticated'), (5, 'owner', pg_temp.uid(1)::text, 'authenticated');
create temp table ops (id serial, rpc text, sql text);
grant all on actors, ops to public;
grant usage on sequence ops_id_seq to public;
insert into ops (rpc, sql) values
 ('configure_stage', format($q$(public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":2}')).id is not null$q$, pg_temp.lid(1))),
 ('remove_stage', format($q$(select count(*) from (select public.remove_stage(%L, 'knockout')) x) = 1$q$, pg_temp.lid(8))),
 ('draw_groups', format($q$public.draw_groups(%L, 4) is not null$q$, pg_temp.lid(1))),
 ('draw_seeding', format($q$public.draw_seeding(%L) is not null$q$, pg_temp.lid(2))),
 ('generate_group_schedule', format($q$public.generate_group_schedule(%L, '[{"group_id":"51400000-0000-0000-0000-00000000005a","home_team_id":"%s","away_team_id":"%s","scheduled_at":"2027-03-01T10:00:00Z"}]') = 1$q$, pg_temp.lid(5), pg_temp.tid(5,1), pg_temp.tid(5,2))),
 ('set_manual_ranks', format($q$public.set_manual_ranks(%L, 'group', '[{"team_id":"%s","rank":1}]') = 1$q$, pg_temp.lid(5), pg_temp.tid(5,1))),
 ('set_manual_ranks playoff', format($q$public.set_manual_ranks(%L, 'playoff', '[{"team_id":"%s","rank":1}]') = 1$q$, pg_temp.lid(17), pg_temp.tid(17,1))),
 ('generate_bracket', format($q$(public.generate_bracket(%L, %L::jsonb) ->> 'matches')::int = 2$q$, pg_temp.lid(6), pg_temp.mk_bracket(array[pg_temp.tid(6,1), pg_temp.tid(6,2), pg_temp.tid(6,3), pg_temp.tid(6,4)])::text)),
 ('delete_bracket', format($q$(select count(*) from (select public.delete_bracket(%L)) x) = 1$q$, pg_temp.lid(7)));
select is(pg_temp.call_as(a.dbrole, a.uid, o.sql),
  case when a.ord <= 3 then 'error:42501' else 'ok:true' end,
  o.rpc || ' as ' || a.label)
from ops o cross join actors a order by o.id, a.ord;

-- internal helpers have no API execute
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
  and p.proname in ('tournament_admin_league', 'tournament_has_open_invitations', 'tournament_group_sizes', 'tournament_random_int',
    'tournament_shuffle', 'tournament_plan_groups', 'tournament_create_node_match', 'tournament_set_node_slot', 'tournament_bracket_rows',
    'tournament_bracket_problem', 'tournament_setting_int', 'tournament_qualifiers_fit', 'tournament_seed_positions', 'tournament_seed_side_ok',
    'tournament_league_team_ids', 'tournament_open_draw', 'tournament_log_draw', 'advance_knockout_winner', 'guard_tournament_results', 'guard_stage_match_changes',
    'tournament_place_side_ok', 'guard_tournament_match_insert')
  and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'))), 0,
  'the helper and trigger functions have no client execute');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
  and p.proname in ('configure_stage', 'remove_stage', 'draw_groups', 'draw_seeding', 'generate_group_schedule', 'set_manual_ranks', 'generate_bracket', 'delete_bracket')
  and p.prosecdef and p.proconfig = array['search_path=""'] and has_function_privilege('authenticated', p.oid, 'execute')
  and not has_function_privilege('anon', p.oid, 'execute')), 8,
  'the eight RPCs are security definer with an empty search_path, executable by authenticated only');

--
-- 2. draw_groups: 15 teams in 4 groups
--
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.draw_groups(%L, 6)$$, pg_temp.lid(1)), '23514', 'groups_invalid', '6 groups for 15 teams is refused (a group of 2)');
select throws_ok(format($$select public.draw_groups(%L, 17)$$, pg_temp.lid(11)), '23514', 'groups_invalid', '17 groups is refused although 51 teams fit the size rule');
select is(public.tournament_group_sizes(51, 17), null, 'the size rule alone would allow 17 groups (3 each): the limit of 16 refuses it');
select is(public.tournament_group_sizes(15, 4), array[4, 4, 4, 3], 'size rule: 15 teams in 4 groups are 4, 4, 4, 3');
select is(public.tournament_group_sizes(15, 3), array[5, 5, 5], 'size rule: 15 in 3 groups');
select is(public.tournament_group_sizes(15, 5), array[3, 3, 3, 3, 3], 'size rule: 15 in 5 groups');
select is(public.tournament_group_sizes(9, 4), null, 'size rule: 9 in 4 groups is refused');
select is(public.tournament_group_sizes(17, 4), array[5, 4, 4, 4], 'size rule: 17 in 4 groups');
select is(public.tournament_group_sizes(64, 8), array[8, 8, 8, 8, 8, 8, 8, 8], 'size rule: 64 in 8 groups');
select is(public.tournament_group_sizes(65, 8), null, 'size rule: 65 in 8 groups would need a group of 9');
select is(public.tournament_group_sizes(12, 6), null, 'size rule: 12 in 6 groups is refused (groups of 2)');
select throws_ok(format($$select public.draw_groups(%L, 4)$$, pg_temp.lid(12)), '23514', 'groups_invalid', 'fewer than 4 teams is refused');
select throws_ok(format($$select public.draw_groups(%L, 4, array[%L, %L, %L, %L, %L]::uuid[])$$, pg_temp.lid(1), pg_temp.tid(1,1), pg_temp.tid(1,2), pg_temp.tid(1,3), pg_temp.tid(1,4), pg_temp.tid(1,5)),
  '23514', 'groups_invalid', 'more seeded teams than groups is refused');
select throws_ok(format($$select public.draw_groups(%L, 4, array[%L, %L]::uuid[])$$, pg_temp.lid(1), pg_temp.tid(1,1), pg_temp.tid(1,1)),
  '23514', 'groups_invalid', 'a seeded team twice is refused');
select throws_ok(format($$select public.draw_groups(%L, 4, array[%L]::uuid[])$$, pg_temp.lid(1), pg_temp.tid(5,1)),
  '23514', 'groups_invalid', 'a seeded team of another league is refused');
select throws_ok(format($$select public.draw_groups(%L, 2)$$, pg_temp.lid(2)), '42501', 'league_state_forbids_stage', 'a knockout league has no group draw');
select throws_ok(format($$select public.draw_groups(%L, 1)$$, pg_temp.lid(9)), '42501', 'draw_invitations_open', 'a pending invitation entry blocks the group draw (S150 D4)');
select is((select count(*)::int from public.league_stages where league_id = pg_temp.lid(9)), 0, 'the refused draw created no stage');
select throws_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(10)), '42501', 'draw_invitations_open', 'a declined invitation entry blocks the seeding draw (S150 D4)');
select is((select count(*)::int from public.league_draws d join public.league_stages s on s.id = d.stage_id where s.league_id in (pg_temp.lid(9), pg_temp.lid(10))), 0, 'no draw row for either blocked league');
select throws_ok(format($$select public.draw_groups(%L, 1)$$, pg_temp.lid(12)), '23514', 'groups_invalid', 'M5: 3 teams in 1 group are refused (fewer than 4 teams)');
select throws_ok(format($$select public.draw_groups(%L, 9)$$, pg_temp.lid(22)), '23514', 'groups_invalid', 'M6: 65 teams are refused although 9 groups of 7 and 8 fit the size rule');
select throws_ok(format($$select public.draw_groups(%L, 2, array[null]::uuid[])$$, pg_temp.lid(14)), '23514', 'groups_invalid', 'M7: a null seeded entry is refused');
select throws_ok(format($$select public.draw_groups(%L, 2)$$, pg_temp.lid(14)), '42501', 'stage_not_ready', 'a groups_knockout draw without a knockout stage is refused (the bracket could never be built)');
select is((select count(*)::int from public.league_stages where league_id = pg_temp.lid(14)), 0, 'and it created nothing');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":3}')$$, pg_temp.lid(15)), 'q = 3 is accepted before the draw (the groups are not known yet)');
select throws_ok(format($$select public.draw_groups(%L, 5)$$, pg_temp.lid(15)), '23514', 'stage_shape_invalid', 'but 5 groups of 3 are refused: q = 3 would qualify every team of a group');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":7}')$$, pg_temp.lid(16)), 'q = 7 is accepted before the draw');
select throws_ok(format($$select public.draw_groups(%L, 2)$$, pg_temp.lid(16)), '23514', 'stage_shape_invalid', 'but 2 groups of 4 are refused with q = 7');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":1,"best_next_placed":2}')$$, pg_temp.lid(16)), 'q = 1, k = 2 is accepted before the draw');
select throws_ok(format($$select public.draw_groups(%L, 2)$$, pg_temp.lid(16)), '23514', 'stage_shape_invalid', 'but 2 groups refuse k = 2 (k <= groups - 1)');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":1,"best_next_placed":0}')$$, pg_temp.lid(16)), 'q = 1, k = 0 is accepted before the draw');
select throws_ok(format($$select public.draw_groups(%L, 1)$$, pg_temp.lid(16)), '23514', 'stage_shape_invalid', 'N19: one group with q = 1 qualifies one team (fewer than 2)');
select is((select count(*)::int from public.league_stages where league_id in (pg_temp.lid(15), pg_temp.lid(16)) and kind = 'groups'), 0, 'the refused draws created no groups stage');
select lives_ok(format($$select public.draw_groups(%L, 2)$$, pg_temp.lid(16)), 'q = 1, k = 0, 2 groups of 4 are drawn');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":4}')$$, pg_temp.lid(16)), '23514', 'stage_shape_invalid', 'after the draw q = 4 is refused against the drawn groups of 4');

-- the draw is random and covers every team and group: 500 draws of the 15 teams in 4 groups, each rolled back
create temp table seen_pairs (pair text);
grant all on seen_pairs to public;
do $$
declare
  v_pairs text[] := '{}';
  v_i integer;
  v_new text[];
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.uid(1), 'role', 'authenticated')::text, true);
  for v_i in 1 .. 500 loop
    begin
      perform public.draw_groups(pg_temp.lid(1), 4);
      select array_agg(gt.team_id::text || ':' || g.position) into v_new
      from public.league_group_teams gt join public.league_groups g on g.id = gt.group_id join public.league_stages s on s.id = g.stage_id
      where s.league_id = pg_temp.lid(1);
      v_pairs := v_pairs || v_new;
      raise exception 'rollback_draw';
    exception when others then
      if sqlerrm <> 'rollback_draw' then raise; end if;
    end;
  end loop;
  insert into seen_pairs select distinct unnest(v_pairs);
end $$;
select is((select count(*)::int from seen_pairs), 60, '500 draws: every one of the 15 teams reached each of the 4 groups');
select is((select count(*)::int from public.league_stages where league_id = pg_temp.lid(1) and kind = 'groups'), 0, 'the loop left no groups stage, group or draw behind');

select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.draw_groups(%L, 4, array[%L, %L, %L, %L]::uuid[])$$, pg_temp.lid(1), pg_temp.tid(1,1), pg_temp.tid(1,2), pg_temp.tid(1,3), pg_temp.tid(1,4)), 'the owner draws 4 groups with 4 seeded teams');
select pg_temp.act(null);
select is((select array_agg(c order by p) from (select g.position p, count(*)::int c from public.league_groups g join public.league_group_teams gt on gt.group_id = g.id
  join public.league_stages s on s.id = g.stage_id where s.league_id = pg_temp.lid(1) group by g.position) x), array[4, 4, 4, 3], 'the groups have 4, 4, 4, 3 teams');
select is((select array_agg(g.name order by g.position) from public.league_groups g join public.league_stages s on s.id = g.stage_id where s.league_id = pg_temp.lid(1)), array['A','B','C','D'], 'the groups are A to D');
select is((select count(distinct gt.group_id)::int from public.league_group_teams gt where gt.pot = 1), 4, 'the four seeded teams are in four different groups');
select is((select count(*)::int from public.league_group_teams gt join public.teams t on t.id = gt.team_id where t.league_id = pg_temp.lid(1)), 15, 'every team has a group');
select isnt((select drawn_at from public.league_stages where league_id = pg_temp.lid(1) and kind = 'groups'), null, 'drawn_at is set');
select is((select drawn_by from public.league_stages where league_id = pg_temp.lid(1) and kind = 'groups'), pg_temp.uid(1), 'drawn_by is the owner');
select is((select count(*)::int from public.league_draws d join public.league_stages s on s.id = d.stage_id where s.league_id = pg_temp.lid(1) and d.kind = 'groups' and d.number = 1 and d.options ->> 'group_count' = '4' and jsonb_array_length(d.result -> 'groups') = 4), 1, 'one draw log row with the options and the full result');
select pg_temp.act(pg_temp.uid(2));
select throws_ok(format($$select public.draw_groups(%L, 4)$$, pg_temp.lid(1)), '42501', 'already_drawn', 'a second draw returns already_drawn (admin)');
select throws_ok(format($$insert into public.teams (league_id, name) values (%L, 'late')$$, pg_temp.lid(1)), '42501', 'tournament_teams_frozen', 'the team list is frozen after the draw');
select pg_temp.act(null);


--
-- 3. draw_seeding: 5 teams, two protected
--
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.draw_seeding(%L, array[%L]::uuid[])$$, pg_temp.lid(2), pg_temp.tid(5,1)), '23514', 'seeding_invalid', 'a protected team of another league is refused');
select throws_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(1)), '42501', 'league_state_forbids_stage', 'a groups_knockout league has no seeding draw');
select throws_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(18)), '42501', 'stage_not_ready', 'a seeding draw without a knockout stage is refused');
select is((select count(*)::int from public.league_stages where league_id = pg_temp.lid(18)), 0, 'and it created nothing');
select throws_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(19)), '42501', 'league_state_forbids_stage', 'M13: a STARTED league cannot be drawn');
select throws_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(20)), '23514', 'seeding_invalid', 'M11: 3 teams are refused');
select lives_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(21)), 'M10: an entry whose link request is no longer pending does not block the draw');
select lives_ok(format($$select public.draw_seeding(%L, array[%L, %L]::uuid[])$$, pg_temp.lid(2), pg_temp.tid(2,4), pg_temp.tid(2,5)), 'the owner draws the seeding with two protected teams');
select is((select array_length(pg_temp.seed_order(pg_temp.lid(2)), 1)), 5, 'the seed order lists all 5 teams once');
select is((select array_agg(t order by t) from unnest(pg_temp.seed_order(pg_temp.lid(2))) t), (select array_agg(id order by id) from public.teams where league_id = pg_temp.lid(2)), 'and they are the teams of the league');
select ok((pg_temp.seed_order(pg_temp.lid(2)))[1:2] <@ array[pg_temp.tid(2,4), pg_temp.tid(2,5)], 'the protected teams hold the top two seeds');
select isnt((select drawn_at from public.league_stages where league_id = pg_temp.lid(2)), null, 'drawn_at is set on the knockout stage');
select is((select count(*)::int from public.league_draws d join public.league_stages s on s.id = d.stage_id where s.league_id = pg_temp.lid(2) and d.kind = 'seeding'), 1, 'one draw log row');
select throws_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(2)), '42501', 'already_drawn', 'a second seeding draw returns already_drawn');

--
-- 4. configure_stage and remove_stage
--
select throws_ok(format($$select public.configure_stage(%L, 'groups', '{}')$$, pg_temp.lid(2)), '23514', 'stage_shape_invalid', 'a groups stage in a knockout league is refused');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":2}')$$, pg_temp.lid(13)), '23514', 'stage_shape_invalid', 'a playoff has no qualifiers per group');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":2,"courts":9}')$$, pg_temp.lid(1)), '23514', 'stage_shape_invalid', 'courts above 8 are refused');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":2,"colour":"red"}')$$, pg_temp.lid(1)), '23514', 'stage_shape_invalid', 'an unknown setting is refused');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":"2"}')$$, pg_temp.lid(1)), '23514', 'stage_shape_invalid', 'a string where a number is expected is refused');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"courts":2}')$$, pg_temp.lid(14)), '23514', 'stage_shape_invalid', 'a groups_knockout knockout stage needs qualifiers_per_group');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":3}')$$, pg_temp.lid(1)), '23514', 'stage_shape_invalid', 'q = 3 is refused with a smallest group of 3 (q <= 2)');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":2,"best_next_placed":4}')$$, pg_temp.lid(1)), '23514', 'stage_shape_invalid', 'k = 4 is refused with 4 groups (k <= 3)');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":2,"first_match_at":"soon"}')$$, pg_temp.lid(1)), '23514', 'stage_shape_invalid', 'a bad timestamp is refused');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":2,"courts":3,"first_match_at":"2027-05-01T09:00:00Z"}')$$, pg_temp.lid(1)), 'the owner configures the knockout stage of the drawn tournament');
select is((select (courts, qualifiers_per_group, best_next_placed, position, third_place_match)::text from public.league_stages where league_id = pg_temp.lid(1) and kind = 'knockout'), '(3,2,0,2,t)', 'settings stored, k defaults to 0, position 2');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"third_place_match":false}')$$, pg_temp.lid(1)), 'a later call changes only the keys it names');
select is((select (courts, qualifiers_per_group, third_place_match)::text from public.league_stages where league_id = pg_temp.lid(1) and kind = 'knockout'), '(3,2,f)', 'the other settings stay');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"third_place_match":true}')$$, pg_temp.lid(1)), 'third place back on');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":9}')$$, pg_temp.lid(13)), '23514', 'stage_shape_invalid', 'a playoff of 9 teams in a 4 team league is refused');
select throws_ok(format($$select public.remove_stage(%L, 'groups')$$, pg_temp.lid(1)), '42501', 'stage_in_use', 'a drawn stage cannot be removed (the draw log stays)');
select throws_ok(format($$select public.remove_stage(%L, 'knockout')$$, pg_temp.lid(16)), '42501', 'stage_in_use', 'the knockout stage of a tournament with drawn groups cannot be removed (no bracket could be built)');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":1}')$$, pg_temp.lid(5)), 'the knockout stage of the drawn league 5 is configured');
select throws_ok(format($$select public.generate_bracket(%L, '[]')$$, pg_temp.lid(5)), '42501', 'stage_not_ready', 'M15: no bracket before a group match exists');
select throws_ok(format($$select public.remove_stage(%L, 'knockout')$$, pg_temp.lid(14)), 'P0002', 'stage_not_found', 'a missing stage is stage_not_found');
select lives_ok(format($$select public.remove_stage(%L, 'knockout')$$, pg_temp.lid(8)), 'an unused knockout stage is removed');
select is((select count(*)::int from public.league_stages where league_id = pg_temp.lid(8)), 0, 'and it is gone');

--
-- 5. group schedule and manual ranks (league 5: groups A = teams 1-3, B = teams 4-6, drawn)
--
select throws_ok(format($$select public.generate_group_schedule(%L, '[]')$$, pg_temp.lid(14)), '42501', 'stage_not_ready', 'the group schedule needs the draw');
select throws_ok(format($$select public.generate_group_schedule(%L, '[]')$$, pg_temp.lid(13)), '42501', 'league_state_forbids_stage', 'a league has no group schedule');
select throws_ok(format($$select public.generate_group_schedule(%L, '{}')$$, pg_temp.lid(5)), '23514', 'group_schedule_invalid', 'a non array is refused');
select throws_ok(format($$select public.generate_group_schedule(%L, '[{"group_id":"51400000-0000-0000-0000-00000000005a","home_team_id":"%s","away_team_id":"%s","scheduled_at":"2027-03-01T10:00:00Z"}]')$$, pg_temp.lid(5), pg_temp.tid(5,1), pg_temp.tid(5,4)),
  '23514', 'group_schedule_invalid', 'a team of another group is refused');
select throws_ok(format($$select public.generate_group_schedule(%L, '[{"group_id":"51400000-0000-0000-0000-00000000005a","home_team_id":"%s","away_team_id":"%s","scheduled_at":"2027-03-01T10:00:00Z"}]')$$, pg_temp.lid(5), pg_temp.tid(5,1), pg_temp.tid(1,1)),
  '23514', 'group_schedule_invalid', 'a team of another league is refused');
select throws_ok(format($$select public.generate_group_schedule(%L, '[{"group_id":"51400000-0000-0000-0000-00000000005a","home_team_id":"%s","away_team_id":"%s","scheduled_at":"2027-03-01T10:00:00Z"},{"group_id":"51400000-0000-0000-0000-00000000005a","home_team_id":"%s","away_team_id":"%s","scheduled_at":"2027-03-01T11:00:00Z"}]')$$, pg_temp.lid(5), pg_temp.tid(5,1), pg_temp.tid(5,2), pg_temp.tid(5,2), pg_temp.tid(5,1)),
  '23514', 'group_schedule_invalid', 'the same pair twice is refused');
select throws_ok(format($$select public.generate_group_schedule(%L, '[{"group_id":"51400000-0000-0000-0000-00000000005a","home_team_id":"%s","away_team_id":"%s","scheduled_at":"2027-03-01T10:00:00Z","court":9}]')$$, pg_temp.lid(5), pg_temp.tid(5,1), pg_temp.tid(5,2)),
  '23514', 'group_schedule_invalid', 'court 9 is refused');
select throws_ok(format($$select public.generate_group_schedule(%L, '[{"group_id":"nope"}]')$$, pg_temp.lid(5)), '23514', 'group_schedule_invalid', 'a malformed id is refused');
select is(public.generate_group_schedule(pg_temp.lid(5), (select jsonb_agg(jsonb_build_object('group_id', a.group_id, 'home_team_id', a.team_id, 'away_team_id', b.team_id, 'scheduled_at', '2027-03-01T10:00:00Z', 'court', 1))
  from public.league_group_teams a join public.league_group_teams b on a.group_id = b.group_id and a.team_id < b.team_id join public.league_groups g on g.id = a.group_id join public.league_stages s on s.id = g.stage_id where s.league_id = pg_temp.lid(5))), 6, 'the owner schedules 3 + 3 group matches');
select is((select count(*)::int from public.matches where league_id = pg_temp.lid(5) and stage_id is not null and group_id is not null and court = 1 and status = 'SCHEDULED'), 6, 'the matches carry stage, group and court');
select is(public.generate_group_schedule(pg_temp.lid(5), (select jsonb_agg(jsonb_build_object('group_id', a.group_id, 'home_team_id', a.team_id, 'away_team_id', b.team_id, 'scheduled_at', '2027-03-02T10:00:00Z'))
  from public.league_group_teams a join public.league_group_teams b on a.group_id = b.group_id and a.team_id < b.team_id join public.league_groups g on g.id = a.group_id join public.league_stages s on s.id = g.stage_id where s.league_id = pg_temp.lid(5))), 6, 'a second call replaces the SCHEDULED matches');
select is((select count(*)::int from public.matches where league_id = pg_temp.lid(5)), 6, 'six matches, not twelve');

select throws_ok(format($$select public.set_manual_ranks(%L, 'league', '[]')$$, pg_temp.lid(5)), '23514', 'ranks_invalid', 'an unknown scope is refused');
select throws_ok(format($$select public.set_manual_ranks(%L, 'group', '[{"team_id":"%s","rank":0}]')$$, pg_temp.lid(5), pg_temp.tid(5,1)), '23514', 'ranks_invalid', 'rank 0 is refused');
select throws_ok(format($$select public.set_manual_ranks(%L, 'group', '[{"team_id":"%s","rank":1},{"team_id":"%s","rank":2}]')$$, pg_temp.lid(5), pg_temp.tid(5,1), pg_temp.tid(5,1)), '23514', 'ranks_invalid', 'a team twice is refused');
select throws_ok(format($$select public.set_manual_ranks(%L, 'group', '[{"team_id":"%s","rank":1}]')$$, pg_temp.lid(5), pg_temp.tid(1,1)), '23514', 'ranks_invalid', 'a team of another league is refused');
select throws_ok(format($$select public.set_manual_ranks(%L, 'group', '[]')$$, pg_temp.lid(14)), '42501', 'stage_not_ready', 'ranks need drawn groups');
select is(public.set_manual_ranks(pg_temp.lid(5), 'group', format('[{"team_id":"%s","rank":2},{"team_id":"%s","rank":1}]', pg_temp.tid(5,1), pg_temp.tid(5,2))::jsonb), 2, 'scope group stores manual_rank');
select is((select (manual_rank, cross_rank)::text from public.league_group_teams where team_id = pg_temp.tid(5,1)), '(2,)', 'manual_rank is set, cross_rank stays empty');
select is(public.set_manual_ranks(pg_temp.lid(5), 'cross', format('[{"team_id":"%s","rank":1},{"team_id":"%s","rank":2}]', pg_temp.tid(5,3), pg_temp.tid(5,6))::jsonb), 2, 'scope cross stores cross_rank across groups');
select is((select (manual_rank, cross_rank)::text from public.league_group_teams where team_id = pg_temp.tid(5,3)), '(,1)', 'cross_rank is set, manual_rank stays empty');
select is(public.set_manual_ranks(pg_temp.lid(5), 'group', format('[{"team_id":"%s","rank":null}]', pg_temp.tid(5,1))::jsonb), 1, 'a null rank clears it');
select is((select manual_rank from public.league_group_teams where team_id = pg_temp.tid(5,1)), null, 'cleared');

--
-- 6. 15 teams, 4 groups: schedule, the bracket gate, the bracket checks, the locks and the undo
--
select is(public.generate_group_schedule(pg_temp.lid(1), (select jsonb_agg(jsonb_build_object('group_id', a.group_id, 'home_team_id', a.team_id, 'away_team_id', b.team_id, 'scheduled_at', '2027-03-01T10:00:00Z'))
  from public.league_group_teams a join public.league_group_teams b on a.group_id = b.group_id and a.team_id < b.team_id join public.league_groups g on g.id = a.group_id join public.league_stages s on s.id = g.stage_id where s.league_id = pg_temp.lid(1))), 21, '15 teams in 4,4,4,3: 6+6+6+3 = 21 group matches');
create temp table qual (n int, team_id uuid);
grant all on qual to public;
insert into qual select row_number() over (order by z.pos, z.team_id), z.team_id from
  (select gt.team_id, g.position pos, row_number() over (partition by gt.group_id order by gt.team_id) r
   from public.league_group_teams gt join public.league_groups g on g.id = gt.group_id join public.league_stages s on s.id = g.stage_id where s.league_id = pg_temp.lid(1)) z where z.r <= 2;
select is((select count(*)::int from qual), 8, 'two qualifiers per group: 8 teams');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), pg_temp.mk_bracket((select array_agg(team_id order by n) from qual))::text),
  '42501', 'stage_not_ready', 'the bracket is refused before the last group match is finished');
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(1) and id <> (select id from public.matches where league_id = pg_temp.lid(1) order by id limit 1);
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), pg_temp.mk_bracket((select array_agg(team_id order by n) from qual))::text),
  '42501', 'stage_not_ready', 'still refused with one group match unfinished');
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(1) and status = 'SCHEDULED';
select is((select status::text from public.leagues where id = pg_temp.lid(1)), 'STARTED', 'the tournament is STARTED, not FINISHED, after its last group match');
select throws_ok(format($$select public.draw_groups(%L, 4)$$, pg_temp.lid(1)), '42501', 'league_state_forbids_stage', 'M9: a STARTED tournament cannot be drawn');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"courts":4}')$$, pg_temp.lid(1)), 'the knockout stage of a STARTED tournament can still be configured (no bracket yet)');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":3}')$$, pg_temp.lid(1)), '23514', 'stage_shape_invalid', 'with q checked against the drawn groups (smallest group of 3)');
select throws_ok(format($$select public.configure_stage(%L, 'groups', '{"courts":4}')$$, pg_temp.lid(1)), '42501', 'league_state_forbids_stage', 'the groups stage of a STARTED tournament is fixed');
select is(public.set_manual_ranks(pg_temp.lid(1), 'group', format('[{"team_id":"%s","rank":1}]', (select team_id from qual where n = 1))::jsonb), 1, 'a manual rank is allowed before the bracket exists');
select lives_ok(format($$select public.correct_match_result(%L, 0::smallint, 3::smallint, '{"sets":[{"home":10,"away":25},{"home":10,"away":25},{"home":10,"away":25}]}', 'wrong side')$$, (select id from public.matches where league_id = pg_temp.lid(1) order by id limit 1)),
  'a group result is corrected before generate_bracket');

select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), pg_temp.mk_bracket((select array_agg(team_id order by n) from qual where n <= 7))::text),
  '23514', 'bracket_invalid', '7 teams are not the 8 qualifiers');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), pg_temp.mk_bracket((select array_agg(team_id order by n) from qual where n <= 7) || (select team_id from qual where n = 1))::text),
  '23514', 'bracket_invalid', 'a team twice is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), pg_temp.mk_bracket((select array_agg(team_id order by n) from qual where n <= 7) || pg_temp.tid(5,1))::text),
  '23514', 'bracket_invalid', 'a team of another league is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), (select jsonb_agg(e) from jsonb_array_elements(pg_temp.mk_bracket((select array_agg(team_id order by n) from qual))) with ordinality x(e, o) where o > 1)::text),
  '23514', 'bracket_invalid', 'a missing node (not a full tree) is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), jsonb_set(pg_temp.mk_bracket((select array_agg(team_id order by n) from qual)), '{0,next,position}', '2')::text),
  '23514', 'bracket_invalid', 'a wrong winner link is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), '{"nodes":1}'),
  '23514', 'bracket_invalid', 'a non array is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), jsonb_set(pg_temp.mk_bracket((select array_agg(team_id order by n) from qual)), '{0,home_team_id}', '"not-a-uuid"')::text),
  '23514', 'bracket_invalid', 'a malformed team id is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), jsonb_set(pg_temp.mk_bracket((select array_agg(team_id order by n) from qual)), '{0,home_source}', '"seed:0"')::text),
  '23514', 'bracket_invalid', 'a source code the table refuses is refused');
select is((select count(*)::int from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(1)), 0, 'the refused brackets wrote no node');
select is(public.generate_bracket(pg_temp.lid(1), pg_temp.mk_bracket((select array_agg(team_id order by n) from qual))) ->> 'matches', '4', 'the bracket of 8 qualifiers: 4 quarterfinals exist');
select is((select count(*)::int from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(1)), 8, '7 main nodes and the third place node');
select isnt((select generated_at from public.league_stages where league_id = pg_temp.lid(1) and kind = 'knockout'), null, 'generated_at is set');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(1), pg_temp.mk_bracket((select array_agg(team_id order by n) from qual))::text), '42501', 'stage_not_ready', 'a second generate_bracket is refused');

select throws_ok(format($$select public.correct_match_result(%L, 3::smallint, 0::smallint, '{"sets":[{"home":25,"away":10},{"home":25,"away":10},{"home":25,"away":10}]}', 'again')$$, (select id from public.matches where league_id = pg_temp.lid(1) and group_id is not null order by id limit 1)),
  '42501', 'group_stage_locked', 'a group result cannot be corrected after generate_bracket');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"courts":5}')$$, pg_temp.lid(1)), '42501', 'league_state_forbids_stage', 'N15: the knockout stage is fixed once the bracket exists');
select throws_ok(format($$select public.set_manual_ranks(%L, 'group', '[]')$$, pg_temp.lid(1)), '42501', 'group_stage_locked', 'manual ranks are locked too');
select throws_ok(format($$select public.set_manual_ranks(%L, 'cross', '[]')$$, pg_temp.lid(1)), '42501', 'group_stage_locked', 'cross ranks are locked too');
select lives_ok(format($$select public.delete_bracket(%L)$$, pg_temp.lid(1)), 'delete_bracket works while no knockout match started');
select is((select count(*)::int from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(1)), 0, 'the nodes are gone');
select is((select count(*)::int from public.matches where league_id = pg_temp.lid(1) and group_id is null), 0, 'and the knockout matches');
select is((select generated_at from public.league_stages where league_id = pg_temp.lid(1) and kind = 'knockout'), null, 'generated_at is cleared');
select lives_ok(format($$select public.correct_match_result(%L, 3::smallint, 0::smallint, '{"sets":[{"home":25,"away":10},{"home":25,"away":10},{"home":25,"away":10}]}', 'again')$$, (select id from public.matches where league_id = pg_temp.lid(1) and group_id is not null order by id limit 1)),
  'after delete_bracket the group result can be corrected again');
select throws_ok(format($$select public.delete_bracket(%L)$$, pg_temp.lid(1)), '42501', 'stage_not_ready', 'delete_bracket without a bracket is stage_not_ready');
select is(public.generate_bracket(pg_temp.lid(1), pg_temp.mk_bracket((select array_agg(team_id order by n) from qual))) ->> 'matches', '4', 'the bracket is generated again');
select set_config('app.referee_rpc', 'on', true);
update public.matches set started_at = now() where id = (select m.id from public.matches m join public.league_stages s on s.id = m.stage_id where s.league_id = pg_temp.lid(1) and s.kind = 'knockout' order by m.id limit 1);
select set_config('app.referee_rpc', 'off', true);
select throws_ok(format($$select public.delete_bracket(%L)$$, pg_temp.lid(1)), '42501', 'knockout_started', 'delete_bracket is refused once a knockout match started');
select throws_ok(format($$select public.remove_stage(%L, 'knockout')$$, pg_temp.lid(1)), '42501', 'stage_in_use', 'and so is remove_stage');

--
-- 7. knockout seed order (league 6: seed order = team order) and generate_league_schedule
--
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(6), pg_temp.mk_bracket(array[pg_temp.tid(6,2), pg_temp.tid(6,1), pg_temp.tid(6,3), pg_temp.tid(6,4)])::text),
  '23514', 'bracket_invalid', 'round 1 seeds that do not follow the drawn order are refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(6), pg_temp.mk_bracket(array[pg_temp.tid(6,1), pg_temp.tid(6,2), pg_temp.tid(6,3)])::text),
  '23514', 'bracket_invalid', 'a bracket that leaves a team out is refused');
-- the owner cannot choose the pairings: seed 1 against seed 2 in round 1 (nodes 1v2 and 4v3) is refused
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(6),
  jsonb_set(jsonb_set(jsonb_set(jsonb_set(pg_temp.mk_bracket(array[pg_temp.tid(6,1), pg_temp.tid(6,2), pg_temp.tid(6,3), pg_temp.tid(6,4)]),
    '{0,away_source}', '"seed:2"'), '{0,away_team_id}', to_jsonb(pg_temp.tid(6,2))), '{1,home_source}', '"seed:4"'), '{1,home_team_id}', to_jsonb(pg_temp.tid(6,4)))::text),
  '23514', 'bracket_invalid', 'seed 1 against seed 2 in round 1 is refused (standard seeding positions)');
-- X21: only the away sides are swapped (node 1 seed 1 against seed 3, node 2 seed 2 against seed 4)
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(6),
  jsonb_set(jsonb_set(jsonb_set(jsonb_set(pg_temp.mk_bracket(array[pg_temp.tid(6,1), pg_temp.tid(6,2), pg_temp.tid(6,3), pg_temp.tid(6,4)]),
    '{0,away_source}', '"seed:3"'), '{0,away_team_id}', to_jsonb(pg_temp.tid(6,3))), '{1,away_source}', '"seed:4"'), '{1,away_team_id}', to_jsonb(pg_temp.tid(6,4)))::text),
  '23514', 'bracket_invalid', 'X21: swapped away sides (seed 1 against seed 3) are refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(6), jsonb_set(pg_temp.mk_bracket(array[pg_temp.tid(6,1), pg_temp.tid(6,2), pg_temp.tid(6,3), pg_temp.tid(6,4)]), '{0,home_source}', '"seed:99999999999"')::text),
  '23514', 'bracket_invalid', 'an oversized seed number is bracket_invalid, not a cast error');
select is(public.generate_bracket(pg_temp.lid(6), pg_temp.mk_bracket(array[pg_temp.tid(6,1), pg_temp.tid(6,2), pg_temp.tid(6,3), pg_temp.tid(6,4)])) ->> 'matches', '2', 'the drawn order is accepted (4 teams: two semifinals)');
-- M16: a bye against a lower seed (5 teams: node 1 = seed 1 against seed 5, node 2 = seed 4 against a bye)
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(2),
  jsonb_set(jsonb_set(jsonb_set(pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(2))),
    '{0,away_source}', '"seed:5"'), '{0,away_team_id}', to_jsonb((pg_temp.seed_order(pg_temp.lid(2)))[5])),
    '{1,away_source}', '"bye"')::text),
  '23514', 'bracket_invalid', 'a bye against seed 5 is refused');
select throws_ok(format($$select * from public.generate_league_schedule(%L, '[]')$$, pg_temp.lid(1)), '42501', 'use_tournament_rpc', 'generate_league_schedule on a tournament is refused');
select throws_ok(format($$select * from public.generate_league_schedule(%L, '[]')$$, pg_temp.lid(6)), '42501', 'use_tournament_rpc', 'also on a knockout tournament');
select is((select success from public.generate_league_schedule(pg_temp.lid(13), '[]')), true, 'on a league it still works');

--
-- 8. playoff of a league: the tie order (scope playoff) and the state of the bracket
--
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(17), pg_temp.mk_bracket(array[pg_temp.tid(17,1), pg_temp.tid(17,2), pg_temp.tid(17,3), pg_temp.tid(17,4)], true, 'table')::text),
  '42501', 'stage_not_ready', 'M19: a playoff needs regular matches that are all FINISHED');
select is(public.set_manual_ranks(pg_temp.lid(17), 'playoff', format('[{"team_id":"%s","rank":2},{"team_id":"%s","rank":1}]', pg_temp.tid(17,1), pg_temp.tid(17,3))::jsonb), 2, 'scope playoff stores the tie order (owner)');
select is((select playoff_tie_order from public.league_stages where league_id = pg_temp.lid(17) and kind = 'knockout'), array[pg_temp.tid(17,3), pg_temp.tid(17,1)], 'best first: rank 1, then rank 2');
select pg_temp.act(pg_temp.uid(2));
select is(public.set_manual_ranks(pg_temp.lid(17), 'playoff', format('[{"team_id":"%s","rank":1},{"team_id":"%s","rank":1}]', pg_temp.tid(17,4), pg_temp.tid(17,2))::jsonb), 2, 'the admin replaces the whole list (equal ranks: by team id)');
select is((select playoff_tie_order from public.league_stages where league_id = pg_temp.lid(17) and kind = 'knockout'), array[pg_temp.tid(17,2), pg_temp.tid(17,4)], 'the list is replaced, not merged');
select pg_temp.act(pg_temp.uid(3));
select throws_ok(format($$select public.set_manual_ranks(%L, 'playoff', '[]')$$, pg_temp.lid(17)), '42501', 'not_league_admin', 'a viewer cannot set the playoff tie order');
select pg_temp.act(pg_temp.uid(4));
select throws_ok(format($$select public.set_manual_ranks(%L, 'playoff', '[]')$$, pg_temp.lid(17)), '42501', 'not_league_admin', 'a stranger cannot');
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.set_manual_ranks(%L, 'playoff', '[{"team_id":"%s","rank":1}]')$$, pg_temp.lid(17), pg_temp.tid(5,1)), '23514', 'ranks_invalid', 'a team of another league is refused');
select throws_ok(format($$select public.set_manual_ranks(%L, 'playoff', '[{"team_id":"%s","rank":1},{"team_id":"%s","rank":2}]')$$, pg_temp.lid(17), pg_temp.tid(17,1), pg_temp.tid(17,1)), '23514', 'ranks_invalid', 'a team twice is refused');
select throws_ok(format($$select public.set_manual_ranks(%L, 'playoff', '[]')$$, pg_temp.lid(5)), '23514', 'ranks_invalid', 'scope playoff is for a league playoff, not a tournament');
select throws_ok(format($$select public.set_manual_ranks(%L, 'playoff', '[]')$$, pg_temp.lid(13)), '42501', 'stage_not_ready', 'a league without a playoff stage has no tie order');
select throws_ok(format($$select public.set_manual_ranks(%L, 'group', '[]')$$, pg_temp.lid(17)), '42501', 'stage_not_ready', 'scope group needs groups');
select is(public.set_manual_ranks(pg_temp.lid(17), 'playoff', format('[{"team_id":"%s","rank":null}]', pg_temp.tid(17,1))::jsonb), 0, 'a null rank leaves a team out: the list is empty');
select is((select playoff_tie_order from public.league_stages where league_id = pg_temp.lid(17) and kind = 'knockout'), null, 'and the stored order is cleared');

-- X35: a configured playoff without a bracket does not stop the regular schedule
select is((select success from public.generate_league_schedule(pg_temp.lid(17), '[]')), true, 'X35: generate_league_schedule works while the playoff bracket does not exist');
-- X8: a FINISHED tournament cannot be reconfigured
alter table public.leagues disable trigger guard_tournament_start;  -- a fixture only (lid(21) is undrawn)
update public.leagues set status = 'FINISHED', finished_at = now() + interval '40 days' where id = pg_temp.lid(21);
alter table public.leagues enable trigger guard_tournament_start;
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"courts":3}')$$, pg_temp.lid(21)), '42501', 'league_state_forbids_stage', 'X8: configure_stage on a FINISHED tournament is refused');

--
-- 8b. a client cannot insert a match without a stage into a tournament (the draw must stay possible)
--
select pg_temp.act(pg_temp.uid(1));
set local role authenticated;
select throws_ok(format($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values (%L, %L, %L, now())$$, pg_temp.lid(14), pg_temp.tid(14,1), pg_temp.tid(14,2)),
  '42501', 'use_tournament_rpc', 'the owner cannot insert a stage-less match into an undrawn groups_knockout tournament');
reset role;
select is((select status::text from public.leagues where id = pg_temp.lid(14)), 'PLANNED', 'the tournament stays PLANNED');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":1,"best_next_placed":0}')$$, pg_temp.lid(14)), 'the knockout stage is configured');
select lives_ok(format($$select public.draw_groups(%L, 2)$$, pg_temp.lid(14)), 'and the draw still works');
set local role authenticated;
select lives_ok(format($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values (%L, %L, %L, now())$$, pg_temp.lid(13), pg_temp.tid(13,1), pg_temp.tid(13,2)),
  'a league-format insert by the owner keeps working');
reset role;

-- M9: the guard covers the knockout format too (not only groups_knockout)
select pg_temp.act(pg_temp.uid(1));
set local role authenticated;
select throws_ok(format($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values (%L, %L, %L, now())$$, pg_temp.lid(18), pg_temp.tid(18,1), pg_temp.tid(18,2)),
  '42501', 'use_tournament_rpc', 'M9: the owner cannot insert a stage-less match into an undrawn knockout tournament either');
reset role;

--
-- 8c. a league with a playoff bracket: a client cannot insert a stage-less match (the regular table is frozen, like generate_league_schedule)
--
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score)
select pg_temp.lid(25), pg_temp.tid(25, a), pg_temp.tid(25, b), now(), 'FINISHED', 3, 0 from generate_series(1, 5) a, generate_series(1, 5) b where a < b;
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":2,"third_place_match":false,"auto_generate":false}')$$, pg_temp.lid(25)), 'a playoff of 2 is configured');
select ok((select generated_at is not null from public.league_stages where league_id = pg_temp.lid(25) and kind = 'knockout'), 'and its bracket is built at once (S157: the regular season is fully played)');
set local role authenticated;
select throws_ok(format($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values (%L, %L, %L, now())$$, pg_temp.lid(25), pg_temp.tid(25,1), pg_temp.tid(25,2)),
  '42501', 'group_stage_locked', 'the owner cannot insert a stage-less match into a league whose playoff bracket exists');
reset role;
select lives_ok(format($$select public.delete_bracket(%L)$$, pg_temp.lid(25)), 'the bracket is deleted again');
set local role authenticated;
select lives_ok(format($$insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values (%L, %L, %L, now())$$, pg_temp.lid(25), pg_temp.tid(25,1), pg_temp.tid(25,2)),
  'and the insert works again');
reset role;

--
-- 8d. a tournament leaves PLANNED only when its first stage is drawn and its first matches exist (review probe: an owner transition of
--     an undrawn tournament left it stuck, the draw was refused for good)
--
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":2,"best_next_placed":0}')$$, pg_temp.lid(23)), 'the knockout stage of the undrawn tournament is configured');
set local role authenticated;
select throws_ok(format($$select * from public.transition_league_status_safe(%L, (select version from public.leagues where id = %L), 'STARTED')$$, pg_temp.lid(23), pg_temp.lid(23)),
  '42501', 'stage_not_ready', 'the owner cannot start an undrawn tournament with transition_league_status_safe');
select throws_ok(format($$update public.leagues set status = 'STARTED' where id = %L$$, pg_temp.lid(23)),
  '42501', 'stage_not_ready', 'nor with a direct update of leagues.status');
select throws_ok(format($$update public.leagues set status = 'FINISHED' where id = %L$$, pg_temp.lid(23)),
  '42501', 'stage_not_ready', 'nor finish it');
reset role;
select is((select status::text from public.leagues where id = pg_temp.lid(23)), 'PLANNED', 'the tournament is still PLANNED');
select lives_ok(format($$select public.draw_groups(%L, 2)$$, pg_temp.lid(23)), 'and the draw still works');
select public.transition_planned_leagues_to_started();
select is((select status::text from public.leagues where id = pg_temp.lid(23)), 'PLANNED', 'a drawn tournament without a group schedule is not started by the cron');
select throws_ok(format($$select * from public.transition_league_status_safe(%L, (select version from public.leagues where id = %L), 'STARTED')$$, pg_temp.lid(23), pg_temp.lid(23)),
  '42501', 'stage_not_ready', 'nor by hand');
select lives_ok(format($$select public.generate_group_schedule(%L, %L::jsonb)$$, pg_temp.lid(23),
  (select jsonb_build_array(jsonb_build_object('group_id', g.id, 'home_team_id', t1.team_id, 'away_team_id', t2.team_id, 'scheduled_at', '2027-03-01T10:00:00Z'))
   from public.league_groups g join public.league_stages s on s.id = g.stage_id and s.league_id = pg_temp.lid(23)
   cross join lateral (select team_id from public.league_group_teams where group_id = g.id order by team_id limit 1) t1
   cross join lateral (select team_id from public.league_group_teams where group_id = g.id order by team_id offset 1 limit 1) t2
   order by g.position limit 1)::text), 'the group schedule is generated');
select is((select status::text from public.leagues where id = pg_temp.lid(23)), 'STARTED', 'a drawn and scheduled tournament starts by the S132 rule (start date reached, 4 teams, a match)');

-- a stage-less match injected by a privileged writer (the client guard does not apply to postgres) must not start an undrawn tournament
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at) values (pg_temp.lid(24), pg_temp.tid(24,1), pg_temp.tid(24,2), now());
select is((select status::text from public.leagues where id = pg_temp.lid(24)), 'PLANNED', 'the match trigger does not start an undrawn tournament');
select public.transition_planned_leagues_to_started();
select is((select status::text from public.leagues where id = pg_temp.lid(24)), 'PLANNED', 'nor does the S132 cron');
select throws_ok(format($$update public.leagues set status = 'STARTED' where id = %L$$, pg_temp.lid(24)), '42501', 'stage_not_ready', 'and a direct update is refused for every writer');
select lives_ok(format($$update public.leagues set name = 'renamed' where id = %L$$, pg_temp.lid(24)), 'a change that is not a status change is not guarded');
-- a knockout with the seeding drawn but no bracket is not ready either
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{}')$$, pg_temp.lid(26)), 'the knockout stage of league 26 is configured');
select lives_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(26)), 'and its seeding drawn');
select public.transition_planned_leagues_to_started();
select is((select status::text from public.leagues where id = pg_temp.lid(26)), 'PLANNED', 'a drawn knockout without a bracket is not started by the cron');
select throws_ok(format($$update public.leagues set status = 'STARTED' where id = %L$$, pg_temp.lid(26)), '42501', 'stage_not_ready', 'and a direct update is refused');
select is((select status::text from public.leagues where id = pg_temp.lid(13)), 'PLANNED', 'a league of the league format is not affected (still PLANNED)');
select lives_ok(format($$update public.leagues set status = 'STARTED' where id = %L$$, pg_temp.lid(13)), 'and a plain league can still be started');

--
-- 9. undo and cascade
--
select pg_temp.finish(pg_temp.node_match_of(7, 1, 1));
select throws_ok(format($$select public.delete_bracket(%L)$$, pg_temp.lid(7)), '42501', 'knockout_started', 'N25: delete_bracket is refused for a FINISHED knockout match that never started');
select pg_temp.act(pg_temp.uid(1));
set local role authenticated;
select lives_ok(format($$delete from public.leagues where id = %L$$, pg_temp.lid(6)), 'N31: the owner deletes a league with a bracket (the cascade passes the stage match guard)');
reset role;
select is((select count(*)::int from public.matches where league_id = pg_temp.lid(6)), 0, 'with its matches');

select * from finish();
rollback;
