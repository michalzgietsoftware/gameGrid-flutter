-- S151: advancement (migration 20261231100300): 5 team knockout with byes and third place, an 8 team bracket with corrections and
-- locks, an approved referee proposal, a league playoff (STARTED until the playoff final), a playoff added to a FINISHED league,
-- match rules per stage, and the client guard on stage matches. Runs as postgres with claims (auth.uid()), rolls back.
begin;
create extension if not exists pgtap with schema extensions;
-- test helpers (pg_temp): ids, actors, a bracket builder in the shape of S148
create function pg_temp.uid(n int) returns uuid language sql as $$ select ('51000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.lid(k int) returns uuid language sql as $$ select ('5110' || lpad(k::text, 4, '0') || '-0000-0000-0000-000000000000')::uuid $$;
create function pg_temp.tid(k int, n int) returns uuid language sql as $$ select ('5120' || lpad(k::text, 4, '0') || '-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;

-- acts as a user at the SQL level only (the RPCs read auth.uid() from the claims); the role stays postgres
create function pg_temp.act(p_uid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
end $$;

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

-- the S148 shape of a bracket: a round 2 side fed by a round 1 bye node already carries the source and the team id of that bye team
-- (S148: "Round-1 bye nodes carry no match; their team is already placed in the round-2 node")
create function pg_temp.s148(p_nodes jsonb) returns jsonb language plpgsql as $$
declare
  res jsonb := p_nodes; n jsonb; f jsonb; side text; fpos int; idx int;
begin
  for n in select e from jsonb_array_elements(p_nodes) e where (e ->> 'round')::int = 2 and e ->> 'kind' = 'main' loop
    foreach side in array array['home', 'away'] loop
      fpos := case when side = 'home' then 2 * (n ->> 'position')::int - 1 else 2 * (n ->> 'position')::int end;
      select e into f from jsonb_array_elements(p_nodes) e where (e ->> 'round')::int = 1 and (e ->> 'position')::int = fpos and e ->> 'kind' = 'main';
      if f ->> 'home_source' = 'bye' or f ->> 'away_source' = 'bye' then
        select o - 1 into idx from jsonb_array_elements(res) with ordinality t(e, o)
          where (e ->> 'round')::int = 2 and (e ->> 'position')::int = (n ->> 'position')::int and e ->> 'kind' = 'main';
        res := jsonb_set(res, array[idx::text, side || '_source'], case when f ->> 'home_source' = 'bye' then f -> 'away_source' else f -> 'home_source' end);
        res := jsonb_set(res, array[idx::text, side || '_team_id'], case when f ->> 'home_source' = 'bye' then f -> 'away_team_id' else f -> 'home_team_id' end);
      end if;
    end loop;
  end loop;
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
create function pg_temp.mk_league(k int, p_format text, p_teams int, p_status text default 'PLANNED', p_days int default -5) returns void language plpgsql as $$
begin
  insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, status, format)
  values (pg_temp.lid(k), 'S151 L' || k, '2026', pg_temp.uid(1), now() + make_interval(days => p_days), pg_temp.uid(1), pg_temp.uid(1), p_status::public.league_status, p_format::public.competition_format);
  insert into public.league_members (league_id, user_id, role) values (pg_temp.lid(k), pg_temp.uid(2), 'admin');
  insert into public.teams (id, league_id, name) select pg_temp.tid(k, n), pg_temp.lid(k), 'T' || k || '-' || lpad(n::text, 2, '0') from generate_series(1, p_teams) n;
end $$;
create function pg_temp.node_match(k int, p_round int, p_pos int, p_kind text default 'main') returns uuid language sql as $$
  select n.match_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id
  where s.league_id = pg_temp.lid(k) and n.round = p_round and n.position = p_pos and n.kind = p_kind $$;
create function pg_temp.node_teams(k int, p_round int, p_pos int, p_kind text default 'main') returns text language sql as $$
  select coalesce(n.home_team_id::text, '-') || '/' || coalesce(n.away_team_id::text, '-') from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id
  where s.league_id = pg_temp.lid(k) and n.round = p_round and n.position = p_pos and n.kind = p_kind $$;
create function pg_temp.status_of(k int) returns text language sql as $$ select status::text from public.leagues where id = pg_temp.lid(k) $$;
create function pg_temp.corr(p_match uuid, p_home_wins boolean) returns void language sql as $$
  select public.correct_match_result(p_match, case when p_home_wins then 3 else 0 end::smallint, case when p_home_wins then 0 else 3 end::smallint,
    case when p_home_wins then '{"sets":[{"home":25,"away":10},{"home":25,"away":10},{"home":25,"away":10}]}' else '{"sets":[{"home":10,"away":25},{"home":10,"away":25},{"home":10,"away":25}]}' end::jsonb, 'fix') $$;

insert into auth.users (id, email) values
  (pg_temp.uid(1), 's151a-owner@test.io'), (pg_temp.uid(2), 's151a-admin@test.io'), (pg_temp.uid(5), 's151a-referee@test.io');
select pg_temp.mk_league(1, 'knockout', 5);
select pg_temp.mk_league(2, 'knockout', 5);
select pg_temp.mk_league(3, 'knockout', 8);
select pg_temp.mk_league(4, 'knockout', 4);
select pg_temp.mk_league(5, 'league', 4);
select pg_temp.mk_league(6, 'league', 4);
select pg_temp.mk_league(7, 'groups_knockout', 6);
select pg_temp.mk_league(8, 'league', 4);
select pg_temp.mk_league(9, 'league', 4);
select pg_temp.mk_league(10, 'knockout', 4);
select pg_temp.mk_league(11, 'knockout', 8);
select pg_temp.mk_league(12, 'league', 4);
select pg_temp.mk_league(13, 'knockout', 5);
select pg_temp.mk_league(14, 'league', 4);
select pg_temp.mk_league(15, 'league', 4);

select plan(121);

--
-- A. 5 teams, third place on: byes resolved at generation, matches appear when both teams are known
--
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(1), 'knockout', '{}');
select lives_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(1)), 'seeding drawn (5 teams)');
select is(public.generate_bracket(pg_temp.lid(1), pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(1)))) - 'stage_id', '{"byes": 3, "nodes": 8, "matches": 2}'::jsonb, '5 teams: bracket of 8, 3 byes, 7 main nodes and the third place node, 2 matches exist at once');
select is((select count(*)::int from public.matches m join public.bracket_nodes n on n.match_id = m.id where n.round = 1 and n.stage_id = (select id from public.league_stages where league_id = pg_temp.lid(1))), 1, 'one round 1 match (seed 4 against seed 5)');
select isnt(pg_temp.node_match(1, 2, 2), null, 'the round 2 match of the two bye winners exists at once');
select is(pg_temp.node_match(1, 2, 1), null, 'the other round 2 node waits for the round 1 winner');
select is(pg_temp.node_match(1, 3, 1), null, 'no final yet');
select is(pg_temp.status_of(1), 'STARTED', 'the knockout league is STARTED with its round 1 matches (start date reached)');
select is((select count(*)::int from public.bracket_nodes n where n.winner_team_id is not null and n.stage_id = (select id from public.league_stages where league_id = pg_temp.lid(1))), 3, 'the three bye nodes have their winner');
select is((select (stage_id is not null and group_id is null)::text from public.matches where id = pg_temp.node_match(1, 2, 2)), 'true', 'a created match has the knockout stage and no group');
select pg_temp.act(null);
select pg_temp.finish(pg_temp.node_match(1, 1, 2));
select is(pg_temp.node_teams(1, 2, 1), (pg_temp.seed_order(pg_temp.lid(1)))[1] || '/' || (pg_temp.seed_order(pg_temp.lid(1)))[4], 'the round 1 winner (seed 4, home) joins seed 1 in the next node');
select isnt(pg_temp.node_match(1, 2, 1), null, 'and the match of that node is created');
select is((select (home_team_id::text || '/' || away_team_id::text) from public.matches where id = pg_temp.node_match(1, 2, 1)), pg_temp.node_teams(1, 2, 1), 'the match carries the node teams');
select pg_temp.finish(pg_temp.node_match(1, 2, 1));
select is(pg_temp.node_match(1, 3, 1), null, 'one semifinal is not enough for the final');
select pg_temp.finish(pg_temp.node_match(1, 2, 2));
select isnt(pg_temp.node_match(1, 3, 1), null, 'both semifinals finished: the final exists');
select isnt(pg_temp.node_match(1, 3, 1, 'third_place'), null, 'and the third place match');
select is((select home_team_id from public.matches where id = pg_temp.node_match(1, 3, 1, 'third_place')), (select away_team_id from public.matches where id = pg_temp.node_match(1, 2, 1)), 'the first semifinal loser is the home team of the third place match');
select pg_temp.finish(pg_temp.node_match(1, 3, 1));
select is(pg_temp.status_of(1), 'STARTED', 'the final is finished, the third place match is not: the league waits');
select pg_temp.finish(pg_temp.node_match(1, 3, 1, 'third_place'));
select is(pg_temp.status_of(1), 'FINISHED', 'the league finishes with the third place match');
select isnt((select finished_at from public.leagues where id = pg_temp.lid(1)), null, 'finished_at is set');

-- third place off
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"third_place_match":false}')$$, pg_temp.lid(2)), 'third place switched off before the draw');
select lives_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(2)), 'seeding drawn');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(2), pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(2)), true)::text), '23514', 'bracket_invalid', 'a third place node is refused when the match is off');
select is(public.generate_bracket(pg_temp.lid(2), pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(2)), false)) ->> 'nodes', '7', 'seven nodes without third place');
select pg_temp.act(null);
select pg_temp.finish(pg_temp.node_match(2, 1, 2));
select pg_temp.finish(pg_temp.node_match(2, 2, 1));
select pg_temp.finish(pg_temp.node_match(2, 2, 2));
select is(pg_temp.status_of(2), 'STARTED', 'the final exists but is not finished');
select pg_temp.finish(pg_temp.node_match(2, 3, 1));
select is(pg_temp.status_of(2), 'FINISHED', 'without third place the final finishes the league');

--
-- B. 8 teams: correction before and after the next match starts
--
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(3), 'knockout', '{}');
select public.draw_seeding(pg_temp.lid(3));
select is(public.generate_bracket(pg_temp.lid(3), pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(3)))) ->> 'matches', '4', '8 teams: four quarterfinals');
select pg_temp.act(null);
select pg_temp.finish(pg_temp.node_match(3, 1, 1), true);
select pg_temp.finish(pg_temp.node_match(3, 1, 2), true);
select isnt(pg_temp.node_match(3, 2, 1), null, 'the first semifinal exists');
create temp table sf1 as select pg_temp.node_match(3, 2, 1) as id, (select home_team_id from public.matches where id = pg_temp.node_match(3, 1, 1)) as qf1_home, (select away_team_id from public.matches where id = pg_temp.node_match(3, 1, 1)) as qf1_away;
grant all on sf1 to public;
select is((select home_team_id from public.matches m, sf1 where m.id = sf1.id), (select qf1_home from sf1), 'semifinal home team = quarterfinal 1 winner (home)');
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select pg_temp.corr(%L, false)$$, pg_temp.node_match(3, 1, 1)), 'quarterfinal 1 is corrected before the semifinal starts');
select is((select home_team_id from public.matches m, sf1 where m.id = sf1.id), (select qf1_away from sf1), 'the semifinal match has the other team now');
select is(pg_temp.node_match(3, 2, 1), (select id from sf1), 'and it is the same match (id kept)');
select is((select winner_team_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(3) and n.round = 1 and n.position = 1), (select qf1_away from sf1), 'the node winner follows the correction');
select pg_temp.act(null);
select set_config('app.referee_rpc', 'on', true);
update public.matches set started_at = now() where id = (select id from sf1);
select set_config('app.referee_rpc', 'off', true);
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select pg_temp.corr(%L, true)$$, pg_temp.node_match(3, 1, 1)), '42501', 'knockout_result_locked', 'quarterfinal 1 cannot be corrected once the semifinal started');
select throws_ok(format($$select pg_temp.corr(%L, false)$$, pg_temp.node_match(3, 1, 2)), '42501', 'knockout_result_locked', 'quarterfinal 2 feeds the same semifinal: locked too');
select pg_temp.act(null);
-- the other half: a correction after a semifinal result swaps the final and the third place match
select pg_temp.finish(pg_temp.node_match(3, 1, 3), true);
select pg_temp.finish(pg_temp.node_match(3, 1, 4), true);
select pg_temp.finish(pg_temp.node_match(3, 2, 2), true);
select is(pg_temp.node_match(3, 3, 1), null, 'the final waits for the first semifinal (started, not finished)');
select pg_temp.act(pg_temp.uid(1));
select is((select away_team_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(3) and n.round = 3 and n.kind = 'main'), (select home_team_id from public.matches where id = pg_temp.node_match(3, 2, 2)), 'before the correction the final node holds the semifinal 2 winner (home)');
select lives_ok(format($$select pg_temp.corr(%L, false)$$, pg_temp.node_match(3, 2, 2)), 'semifinal 2 is corrected while nothing after it exists');
select is((select away_team_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(3) and n.round = 3 and n.kind = 'main'), (select away_team_id from public.matches where id = pg_temp.node_match(3, 2, 2)), 'the final node holds the other semifinal 2 team after the correction');
select is((select away_team_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(3) and n.kind = 'third_place'), (select home_team_id from public.matches where id = pg_temp.node_match(3, 2, 2)), 'and the third place node the semifinal loser, swapped with it');
select pg_temp.act(null);

--
-- C. approved referee proposal advances like an owner entry (4 teams)
--
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(4), 'knockout', '{}');
select public.draw_seeding(pg_temp.lid(4));
select public.generate_bracket(pg_temp.lid(4), pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(4))));
select pg_temp.act(null);
insert into public.user_capabilities (user_id, capability) values (pg_temp.uid(5), 'referee');
insert into public.match_referees (match_id, referee_user_id, assigned_by, source, status)
  values (pg_temp.node_match(4, 1, 1), pg_temp.uid(5), pg_temp.uid(1), 'owner', 'confirmed');
select pg_temp.act(pg_temp.uid(5));
select lives_ok(format($$select public.start_match(%L, true)$$, pg_temp.node_match(4, 1, 1)), 'the referee starts the semifinal');
select is(public.submit_match_result(pg_temp.node_match(4, 1, 1), 3::smallint, 0::smallint, '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb) ->> 'status', 'pending_approval', 'the referee proposes 3:0');
select is(pg_temp.node_match(4, 2, 1), null, 'the proposal alone advances nothing');
select pg_temp.act(pg_temp.uid(2));
select lives_ok(format($$select public.approve_match_result(%L)$$, pg_temp.node_match(4, 1, 1)), 'the admin approves it');
select pg_temp.act(null);
select is((select status::text from public.matches where id = pg_temp.node_match(4, 1, 1)), 'FINISHED', 'the match is FINISHED');
select is((select winner_team_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(4) and n.round = 1 and n.position = 1),
  (select home_team_id from public.matches where id = pg_temp.node_match(4, 1, 1)), 'the winner is stored on the node');
select is((select home_team_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(4) and n.round = 2 and n.position = 1 and n.kind = 'main'),
  (select home_team_id from public.matches where id = pg_temp.node_match(4, 1, 1)), 'and sits in the final, like an owner entry');
select is((select home_team_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(4) and n.kind = 'third_place'),
  (select away_team_id from public.matches where id = pg_temp.node_match(4, 1, 1)), 'the loser sits in the third place node');

--
-- D. league with a playoff: stays STARTED after the last regular match, finishes after the playoff final
--
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at)
select pg_temp.lid(5), pg_temp.tid(5, a), pg_temp.tid(5, b), now() from generate_series(1, 4) a, generate_series(1, 4) b where a < b;
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(5) and id <> (select id from public.matches where league_id = pg_temp.lid(5) order by id limit 1);
select is(pg_temp.status_of(5), 'STARTED', 'the regular season is nearly over');
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":4,"auto_generate":false}')$$, pg_temp.lid(5)), 'a playoff for 4 teams is configured in a STARTED league');
select pg_temp.act(null);
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(5) and status = 'SCHEDULED';
select is(pg_temp.status_of(5), 'STARTED', 'the league stays STARTED after its last regular match');
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(5), pg_temp.mk_bracket(array[pg_temp.tid(5,1), pg_temp.tid(5,2), pg_temp.tid(5,3)], true, 'table')::text), '23514', 'bracket_invalid', 'a playoff bracket must hold the 4 qualifiers');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(5),
  jsonb_set(pg_temp.mk_bracket(array[pg_temp.tid(5,1), pg_temp.tid(5,2), pg_temp.tid(5,3), pg_temp.tid(5,4)], true, 'table'), '{1,away_source}', '"table:1"')::text),
  '23514', 'bracket_invalid', 'a playoff place used twice (table:1 twice) is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(5),
  jsonb_set(pg_temp.mk_bracket(array[pg_temp.tid(5,1), pg_temp.tid(5,2), pg_temp.tid(5,3), pg_temp.tid(5,4)], true, 'table'), '{1,away_source}', '"table:5"')::text),
  '23514', 'bracket_invalid', 'a playoff place above the number of qualifiers (table:5 of 4) is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(5),
  jsonb_set(pg_temp.mk_bracket(array[pg_temp.tid(5,1), pg_temp.tid(5,2), pg_temp.tid(5,3), pg_temp.tid(5,4)], true, 'table'), '{1,away_source}', '"table:99999999999"')::text),
  '23514', 'bracket_invalid', 'an oversized playoff place is bracket_invalid, not a cast error');
select is(public.set_manual_ranks(pg_temp.lid(5), 'playoff', format('[{"team_id":"%s","rank":1}]', pg_temp.tid(5,2))::jsonb), 1, 'the playoff tie order is stored before the bracket exists');
select is(public.generate_bracket(pg_temp.lid(5), pg_temp.mk_bracket(array[pg_temp.tid(5,1), pg_temp.tid(5,2), pg_temp.tid(5,3), pg_temp.tid(5,4)], true, 'table')) ->> 'matches', '2', 'the playoff bracket: two semifinals');
select throws_ok(format($$select public.set_manual_ranks(%L, 'playoff', '[]')$$, pg_temp.lid(5)), '42501', 'group_stage_locked', 'the playoff tie order is locked once the bracket exists');
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":4,"auto_generate":false}')$$, pg_temp.lid(5)), '42501', 'league_state_forbids_stage', 'N15: the playoff stage is fixed once its bracket exists');
select is((select count(*)::int from public.matches where league_id = pg_temp.lid(5) and stage_id is not null), 2, 'the playoff matches carry the stage');
select throws_ok(format($$select pg_temp.corr(%L, false)$$, (select id from public.matches where league_id = pg_temp.lid(5) and stage_id is null order by id limit 1)), '42501', 'group_stage_locked', 'a regular result is locked once the playoff bracket exists');
select throws_ok(format($$select * from public.generate_league_schedule(%L, '[]')$$, pg_temp.lid(5)), '42501', 'group_stage_locked', 'generate_league_schedule is refused once the playoff bracket exists');
select is((select count(*)::int from public.matches where league_id = pg_temp.lid(5) and stage_id is not null), 2, 'and the playoff matches are untouched');
select pg_temp.act(null);
select pg_temp.finish(pg_temp.node_match(5, 1, 1));
select pg_temp.finish(pg_temp.node_match(5, 1, 2));
select pg_temp.finish(pg_temp.node_match(5, 2, 1));
select is(pg_temp.status_of(5), 'STARTED', 'the playoff final is finished, the third place match is not');
select pg_temp.finish(pg_temp.node_match(5, 2, 1, 'third_place'));
select is(pg_temp.status_of(5), 'FINISHED', 'the league finishes after the playoff');
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.remove_stage(%L, 'knockout')$$, pg_temp.lid(5)), '42501', 'stage_in_use', 'a playoff with finished matches cannot be removed');
select pg_temp.act(null);

--
-- E. a playoff added to a FINISHED league
--
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at)
select pg_temp.lid(6), pg_temp.tid(6, a), pg_temp.tid(6, b), now() from generate_series(1, 4) a, generate_series(1, 4) b where a < b;
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(6);
select is(pg_temp.status_of(6), 'FINISHED', 'a league whose matches are all finished is FINISHED');
create temp table old_finish as select finished_at as at from public.leagues where id = pg_temp.lid(6);
grant all on old_finish to public;
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":4,"auto_generate":false}')$$, pg_temp.lid(6)), 'the owner adds a playoff to the FINISHED league');
select is(pg_temp.status_of(6), 'STARTED', 'the league is STARTED again');
select is((select finished_at from public.leagues where id = pg_temp.lid(6)), null, 'finished_at is cleared');
select is((select finished_at_before_playoff from public.league_stages where league_id = pg_temp.lid(6)), (select at from old_finish), 'the old finished_at is stored on the stage');
select lives_ok(format($$select public.remove_stage(%L, 'knockout')$$, pg_temp.lid(6)), 'the playoff is removed before a playoff match started');
select is(pg_temp.status_of(6), 'FINISHED', 'the league is FINISHED again');
select is((select finished_at from public.leagues where id = pg_temp.lid(6)), (select at from old_finish), 'with its old finished_at');
update public.leagues set archived_at = now() where id = pg_temp.lid(6);
select throws_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":4,"auto_generate":false}')$$, pg_temp.lid(6)), '42501', 'league_state_forbids_stage', 'an archived league is refused');
select pg_temp.act(null);

--
-- F. match rules follow the stage (groups_knockout, 6 teams, 2 groups, one qualifier each: a final)
--
update public.leagues set match_rules = '{"format_version":1,"sets_to_win":2}' where id = pg_temp.lid(7);
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'groups', '{"match_rules":{"format_version":1,"sets_to_win":3}}')$$, pg_temp.lid(7)), 'the groups stage overrides the league rules (best of 5)');
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"qualifiers_per_group":1,"third_place_match":false,"match_rules":{"format_version":1,"sets_to_win":3}}')$$, pg_temp.lid(7)), 'the knockout stage overrides them too');
select public.draw_groups(pg_temp.lid(7), 2);
select public.generate_group_schedule(pg_temp.lid(7), (select jsonb_agg(jsonb_build_object('group_id', a.group_id, 'home_team_id', a.team_id, 'away_team_id', b.team_id, 'scheduled_at', now()))
  from public.league_group_teams a join public.league_group_teams b on a.group_id = b.group_id and a.team_id < b.team_id join public.league_groups g on g.id = a.group_id join public.league_stages s on s.id = g.stage_id where s.league_id = pg_temp.lid(7)));
select pg_temp.act(null);
select is(public.effective_match_rules((select id from public.matches where league_id = pg_temp.lid(7) limit 1)) ->> 'sets_to_win', '3', 'a group match uses the groups stage override');
select throws_ok(format($$update public.matches set status = 'FINISHED', home_score = 2, away_score = 0 where id = %L$$, (select id from public.matches where league_id = pg_temp.lid(7) limit 1)), 'P0001', null, 'a group result of 2:0 is refused under best of 5');
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(7);
select pg_temp.act(pg_temp.uid(1));
create temp table finalists as select row_number() over (order by g.position) n, (select gt.team_id from public.league_group_teams gt where gt.group_id = g.id order by gt.team_id limit 1) team_id
  from public.league_groups g join public.league_stages s on s.id = g.stage_id where s.league_id = pg_temp.lid(7);
grant all on finalists to public;
select is(public.generate_bracket(pg_temp.lid(7), pg_temp.mk_bracket((select array_agg(team_id order by n) from finalists), false)) ->> 'matches', '1', 'one group winner per group: a single final');
select pg_temp.act(null);
select is(public.effective_match_rules(pg_temp.node_match(7, 1, 1)) ->> 'sets_to_win', '3', 'the match created by the bracket uses the knockout stage rules');
select throws_ok(format($$update public.matches set status = 'FINISHED', home_score = 2, away_score = 0 where id = %L$$, pg_temp.node_match(7, 1, 1)), 'P0001', null, 'a knockout result of 2:0 is refused under the knockout rules');
select throws_ok(format($$update public.matches set status = 'FINISHED' where id = %L$$, pg_temp.node_match(7, 1, 1)), '23514', 'knockout_result_invalid', 'a knockout match finished without a winner is refused');
select pg_temp.finish(pg_temp.node_match(7, 1, 1));
select is(pg_temp.status_of(7), 'FINISHED', 'the final finishes the tournament');

--
-- G. clients cannot delete or re-team a stage match
--
select pg_temp.act(pg_temp.uid(1));
set local role authenticated;
select throws_ok(format($$delete from public.matches where id = %L$$, pg_temp.node_match(4, 1, 2)), '42501', 'stage_match_protected', 'the owner cannot delete a knockout match through the API');
select throws_ok(format($$update public.matches set home_team_id = away_team_id where id = %L$$, pg_temp.node_match(4, 1, 2)), '42501', 'stage_match_protected', 'nor change its teams');
reset role;
select is((select count(*)::int from public.matches where id = pg_temp.node_match(4, 1, 2)), 1, 'the match is still there');

--
-- H. a playoff of 3 (third place on, the default): no third place node (one semifinal loser only), the final finishes the league
--
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at)
select pg_temp.lid(8), pg_temp.tid(8, a), pg_temp.tid(8, b), now() from generate_series(1, 4) a, generate_series(1, 4) b where a < b;
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(8) and id <> (select id from public.matches where league_id = pg_temp.lid(8) order by id limit 1);
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":3,"auto_generate":false}')$$, pg_temp.lid(8)), 'a playoff for 3 teams is configured');
select pg_temp.act(null);
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(8) and status = 'SCHEDULED' and stage_id is null;
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(8),
  jsonb_set(jsonb_set(jsonb_set(jsonb_set(pg_temp.mk_bracket(array[pg_temp.tid(8,1), pg_temp.tid(8,2), pg_temp.tid(8,3)], true, 'table'),
    '{0,away_source}', '"table:3"'), '{0,away_team_id}', to_jsonb(pg_temp.tid(8,3))), '{1,away_source}', '"bye"'), '{1,away_team_id}', 'null')::text),
  '23514', 'bracket_invalid', 'M17: the bye of a 3 team playoff against table:2 (not the top place) is refused');
-- X28: the bye on the home side against table:2
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(8),
  jsonb_set(jsonb_set(jsonb_set(jsonb_set(jsonb_set(jsonb_set(pg_temp.mk_bracket(array[pg_temp.tid(8,1), pg_temp.tid(8,2), pg_temp.tid(8,3)], true, 'table'),
    '{0,away_source}', '"table:3"'), '{0,away_team_id}', to_jsonb(pg_temp.tid(8,3))),
    '{1,home_source}', '"bye"'), '{1,home_team_id}', 'null'),
    '{1,away_source}', '"table:2"'), '{1,away_team_id}', to_jsonb(pg_temp.tid(8,2)))::text),
  '23514', 'bracket_invalid', 'X28: a home bye against table:2 (not the top place) is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(8), pg_temp.mk_bracket(array[pg_temp.tid(8,1), pg_temp.tid(8,2), pg_temp.tid(8,3)], true, 'table', true)::text),
  '23514', 'bracket_invalid', 'a third place node for 3 qualifiers is refused (one semifinal loser only)');
select lives_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(8), pg_temp.mk_bracket(array[pg_temp.tid(8,1), pg_temp.tid(8,2), pg_temp.tid(8,3)], true, 'table')::text), 'the 3 team playoff bracket (one bye, third place on, no third place node) is accepted');
select is((select count(*)::int from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(8) and n.kind = 'third_place'), 0, 'it has no third place node');
select pg_temp.act(null);
select pg_temp.finish(pg_temp.node_match(8, 1, 2));
select pg_temp.finish(pg_temp.node_match(8, 2, 1));
select is(pg_temp.status_of(8), 'FINISHED', 'a 3 team playoff finishes after its final');

--
-- I. removing a playoff after the last regular match restores the S71 status
--
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at)
select pg_temp.lid(9), pg_temp.tid(9, a), pg_temp.tid(9, b), now() from generate_series(1, 4) a, generate_series(1, 4) b where a < b;
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(9) and id <> (select id from public.matches where league_id = pg_temp.lid(9) order by id limit 1);
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(9), 'knockout', '{"playoff_qualifiers":4,"auto_generate":false}');
select pg_temp.act(null);
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(9) and status = 'SCHEDULED';
select is(pg_temp.status_of(9), 'STARTED', 'the league waits for the playoff');
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(9),
  jsonb_set(jsonb_set(jsonb_set(jsonb_set(pg_temp.mk_bracket(array[pg_temp.tid(9,1), pg_temp.tid(9,2), pg_temp.tid(9,3), pg_temp.tid(9,4)], true, 'table'),
    '{0,away_source}', '"table:2"'), '{0,away_team_id}', to_jsonb(pg_temp.tid(9,2))), '{1,home_source}', '"table:4"'), '{1,home_team_id}', to_jsonb(pg_temp.tid(9,4)))::text),
  '23514', 'bracket_invalid', 'table:1 against table:2 in round 1 is refused (standard positions, like seed:n)');
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.remove_stage(%L, 'knockout')$$, pg_temp.lid(9)), 'the playoff is removed');
select pg_temp.act(null);
select is(pg_temp.status_of(9), 'FINISHED', 'the league is FINISHED again: every regular match is finished');
select isnt((select finished_at from public.leagues where id = pg_temp.lid(9)), null, 'with a finished_at');

--
-- J. a correction that changes only the set scores, and a third place match that started first (locks)
--
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(10), 'knockout', '{}');
select public.draw_seeding(pg_temp.lid(10));
select public.generate_bracket(pg_temp.lid(10), pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(10))));
select pg_temp.act(null);
select pg_temp.finish(pg_temp.node_match(10, 1, 1));
select pg_temp.finish(pg_temp.node_match(10, 1, 2));
select set_config('app.referee_rpc', 'on', true);
update public.matches set started_at = now() where id = pg_temp.node_match(10, 2, 1, 'third_place');
select set_config('app.referee_rpc', 'off', true);
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select pg_temp.corr(%L, false)$$, pg_temp.node_match(10, 1, 1)), '42501', 'knockout_result_locked', 'N1: a semifinal cannot change its winner once only the third place match started');
select throws_ok(format($$select pg_temp.corr(%L, true)$$, pg_temp.node_match(10, 1, 1)), '42501', 'knockout_result_locked', 'N6: nor change only its set scores (same winner, same 3:0)');
select pg_temp.act(null);

--
-- K. an away slot follows a correction in place (8 teams: quarterfinal 2 feeds the away side of semifinal 1)
--
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(11), 'knockout', '{}');
select public.draw_seeding(pg_temp.lid(11));
select public.generate_bracket(pg_temp.lid(11), pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(11))));
select pg_temp.act(null);
select pg_temp.finish(pg_temp.node_match(11, 1, 1));
select pg_temp.finish(pg_temp.node_match(11, 1, 2));
create temp table sf_k as select pg_temp.node_match(11, 2, 1) as id, (select home_team_id from public.matches where id = pg_temp.node_match(11, 1, 2)) as qf2_home, (select away_team_id from public.matches where id = pg_temp.node_match(11, 1, 2)) as qf2_away;
grant all on sf_k to public;
select is((select away_team_id from public.matches m, sf_k where m.id = sf_k.id), (select qf2_home from sf_k), 'the semifinal away team is the quarterfinal 2 winner (home)');
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select pg_temp.corr(%L, false)$$, pg_temp.node_match(11, 1, 2)), 'quarterfinal 2 is corrected before the semifinal starts');
select is((select away_team_id from public.matches m, sf_k where m.id = sf_k.id), (select qf2_away from sf_k), 'the away side of the semifinal match changed');
select is(pg_temp.node_match(11, 2, 1), (select id from sf_k), 'in place (same match id)');
select pg_temp.act(null);

--
-- L. removing a playoff while a regular match is still SCHEDULED keeps the league STARTED
--
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at)
select pg_temp.lid(12), pg_temp.tid(12, a), pg_temp.tid(12, b), now() from generate_series(1, 4) a, generate_series(1, 4) b where a < b;
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(12) and id <> (select id from public.matches where league_id = pg_temp.lid(12) order by id limit 1);
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(12), 'knockout', '{"playoff_qualifiers":4,"auto_generate":false}');
select lives_ok(format($$select public.remove_stage(%L, 'knockout')$$, pg_temp.lid(12)), 'the playoff is removed while one regular match is SCHEDULED');
select pg_temp.act(null);
select is(pg_temp.status_of(12), 'STARTED', 'N23: the league stays STARTED');

--
-- M. the S148 bracket shape: a round 2 side fed by a bye node carries the bye team (source and team id), next to winner:1:p
--
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{}')$$, pg_temp.lid(13)), 'S148 shape: knockout of 5, stage configured');
select lives_ok(format($$select public.draw_seeding(%L)$$, pg_temp.lid(13)), 'seeding drawn');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(13),
  jsonb_set(pg_temp.s148(pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(13)))), '{4,home_team_id}', to_jsonb((pg_temp.seed_order(pg_temp.lid(13)))[5]))::text),
  '23514', 'bracket_invalid', 'a round 2 side that carries a team other than the bye team is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(13),
  jsonb_set(pg_temp.s148(pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(13)))), '{4,home_source}', '"seed:2"')::text),
  '23514', 'bracket_invalid', 'a round 2 side that carries the bye team with another source is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(13),
  jsonb_set(pg_temp.s148(pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(13)))), '{4,away_team_id}', to_jsonb((pg_temp.seed_order(pg_temp.lid(13)))[4]))::text),
  '23514', 'bracket_invalid', 'a round 2 side fed by a real match that carries a team is refused');
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(13),
  jsonb_set(pg_temp.s148(pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(13)))), '{7,home_team_id}', to_jsonb((pg_temp.seed_order(pg_temp.lid(13)))[1]))::text),
  '23514', 'bracket_invalid', 'a third place node that carries a team is refused');
select is(public.generate_bracket(pg_temp.lid(13), pg_temp.s148(pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(13))))) - 'stage_id', '{"byes": 3, "nodes": 8, "matches": 2}'::jsonb, 'the S148 shape of 5 teams is accepted: 3 byes, 2 matches at once');
select is((select home_source || '/' || home_team_id::text from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(13) and n.round = 2 and n.position = 1 and n.kind = 'main'),
  'seed:1/' || (pg_temp.seed_order(pg_temp.lid(13)))[1], 'the bye team stays in the round 2 node (not overwritten)');
select pg_temp.act(null);
select pg_temp.finish(pg_temp.node_match(13, 1, 2));
select is(pg_temp.node_teams(13, 2, 1), (pg_temp.seed_order(pg_temp.lid(13)))[1] || '/' || (pg_temp.seed_order(pg_temp.lid(13)))[4], 'the round 1 winner joins the bye team of the S148 shape');
select pg_temp.finish(pg_temp.node_match(13, 2, 1));
select pg_temp.finish(pg_temp.node_match(13, 2, 2));
select isnt(pg_temp.node_match(13, 3, 1), null, 'both semifinals finished: the final exists');
-- a playoff of 3 in the S148 shape
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at)
select pg_temp.lid(14), pg_temp.tid(14, a), pg_temp.tid(14, b), now() from generate_series(1, 4) a, generate_series(1, 4) b where a < b;
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(14) and id <> (select id from public.matches where league_id = pg_temp.lid(14) order by id limit 1);
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":3,"auto_generate":false}')$$, pg_temp.lid(14)), 'a playoff of 3 is configured');
select pg_temp.act(null);
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(14) and status = 'SCHEDULED' and stage_id is null;
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(14), pg_temp.s148(pg_temp.mk_bracket(array[pg_temp.tid(14,1), pg_temp.tid(14,2), pg_temp.tid(14,3)], true, 'table'))::text), 'the S148 shape of a 3 team playoff is accepted');
select pg_temp.act(null);
select pg_temp.finish(pg_temp.node_match(14, 1, 2));
select pg_temp.finish(pg_temp.node_match(14, 2, 1));
select is(pg_temp.status_of(14), 'FINISHED', 'and it advances to the final that finishes the league');

-- M15: the home side of a playoff node is checked at its standard place too (homes swapped: table:2 against table:4, table:1 against table:3)
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at)
select pg_temp.lid(15), pg_temp.tid(15, a), pg_temp.tid(15, b), now() from generate_series(1, 4) a, generate_series(1, 4) b where a < b;
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(15) and id <> (select id from public.matches where league_id = pg_temp.lid(15) order by id limit 1);
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":4,"auto_generate":false}')$$, pg_temp.lid(15)), 'a playoff of 4 is configured');
select pg_temp.act(null);
select pg_temp.finish(id) from public.matches where league_id = pg_temp.lid(15) and status = 'SCHEDULED' and stage_id is null;
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.generate_bracket(%L, %L::jsonb)$$, pg_temp.lid(15),
  jsonb_set(jsonb_set(jsonb_set(jsonb_set(pg_temp.mk_bracket(array[pg_temp.tid(15,1), pg_temp.tid(15,2), pg_temp.tid(15,3), pg_temp.tid(15,4)], true, 'table'),
    '{0,home_source}', '"table:2"'), '{0,home_team_id}', to_jsonb(pg_temp.tid(15,2))), '{1,home_source}', '"table:1"'), '{1,home_team_id}', to_jsonb(pg_temp.tid(15,1)))::text),
  '23514', 'bracket_invalid', 'M15: swapped home sides of a playoff are refused');
select pg_temp.act(null);

select * from finish();
rollback;
