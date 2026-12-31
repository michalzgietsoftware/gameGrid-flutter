-- S160: walkover (migration 20261231100400_walkover.sql): record_walkover (roles, states, scores per rules, standings, log source,
-- knockout advancement), the S69 correction path (clear_walkover, correct_match_result resets the flag) under the S151 locks,
-- the client column grant and the consistency check. Runs as postgres with claims (auth.uid()), rolls back.
begin;
create extension if not exists pgtap with schema extensions;
-- test helpers (pg_temp): ids, actors, a bracket builder in the shape of S148
create function pg_temp.uid(n int) returns uuid language sql as $$ select ('60000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.lid(k int) returns uuid language sql as $$ select ('6010' || lpad(k::text, 4, '0') || '-0000-0000-0000-000000000000')::uuid $$;
create function pg_temp.tid(k int, n int) returns uuid language sql as $$ select ('6020' || lpad(k::text, 4, '0') || '-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;

-- acts as a user at the SQL level only (the RPCs read auth.uid() from the claims); the role stays postgres
create function pg_temp.act(p_uid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
end $$;

-- the generate_bracket payload for the given teams in seed order (standard seeding, byes for the top seeds)
create function pg_temp.mk_bracket(p_teams uuid[], p_third boolean default true) returns jsonb
language plpgsql as $$
declare
  q int := array_length(p_teams, 1); r int := 1; p int; m int := 2; ord int[] := array[1, 2]; nxt int[]; s int;
  i int; rd int; res jsonb := '[]'::jsonb; hs int; aws int; cnt int;
begin
  -- no third place node for fewer than 4 teams (owner decision 2026-12-30, like the S148 builder)
  p_third := p_third and q >= 4;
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
      'home_source', case when hs <= q then 'seed:' || hs else 'bye' end,
      'away_source', case when aws <= q then 'seed:' || aws else 'bye' end,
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

create function pg_temp.mk_league(k int, p_format text, p_teams int, p_status text default 'PLANNED', p_days int default -5) returns void language plpgsql as $$
begin
  insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, status, format)
  values (pg_temp.lid(k), 'S160 L' || k, '2026', pg_temp.uid(1), now() + make_interval(days => p_days), pg_temp.uid(1), pg_temp.uid(1), p_status::public.league_status, p_format::public.competition_format);
  insert into public.league_members (league_id, user_id, role) values (pg_temp.lid(k), pg_temp.uid(2), 'admin');
  insert into public.teams (id, league_id, name) select pg_temp.tid(k, n), pg_temp.lid(k), 'T' || k || '-' || lpad(n::text, 2, '0') from generate_series(1, p_teams) n;
end $$;
create function pg_temp.node_match(k int, p_round int, p_pos int, p_kind text default 'main') returns uuid language sql as $$
  select n.match_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id
  where s.league_id = pg_temp.lid(k) and n.round = p_round and n.position = p_pos and n.kind = p_kind $$;
create function pg_temp.corr(p_match uuid, p_home_wins boolean) returns void language sql as $$
  select public.correct_match_result(p_match, case when p_home_wins then 3 else 0 end::smallint, case when p_home_wins then 0 else 3 end::smallint,
    case when p_home_wins then '{"sets":[{"home":25,"away":10},{"home":25,"away":10},{"home":25,"away":10}]}' else '{"sets":[{"home":10,"away":25},{"home":10,"away":25},{"home":10,"away":25}]}' end::jsonb, 'fix') $$;


-- a plain scheduled match of a league (home team h against away team a of league k)
create function pg_temp.mk_match(p_id uuid, k int, h int, a int) returns uuid language sql as $$
  insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, status)
  values (p_id, pg_temp.lid(k), pg_temp.tid(k, h), pg_temp.tid(k, a), now() + interval '1 day', 'SCHEDULED') returning id $$;
create function pg_temp.mid(n int) returns uuid language sql as $$ select ('60400000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.pts(k int, n int) returns bigint language sql as $$ select coalesce(points, 0) from public.league_standings where team_id = pg_temp.tid(k, n) $$;
create function pg_temp.sets_of(p_match uuid) returns text language sql as $$
  select string_agg((s ->> 'home') || ':' || (s ->> 'away'), ',' order by o) from public.matches m, jsonb_array_elements(m.set_scores -> 'sets') with ordinality t(s, o) where m.id = p_match $$;

insert into auth.users (id, email) values
  (pg_temp.uid(1), 's160-owner@test.io'), (pg_temp.uid(2), 's160-admin@test.io'), (pg_temp.uid(3), 's160-viewer@test.io'), (pg_temp.uid(4), 's160-stranger@test.io');
select pg_temp.mk_league(1, 'league', 6);
select pg_temp.mk_league(2, 'league', 4);
select pg_temp.mk_league(3, 'knockout', 4);
select pg_temp.mk_league(4, 'league', 4);
select pg_temp.mk_league(5, 'league', 4);
insert into public.league_members (league_id, user_id, role) values (pg_temp.lid(1), pg_temp.uid(3), 'viewer'), (pg_temp.lid(2), pg_temp.uid(3), 'viewer');
-- best of 3 in league 2 (set before any match has started)
update public.leagues set match_rules = '{"format_version":1,"sets_to_win":2}'::jsonb where id = pg_temp.lid(2);
select pg_temp.mk_match(pg_temp.mid(1), 1, 1, 2);
select pg_temp.mk_match(pg_temp.mid(2), 1, 3, 4);
select pg_temp.mk_match(pg_temp.mid(3), 1, 5, 6);
select pg_temp.mk_match(pg_temp.mid(4), 1, 1, 3);
select pg_temp.mk_match(pg_temp.mid(5), 1, 2, 4);
select pg_temp.mk_match(pg_temp.mid(6), 1, 1, 4);
select pg_temp.mk_match(pg_temp.mid(7), 2, 1, 2);
select pg_temp.mk_match(pg_temp.mid(8), 4, 1, 2);
select pg_temp.mk_match(pg_temp.mid(9), 5, 1, 2);

select plan(81);

--
-- A. the walkover RPC: roles, input, states
--
select has_column('public', 'matches', 'walkover', 'matches.walkover exists');
select col_not_null('public', 'matches', 'walkover', 'matches.walkover is not null');
select is((select walkover from public.matches where id = pg_temp.mid(1)), false, 'a match is no walkover by default');

set local role anon;
select throws_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(1), pg_temp.tid(1, 1)), '42501', null, 'anon cannot execute record_walkover');
select throws_ok(format($$select public.clear_walkover(%L, 'x')$$, pg_temp.mid(1)), '42501', null, 'anon cannot execute clear_walkover');
reset role;
select pg_temp.act(null);
select throws_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(1), pg_temp.tid(1, 1)), '42501', 'not_authenticated', 'no session is refused');
select pg_temp.act(pg_temp.uid(4));
select throws_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(1), pg_temp.tid(1, 1)), '42501', 'not_league_admin', 'a stranger is refused');
select pg_temp.act(pg_temp.uid(3));
select throws_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(1), pg_temp.tid(1, 1)), '42501', 'not_league_admin', 'a viewer is refused');
select throws_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(99), pg_temp.tid(1, 1)), '42501', 'not_league_admin', 'an unknown match is refused like a stranger');
select is((select status::text from public.matches where id = pg_temp.mid(1)), 'SCHEDULED', 'the refused calls changed nothing');
select pg_temp.act(pg_temp.uid(2));
select throws_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(1), pg_temp.tid(1, 3)), '22023', 'invalid_winner', 'a winner that is not in the match is refused');
select throws_ok(format($$select public.record_walkover(%L, null)$$, pg_temp.mid(1)), '22023', 'invalid_winner', 'no winner is refused');

-- best of 5: the admin records a walkover for the home team
select lives_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(1), pg_temp.tid(1, 1)), 'an admin records a walkover (home wins)');
select is((select status::text || ' ' || home_score || ':' || away_score || ' ' || walkover from public.matches where id = pg_temp.mid(1)), 'FINISHED 3:0 true', 'best of 5: FINISHED 3:0 and walkover');
select is(pg_temp.sets_of(pg_temp.mid(1)), '25:0,25:0,25:0', 'three sets of 25:0');
select is((select match_rules ->> 'sets_to_win' from public.matches where id = pg_temp.mid(1)), '3', 'the effective rules are frozen on the match');
-- the owner records one for the away team
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(2), pg_temp.tid(1, 4)), 'the owner records a walkover (away wins)');
select is((select home_score || ':' || away_score from public.matches where id = pg_temp.mid(2)), '0:3', 'away win: 0:3');
select is(pg_temp.sets_of(pg_temp.mid(2)), '0:25,0:25,0:25', 'three sets of 0:25');
-- best of 3
select lives_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(7), pg_temp.tid(2, 1)), 'best of 3: a walkover');
select is((select status::text || ' ' || home_score || ':' || away_score || ' ' || walkover from public.matches where id = pg_temp.mid(7)), 'FINISHED 2:0 true', 'best of 3: FINISHED 2:0');
select is(pg_temp.sets_of(pg_temp.mid(7)), '25:0,25:0', 'two sets of 25:0');
-- states
select throws_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(1), pg_temp.tid(1, 2)), 'P0001', 'match_finished', 'a FINISHED match is refused');
select pg_temp.act(null);
select set_config('app.referee_rpc', 'on', true);
update public.matches set started_at = now() where id = pg_temp.mid(3);
select set_config('app.referee_rpc', 'off', true);
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(3), pg_temp.tid(1, 5)), 'P0001', 'match_started', 'a started match is refused with match_started');
select is((select status::text || coalesce(home_score::text, '-') || walkover from public.matches where id = pg_temp.mid(3)), 'SCHEDULED-false', 'the started match is untouched');

-- the log
select is((select count(*)::int from public.match_result_log where match_id = pg_temp.mid(1) and source = 'walkover' and kind = 'entered' and new_status = 'FINISHED'), 1, 'one result log row with source walkover for the first walkover');
select is((select changed_by from public.match_result_log where match_id = pg_temp.mid(1) and source = 'walkover'), pg_temp.uid(2), 'changed_by is the admin who recorded it');
select is((select count(*)::int from public.match_result_log where source = 'walkover'), 3, 'three walkover log rows so far (matches 1, 2, 7)');
select is((select count(*)::int from public.match_result_log where match_id = pg_temp.mid(1) and source is null), 0, 'no other log row for it');

-- standings: 3 and 0 points
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at, status) select pg_temp.mid(10), pg_temp.lid(4), pg_temp.tid(4, 3), pg_temp.tid(4, 4), now(), 'SCHEDULED';
select public.record_walkover(pg_temp.mid(8), pg_temp.tid(4, 1));
select public.record_walkover(pg_temp.mid(9), pg_temp.tid(5, 2));
select is(pg_temp.pts(4, 1), 3::bigint, 'standings (best of 5): the walkover winner has 3 points');
select is(pg_temp.pts(4, 2), 0::bigint, 'standings: the other team has 0 points');
select is((select sets_won || ':' || sets_lost from public.league_standings where team_id = pg_temp.tid(4, 1)), '3:0', 'standings: sets 3:0');
select is(pg_temp.pts(2, 1), 3::bigint, 'standings (best of 3): the winner has 3 points');
select is(pg_temp.pts(2, 2), 0::bigint, 'standings (best of 3): the other team has 0 points');
select is(pg_temp.pts(5, 2), 3::bigint, 'standings: an away winner has 3 points');
select is(pg_temp.pts(5, 1), 0::bigint, 'standings: the home loser has 0 points');

-- clients cannot write the flag
select pg_temp.act(pg_temp.uid(1));
set local role authenticated;
select throws_ok(format($$update public.matches set walkover = true where id = %L$$, pg_temp.mid(4)), '42501', null, 'a client cannot set walkover (no column grant)');
select throws_ok(format($$update public.matches set walkover = false where id = %L$$, pg_temp.mid(1)), '42501', null, 'nor clear it');
select throws_ok(format($$update public.matches set status = 'SCHEDULED', home_score = null, away_score = null, set_scores = null where id = %L$$, pg_temp.mid(1)), 'P0001', 'result_already_submitted', 'the result of a walkover stays write-once for clients (S69)');
reset role;
select throws_ok(format($$update public.matches set walkover = true where id = %L$$, pg_temp.mid(4)), '23514', null, 'the consistency check: walkover needs a FINISHED match');

--
-- B. the S69 correction path: clear and replace
--
select pg_temp.act(pg_temp.uid(2));
select throws_ok(format($$select public.clear_walkover(%L, 'wrong')$$, pg_temp.mid(1)), '42501', 'not_league_owner', 'an admin cannot clear a walkover (owner only, like the S69 correction)');
select pg_temp.act(pg_temp.uid(3));
select throws_ok(format($$select public.clear_walkover(%L, 'wrong')$$, pg_temp.mid(1)), '42501', 'not_league_owner', 'a viewer cannot clear a walkover');
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.clear_walkover(%L, '  ')$$, pg_temp.mid(1)), '22023', 'reason_required', 'a reason is required');
select throws_ok(format($$select public.clear_walkover(%L, %L)$$, pg_temp.mid(1), repeat('x', 501)), '22023', 'reason_too_long', 'a reason of 501 characters is refused');
select lives_ok(format($$select public.clear_walkover(%L, %L)$$, pg_temp.mid(9), repeat('x', 500)), 'a reason of exactly 500 characters is accepted');
select throws_ok(format($$select public.clear_walkover(%L, 'x')$$, pg_temp.mid(4)), 'P0001', 'not_a_walkover', 'a match that is no walkover is refused');
select lives_ok(format($$select public.clear_walkover(%L, 'the team did show up')$$, pg_temp.mid(1)), 'the owner clears a walkover');
select is((select status::text || coalesce(home_score::text, '-') || coalesce(away_score::text, '-') || (set_scores is null) || (match_rules is null) || walkover from public.matches where id = pg_temp.mid(1)), 'SCHEDULED--truetruefalse', 'back to SCHEDULED without a result, snapshot or flag');
select is((select kind || ':' || reason || ':' || new_status from public.match_result_log where match_id = pg_temp.mid(1) and kind = 'corrected'), 'corrected:the team did show up:SCHEDULED', 'a corrected log row with the reason');
select is((select count(*)::int from public.match_result_log where match_id = pg_temp.mid(1) and source = 'walkover'), 1, 'the walkover row stays in the log');
select lives_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.mid(1), pg_temp.tid(1, 2)), 'a new walkover for the other team is possible');
select is((select home_score || ':' || away_score from public.matches where id = pg_temp.mid(1)), '0:3', 'with the new winner');
select is((select count(*)::int from public.match_result_log where match_id = pg_temp.mid(1) and source = 'walkover'), 2, 'both walkover rows (record, clear, record) are tagged');
-- a real result replaces a walkover
select lives_ok(format($$select pg_temp.corr(%L, true)$$, pg_temp.mid(2)), 'the S69 correction replaces a walkover by a real result');
select is((select walkover::text || ' ' || home_score || ':' || away_score from public.matches where id = pg_temp.mid(2)), 'false 3:0', 'the flag is reset and the result is the corrected one');
select is(pg_temp.sets_of(pg_temp.mid(2)), '25:10,25:10,25:10', 'with the corrected sets');
-- the S151 group lock: a regular match once a playoff bracket exists
select pg_temp.act(null);
insert into public.league_stages (league_id, kind, position, generated_at) values (pg_temp.lid(1), 'knockout', 2, now());
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.clear_walkover(%L, 'late')$$, pg_temp.mid(1)), '42501', 'group_stage_locked', 'group_stage_locked: a walkover cannot be cleared once the playoff bracket exists');
select is((select walkover from public.matches where id = pg_temp.mid(1)), true, 'and it stays a walkover');

--
-- C. knockout: the winner advances; clear under the S151 locks
--
select public.configure_stage(pg_temp.lid(3), 'knockout', '{}');
select public.draw_seeding(pg_temp.lid(3));
select is(public.generate_bracket(pg_temp.lid(3), pg_temp.mk_bracket(pg_temp.seed_order(pg_temp.lid(3)))) ->> 'matches', '2', '4 teams: two semifinals');
create temp table kn as select pg_temp.node_match(3, 1, 1) as sf1, pg_temp.node_match(3, 1, 2) as sf2,
  (select home_team_id from public.matches where id = pg_temp.node_match(3, 1, 1)) as sf1_home,
  (select away_team_id from public.matches where id = pg_temp.node_match(3, 1, 1)) as sf1_away,
  (select home_team_id from public.matches where id = pg_temp.node_match(3, 1, 2)) as sf2_home;
grant all on kn to public;
select pg_temp.act(pg_temp.uid(2));
select lives_ok(format($$select public.record_walkover(%L, %L)$$, (select sf1 from kn), (select sf1_away from kn)), 'a knockout walkover for the away team of semifinal 1');
select is((select winner_team_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(3) and n.round = 1 and n.position = 1), (select sf1_away from kn), 'the node winner is the walkover winner');
select is(pg_temp.node_match(3, 2, 1), null, 'the final waits for the other semifinal');
select lives_ok(format($$select public.record_walkover(%L, %L)$$, (select sf2 from kn), (select sf2_home from kn)), 'semifinal 2 by walkover');
select isnt(pg_temp.node_match(3, 2, 1), null, 'the final is created');
select is((select home_team_id from public.matches where id = pg_temp.node_match(3, 2, 1)), (select sf1_away from kn), 'the semifinal 1 winner is the home team of the final');
select isnt(pg_temp.node_match(3, 2, 1, 'third_place'), null, 'and the third place match exists');
select is((select home_team_id from public.matches where id = pg_temp.node_match(3, 2, 1, 'third_place')), (select sf1_home from kn), 'the semifinal 1 loser is the home team of the third place match');
select ok(not has_function_privilege('authenticated', 'public.tournament_clear_node_slot(uuid,text)', 'execute')
  and not has_function_privilege('anon', 'public.tournament_clear_node_slot(uuid,text)', 'execute'), 'the internal helper tournament_clear_node_slot is not executable by anon or authenticated');
-- the stage match guards still hold for a client
select pg_temp.act(pg_temp.uid(1));
set local role authenticated;
select throws_ok(format($$delete from public.matches where id = %L$$, (select sf1 from kn)), '42501', 'stage_match_protected', 'a client cannot delete a walkover knockout match');
reset role;
-- a pending or confirmed referee on the final refuses the clear (the final would be removed with the assignment)
select pg_temp.act(null);
insert into auth.users (id, email) values (pg_temp.uid(5), 's160-referee@test.io');
insert into public.match_referees (match_id, referee_user_id, source, status)
  select pg_temp.node_match(3, 2, 1), pg_temp.uid(5), 'owner', 'pending';
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.clear_walkover(%L, 'x')$$, (select sf1 from kn)), 'P0001', 'next_match_has_referee', 'a pending referee on the final refuses the clear');
update public.match_referees set status = 'confirmed' where match_id = pg_temp.node_match(3, 2, 1);
select throws_ok(format($$select public.clear_walkover(%L, 'x')$$, (select sf1 from kn)), 'P0001', 'next_match_has_referee', 'a confirmed referee on the final refuses the clear');
select isnt(pg_temp.node_match(3, 2, 1), null, 'the refused clear removed nothing');
update public.match_referees set status = 'revoked' where match_id = pg_temp.node_match(3, 2, 1);
-- the owner clears semifinal 1 while the final has not started: the winner leaves the final, which is removed
select lives_ok(format($$select public.clear_walkover(%L, 'wrong team')$$, (select sf1 from kn)), 'the owner clears semifinal 1 (the final has not started)');
select is(pg_temp.node_match(3, 2, 1), null, 'the final is removed');
select is(pg_temp.node_match(3, 2, 1, 'third_place'), null, 'and the third place match');
select is((select (winner_team_id is null)::text from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(3) and n.round = 1 and n.position = 1), 'true', 'the node winner is cleared');
-- again, with the other winner: the final is created again
select lives_ok(format($$select public.record_walkover(%L, %L)$$, (select sf1 from kn), (select sf1_home from kn)), 'semifinal 1 by walkover for the home team');
select is((select home_team_id from public.matches where id = pg_temp.node_match(3, 2, 1)), (select sf1_home from kn), 'the final has the new winner');
-- the final has started: the S151 lock refuses a clear
select pg_temp.act(null);
select set_config('app.referee_rpc', 'on', true);
update public.matches set started_at = now() where id = pg_temp.node_match(3, 2, 1);
select set_config('app.referee_rpc', 'off', true);
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.clear_walkover(%L, 'too late')$$, (select sf1 from kn)), '42501', 'knockout_result_locked', 'knockout_result_locked: the final has started');
select throws_ok(format($$select public.record_walkover(%L, %L)$$, pg_temp.node_match(3, 2, 1), (select sf1_home from kn)), 'P0001', 'match_started', 'and a walkover for the started final is refused');
select is((select walkover from public.matches where id = (select sf1 from kn)), true, 'semifinal 1 is still a walkover');
select pg_temp.act(null);

select * from finish();
rollback;
