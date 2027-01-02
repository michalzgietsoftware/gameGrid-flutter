-- S157: playoff auto-generation (migrations 20261231110000, 20261231110100): the bracket of a league playoff is built by the
-- database when the last regular match becomes FINISHED (auto_generate), the blocking tie (no node, one notification and one
-- outbox row per owner and admin, the manual path after set_manual_ranks), the manual path without automation, the reopened
-- FINISHED league, the regular season only standings, the permissions and the notification RLS. The SQL ranking against the
-- Dart domain is checked by integration_test_db/playoff_parity_test.dart (shared vectors). Runs as postgres with claims, rolls back.
begin;
create extension if not exists pgtap with schema extensions;
create function pg_temp.uid(n int) returns uuid language sql as $$ select ('57000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.lid(k int) returns uuid language sql as $$ select ('5710' || lpad(k::text, 4, '0') || '-0000-0000-0000-000000000000')::uuid $$;
create function pg_temp.tid(k int, n int) returns uuid language sql as $$ select ('5720' || lpad(k::text, 4, '0') || '-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;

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

-- one statement as a real database role; rolled back. Returns ok or error:<SQLSTATE>
create function pg_temp.stmt_as(p_role text, p_uid text, p_sql text) returns text language plpgsql as $$
declare v text := 'ok';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', p_role)::text, true);
  execute format('set local role %I', p_role);
  begin
    execute p_sql;
    raise exception 'matrix rollback' using errcode = 'P0001';
  exception
    when sqlstate 'P0001' then null;
    when others then v := 'error:' || sqlstate;
  end;
  execute 'reset role';
  return v;
end $$;

-- like call_as, but returns ok:<value> or <SQLSTATE>:<message>; the write is rolled back
create function pg_temp.err_as(p_role text, p_uid text, p_sql text) returns text language plpgsql as $$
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
      if v is null then v := 'P0001:' || sqlerrm; end if;
    when others then
      v := sqlstate || ':' || sqlerrm;
  end;
  execute 'reset role';
  return v;
end $$;

-- a STARTED league of the league format with p_teams teams; owner uid 1, admin uid 2, viewer uid 3
create function pg_temp.mk_league(k int, p_teams int) returns void language plpgsql as $$
begin
  insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, status)
  values (pg_temp.lid(k), 'S157 L' || k, '2026', pg_temp.uid(1), now() - interval '5 days', pg_temp.uid(1), pg_temp.uid(1), 'PLANNED');
  insert into public.league_members (league_id, user_id, role) values (pg_temp.lid(k), pg_temp.uid(2), 'admin'), (pg_temp.lid(k), pg_temp.uid(3), 'viewer');
  insert into public.teams (id, league_id, name) select pg_temp.tid(k, n), pg_temp.lid(k), 'T' || lpad(n::text, 2, '0') from generate_series(1, p_teams) n;
  update public.leagues set status = 'STARTED' where id = pg_temp.lid(k);
end $$;
-- the round robin: every pair once (except the pairs of p_skip), SCHEDULED
create function pg_temp.mk_matches(k int, p_teams int, p_skip int[] default null) returns void language sql as $$
  insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at)
  select pg_temp.lid(k), pg_temp.tid(k, a), pg_temp.tid(k, b), now() + make_interval(mins => a * 20 + b)
  from generate_series(1, p_teams) a, generate_series(1, p_teams) b
  where a < b and (p_skip is null or not (array[a, b] = p_skip));
$$;
-- the lower team number wins 3:0 (a strict table T01 > T02 > ...)
create function pg_temp.win(p_match uuid) returns void language sql as $$
  update public.matches set status = 'FINISHED', home_score = 3, away_score = 0 where id = p_match
$$;
create function pg_temp.match_of(k int, a int, b int) returns uuid language sql as $$
  select id from public.matches where league_id = pg_temp.lid(k) and home_team_id = pg_temp.tid(k, a) and away_team_id = pg_temp.tid(k, b) and stage_id is null
$$;
create function pg_temp.status_of(k int) returns text language sql as $$ select status::text from public.leagues where id = pg_temp.lid(k) $$;
create function pg_temp.nodes(k int) returns int language sql as $$
  select count(*)::int from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(k) $$;
create function pg_temp.node_pair(k int, p_round int, p_pos int) returns text language sql as $$
  select n.home_source || ' v ' || n.away_source from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id
  where s.league_id = pg_temp.lid(k) and n.round = p_round and n.position = p_pos and n.kind = 'main' $$;
create function pg_temp.node_teams(k int, p_round int, p_pos int) returns text language sql as $$
  select coalesce(n.home_team_id::text, '-') || '/' || coalesce(n.away_team_id::text, '-') from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id
  where s.league_id = pg_temp.lid(k) and n.round = p_round and n.position = p_pos and n.kind = 'main' $$;

insert into auth.users (id, email) values
  (pg_temp.uid(1), 's157-owner@test.io'), (pg_temp.uid(2), 's157-admin@test.io'), (pg_temp.uid(3), 's157-viewer@test.io'), (pg_temp.uid(4), 's157-stranger@test.io');

-- 1: 10 teams, N = 6, auto_generate (default on)
select pg_temp.mk_league(1, 10);
select pg_temp.mk_matches(1, 10);
-- 2: the same without auto_generate
select pg_temp.mk_league(2, 10);
select pg_temp.mk_matches(2, 10);
-- 3: a tie on places 6 and 7 (no match between T06 and T07, the same results otherwise)
select pg_temp.mk_league(3, 10);
select pg_temp.mk_matches(3, 10, array[6, 7]);
-- 4: 4 teams, N = 3 (no third place node), 5: FINISHED league that gets a playoff (auto), 6: the same with a tie, 7: without auto_generate
select pg_temp.mk_league(4, 4);
select pg_temp.mk_matches(4, 4);
select pg_temp.mk_league(5, 4);
select pg_temp.mk_matches(5, 4);
select pg_temp.mk_league(6, 4);
select pg_temp.mk_matches(6, 4, array[2, 3]);
select pg_temp.mk_league(7, 4);
select pg_temp.mk_matches(7, 4);
-- 8: a league with round dates (planned times)
select pg_temp.mk_league(8, 4);
select pg_temp.mk_matches(8, 4);

-- 10: a league finished by hand while a regular match is still SCHEDULED
select pg_temp.mk_league(10, 4);
select pg_temp.mk_matches(10, 4);

-- 11: a ready league (regular season over, auto_generate off, no bracket) for the permission rows
select pg_temp.mk_league(11, 4);
select pg_temp.mk_matches(11, 4);
-- 12 and 13: a tie on places 2 and 3 (N = 2): the error path and the member without an address
select pg_temp.mk_league(12, 4);
select pg_temp.mk_matches(12, 4, array[2, 3]);
select pg_temp.mk_league(13, 4);
select pg_temp.mk_matches(13, 4, array[2, 3]);
-- 14: finished by hand while only match 1-4 is unplayed (no tie), 16: a playoff and no regular match
select pg_temp.mk_league(14, 4);
select pg_temp.mk_matches(14, 4);
select pg_temp.mk_league(16, 4);
-- 17: round dates without first_match_at; 18: a tie with the system account as an admin member; 19: a tie for the outbox probe
select pg_temp.mk_league(17, 4);
select pg_temp.mk_matches(17, 4);
select pg_temp.mk_league(18, 4);
select pg_temp.mk_matches(18, 4, array[2, 3]);
select pg_temp.mk_league(19, 4);
select pg_temp.mk_matches(19, 4, array[2, 3]);

select plan(107);

--
-- A. automation: the last regular match creates the bracket
--
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":6}')$$, pg_temp.lid(1)), 'A1: a playoff of 6 is configured (auto_generate defaults on)');
select is((select auto_generate from public.league_stages where league_id = pg_temp.lid(1)), true, 'A2: auto_generate is on');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(1) and id <> pg_temp.match_of(1, 9, 10);
select is(pg_temp.nodes(1), 0, 'A3: before the last match no node exists');
select is(pg_temp.status_of(1), 'STARTED', 'A4: the league is STARTED before the last match');
select pg_temp.win(pg_temp.match_of(1, 9, 10));
select is(pg_temp.nodes(1), 8, 'A5: the last regular match creates the bracket (7 main nodes and the third place node)');
select is(pg_temp.status_of(1), 'STARTED', 'A6: the league never shows FINISHED (STARTED after the last regular match)');
select is((select finished_at from public.leagues where id = pg_temp.lid(1)), null, 'A7: finished_at stays null');
select is(pg_temp.node_pair(1, 1, 4), 'table:3 v table:6', 'A8: quarterfinal 3 vs 6');
select is(pg_temp.node_pair(1, 1, 2), 'table:4 v table:5', 'A9: quarterfinal 4 vs 5');
select is(pg_temp.node_teams(1, 1, 4), pg_temp.tid(1, 3) || '/' || pg_temp.tid(1, 6), 'A10: the teams of table places 3 and 6');
select is(pg_temp.node_pair(1, 1, 1), 'table:1 v bye', 'A11: seed 1 has a bye');
select is(pg_temp.node_pair(1, 1, 3), 'table:2 v bye', 'A12: seed 2 has a bye');
select is(pg_temp.node_teams(1, 2, 1), pg_temp.tid(1, 1) || '/-', 'A13: seed 1 is already in the semifinal');
select is(pg_temp.node_teams(1, 2, 2), pg_temp.tid(1, 2) || '/-', 'A14: seed 2 is already in the other semifinal');
select is((select count(*)::int from public.matches where league_id = pg_temp.lid(1) and stage_id is not null), 2, 'A15: the two quarterfinal matches exist');
select isnt((select generated_at from public.league_stages where league_id = pg_temp.lid(1)), null, 'A16: generated_at is set');

--
-- B. a correction of a regular result
--
select pg_temp.act(pg_temp.uid(1));
select throws_ok(format($$select public.correct_match_result(%L, 0::smallint, 3::smallint, '{"sets":[{"home":10,"away":25},{"home":10,"away":25},{"home":10,"away":25}]}'::jsonb, 'fix')$$, pg_temp.match_of(1, 1, 2)),
  '42501', 'group_stage_locked', 'B1: a correction after the bracket exists is refused (S151 lock)');
select pg_temp.act(null);
-- before the last match: league 2 (no auto_generate in its stage yet: configure it with auto on, correct, nothing happens)
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(2), 'knockout', '{"playoff_qualifiers":6}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(2) and id <> pg_temp.match_of(2, 9, 10);
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.correct_match_result(%L, 3::smallint, 1::smallint, '{"sets":[{"home":25,"away":10},{"home":10,"away":25},{"home":25,"away":10},{"home":25,"away":10}]}'::jsonb, 'fix')$$, pg_temp.match_of(2, 1, 2)),
  'B2: a correction before the last match works');
select pg_temp.act(null);
select is(pg_temp.nodes(2), 0, 'B3: a correction before the last match triggers nothing');

--
-- C. without auto_generate the league stays STARTED with no node until generate_playoff_bracket
--
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(2), 'knockout', '{"auto_generate":false}');
select pg_temp.act(null);
select pg_temp.win(pg_temp.match_of(2, 9, 10));
select is(pg_temp.nodes(2), 0, 'C1: without auto_generate no node is created');
select is(pg_temp.status_of(2), 'STARTED', 'C2: the league stays STARTED');
select is((select count(*)::int from public.user_notifications where league_id = pg_temp.lid(2)), 0, 'C3: and nobody is notified');
select pg_temp.act(pg_temp.uid(2));
select lives_ok(format($$select public.generate_playoff_bracket(%L)$$, pg_temp.lid(2)), 'C4: an admin generates the bracket');
select is(pg_temp.nodes(2), 8, 'C5: the bracket exists');
select is(pg_temp.node_pair(2, 1, 4), 'table:3 v table:6', 'C6: the same pairing');
select throws_ok(format($$select public.generate_playoff_bracket(%L)$$, pg_temp.lid(2)), '42501', 'stage_not_ready', 'C7: a second call is refused (the bracket exists)');
select pg_temp.act(null);

--
-- D. a tie on places 6 and 7 blocks: no node, a notification and an outbox row per owner and admin
--
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(3), 'knockout', '{"playoff_qualifiers":6}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(3) and id <> pg_temp.match_of(3, 9, 10);
select pg_temp.win(pg_temp.match_of(3, 9, 10));
select is(pg_temp.nodes(3), 0, 'D1: a tie on places 6 and 7 creates no node');
select is(pg_temp.status_of(3), 'STARTED', 'D2: the league stays STARTED');
select is((select array_agg(user_id order by user_id) from public.user_notifications where league_id = pg_temp.lid(3) and kind = 'playoff_tie'),
  array[pg_temp.uid(1), pg_temp.uid(2)], 'D3: one notification for the owner and one for the admin (not the viewer)');
select is((select count(*)::int from public.email_outbox where template = 'playoff_tie' and payload ->> 'leagueId' = pg_temp.lid(3)::text), 2, 'D4: one outbox row per owner and admin');
select is((select payload ->> 'leagueName' from public.email_outbox where template = 'playoff_tie' and payload ->> 'leagueId' = pg_temp.lid(3)::text limit 1), 'S157 L3', 'D5: the payload carries the league name');
select is((select array_agg(blocking order by rank) from public.playoff_rank_table(pg_temp.lid(3)) where rank between 5 and 8), array[false, true, true, false], 'D6: places 6 and 7 are the blocking tie');
select is((select equal_to_previous from public.playoff_rank_table(pg_temp.lid(3)) where rank = 7), true, 'D7: place 7 is equal to the previous');
select pg_temp.act(pg_temp.uid(2));
select throws_ok(format($$select public.generate_playoff_bracket(%L)$$, pg_temp.lid(3)), '42501', 'playoff_tie_blocks', 'D8: the manual path is refused while the tie stands');
select is((select count(*)::int from public.playoff_ranking(pg_temp.lid(3))), 10, 'D9: the admin reads the table');
select lives_ok(format($$select public.set_manual_ranks(%L, 'playoff', %L::jsonb)$$, pg_temp.lid(3),
  json_build_array(json_build_object('team_id', pg_temp.tid(3, 7), 'rank', 1), json_build_object('team_id', pg_temp.tid(3, 6), 'rank', 2))::text), 'D10: the admin orders the tied teams');
select is((select team_id from public.playoff_ranking(pg_temp.lid(3)) where rank = 6), pg_temp.tid(3, 7), 'D11: T07 takes place 6');
select is((select bool_or(blocking) from public.playoff_ranking(pg_temp.lid(3))), false, 'D12: nothing blocks any more');
select lives_ok(format($$select public.generate_playoff_bracket(%L)$$, pg_temp.lid(3)), 'D13: the bracket is generated');
select is(pg_temp.node_teams(3, 1, 4), pg_temp.tid(3, 3) || '/' || pg_temp.tid(3, 7), 'D14: quarterfinal 3 vs the team of the owner order');
select pg_temp.act(null);

--
-- E. a tie that only matters for a seed also blocks (S157 open question default): N = 4, tie on places 1 and 2
--
select pg_temp.mk_league(9, 6);
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at)
select pg_temp.lid(9), pg_temp.tid(9, a), pg_temp.tid(9, b), now() from generate_series(1, 6) a, generate_series(1, 6) b where a < b and not (a = 1 and b = 2);
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(9), 'knockout', '{"playoff_qualifiers":4}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(9);
select is(pg_temp.nodes(9), 0, 'E1: the seed-only tie on places 1 and 2 blocks the automation');
select is((select count(*)::int from public.user_notifications where league_id = pg_temp.lid(9)), 2, 'E2: and notifies the owner and the admin');

--
-- F. N = 3: no third place node
--
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(4), 'knockout', '{"playoff_qualifiers":3}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(4);
select is(pg_temp.nodes(4), 3, 'F1: 3 qualifiers give 3 main nodes and no third place node');
select is(pg_temp.node_pair(4, 1, 1), 'table:1 v bye', 'F2: seed 1 has the bye');
select is((select count(*)::int from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(4) and n.kind = 'third_place'), 0, 'F3: no third place node');

--
-- G. a playoff added to a FINISHED league
--
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(5);
select is(pg_temp.status_of(5), 'FINISHED', 'G1: the league is FINISHED');
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":4}')$$, pg_temp.lid(5)), 'G2: the owner adds a playoff to the FINISHED league');
select is(pg_temp.status_of(5), 'STARTED', 'G3: the league is STARTED again');
select is(pg_temp.nodes(5), 4, 'G4: the bracket is generated at once (3 main nodes and the third place node)');
select is((select count(*)::int from public.matches where league_id = pg_temp.lid(5) and stage_id is not null), 2, 'G5: two semifinal matches');
-- a reopened league with a tie: STARTED, no node, no notification
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(6);
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":2}')$$, pg_temp.lid(6)), 'G6: a playoff of 2 is added to the FINISHED league with a tie on places 2 and 3');
select is(pg_temp.nodes(6), 0, 'G7: the tie blocks the generation at once');
select is(pg_temp.status_of(6), 'STARTED', 'G8: the league is STARTED');
select is((select count(*)::int from public.user_notifications where league_id = pg_temp.lid(6)), 0, 'G8a: the blocking tie of a reopened league notifies nobody');
select is((select count(*)::int from public.email_outbox where template = 'playoff_tie' and payload ->> 'leagueId' = pg_temp.lid(6)::text), 0, 'G8b: and queues no mail');
-- without auto_generate: the bracket is built at once (D3)
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(7);
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":4,"auto_generate":false}')$$, pg_temp.lid(7)), 'G9: a playoff without auto_generate is added to the FINISHED league');
select is(pg_temp.nodes(7), 4, 'G10: the bracket is built at once whatever auto_generate says (operator decision D3)');
select pg_temp.act(null);

--
-- G2. a league finished by hand with an unplayed match, and the automation without an exception (D3, D5)
--
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(10) and id <> pg_temp.match_of(10, 3, 4);
update public.leagues set status = 'FINISHED', finished_at = now() where id = pg_temp.lid(10);
select is(pg_temp.status_of(10), 'FINISHED', 'G11: the league is FINISHED by hand with one regular match unplayed');
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":4}')$$, pg_temp.lid(10)), 'G12: configure_stage reopens it without an error');
select is(pg_temp.status_of(10), 'STARTED', 'G13: the league is STARTED');
select is(pg_temp.nodes(10), 0, 'G14: no node while a regular match is unplayed');
select is((select count(*)::int from public.user_notifications where league_id = pg_temp.lid(10)), 0, 'G15: no notification');
select pg_temp.act(null);
select pg_temp.win(pg_temp.match_of(10, 3, 4));
select is(pg_temp.nodes(10), 4, 'G16: finishing the last match builds the bracket');
select is(pg_temp.call_as('authenticated', pg_temp.uid(1)::text, format('public.build_playoff_bracket(%L)', pg_temp.lid(10))), 'error:42501', 'G17: build_playoff_bracket stays internal');

--
-- H. planned times from round_dates (12:00 UTC without first_match_at)
--
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(8), 'knockout', '{"playoff_qualifiers":4,"round_dates":["2027-03-06","2027-03-13"],"first_match_at":"2027-03-01T18:30:00Z"}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(8);
select is((select m.scheduled_at from public.matches m join public.bracket_nodes n on n.match_id = m.id join public.league_stages s on s.id = n.stage_id
           where s.league_id = pg_temp.lid(8) and n.round = 1 and n.position = 1), '2027-03-06T18:30:00Z'::timestamptz, 'H1: the semifinal match is planned on the round 1 date at the time of first_match_at');
select is((select n.planned_at from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id
           where s.league_id = pg_temp.lid(8) and n.round = 2 and n.kind = 'main'), '2027-03-13T18:30:00Z'::timestamptz, 'H2: the final carries the round 2 date');
select is((select n.planned_at from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id
           where s.league_id = pg_temp.lid(8) and n.kind = 'third_place'), '2027-03-13T18:30:00Z'::timestamptz, 'H3: the third place node shares the final date');

-- without first_match_at the planned time of day is 12:00 UTC
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(17), 'knockout', '{"playoff_qualifiers":4,"round_dates":["2027-03-06","2027-03-13"]}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(17);
select is((select n.planned_at from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id
           where s.league_id = pg_temp.lid(17) and n.round = 1 and n.position = 1), '2027-03-06T12:00:00Z'::timestamptz, 'H4: without first_match_at a round is planned at 12:00 UTC on its date');

--
-- I. standings of a league count the regular season only
--
select is((select matches_played::int from public.league_standings where team_id = pg_temp.tid(1, 3)), 9, 'I1: league_standings counts the regular season (9 matches)');
update public.matches set status = 'FINISHED', home_score = 3, away_score = 0
  where id = (select n.match_id from public.bracket_nodes n join public.league_stages s on s.id = n.stage_id where s.league_id = pg_temp.lid(1) and n.round = 1 and n.position = 4);
select is((select matches_played::int || '/' || points::int || '/' || wins::int from public.league_standings where team_id = pg_temp.tid(1, 3)), '9/21/7',
  'I2: a finished playoff match does not change the regular season table (T03: 9 matches, 7 wins, 21 points)');
select is((select matches_played::int from public.league_standings where team_id = pg_temp.tid(1, 6)), 9, 'I3: nor the table of the loser');
-- a tournament league counts every match, its stage matches too (the format guard is switched off for the fixture only)
alter table public.leagues disable trigger leagues_guard_format;
update public.leagues set format = 'groups_knockout' where id = pg_temp.lid(1);
select is((select matches_played::int || '/' || wins::int from public.league_standings where team_id = pg_temp.tid(1, 3)), '10/8',
  'I4: a league of a tournament format counts its stage match too (T03: 10 matches, 8 wins)');
update public.leagues set format = 'league' where id = pg_temp.lid(1);
alter table public.leagues enable trigger leagues_guard_format;
select pg_temp.act(null);

--
-- J. permissions
--
-- league 11 is ready (regular season over, no bracket): a missing permission check would build the bracket
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(11), 'knockout', '{"playoff_qualifiers":2,"auto_generate":false}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(11);
select is(pg_temp.nodes(11), 0, 'J0: league 11 is ready and has no bracket');
select is(pg_temp.err_as('authenticated', pg_temp.uid(3)::text, format('public.generate_playoff_bracket(%L)', pg_temp.lid(11))), '42501:not_league_admin', 'J1: a viewer cannot call generate_playoff_bracket (not_league_admin)');
select is(pg_temp.err_as('authenticated', pg_temp.uid(4)::text, format('public.generate_playoff_bracket(%L)', pg_temp.lid(11))), '42501:not_league_admin', 'J2: a stranger cannot call generate_playoff_bracket (not_league_admin)');
select ok(pg_temp.err_as('anon', null, format('public.generate_playoff_bracket(%L)', pg_temp.lid(11))) like '42501:%', 'J3: anon cannot call generate_playoff_bracket');
select is(left(pg_temp.err_as('authenticated', pg_temp.uid(1)::text, format('public.generate_playoff_bracket(%L)', pg_temp.lid(11))), 3), 'ok:', 'J3a: the owner can call it on the same league');
select is(pg_temp.call_as('authenticated', pg_temp.uid(3)::text, format('(select count(*) from public.playoff_ranking(%L))', pg_temp.lid(2))), 'error:42501', 'J4: a viewer cannot read playoff_ranking');
select is(pg_temp.call_as('anon', null, format('(select count(*) from public.playoff_ranking(%L))', pg_temp.lid(2))), 'error:42501', 'J5: anon cannot read playoff_ranking');
select is(pg_temp.call_as('authenticated', pg_temp.uid(1)::text, format('public.build_playoff_bracket(%L)', pg_temp.lid(2))), 'error:42501', 'J6: not even the owner can call build_playoff_bracket');
select is(pg_temp.call_as('anon', null, format('public.build_playoff_bracket(%L)', pg_temp.lid(2))), 'error:42501', 'J7: anon cannot call build_playoff_bracket');
select ok(not has_function_privilege('authenticated', 'public.build_playoff_bracket(uuid)', 'execute') and not has_function_privilege('anon', 'public.build_playoff_bracket(uuid)', 'execute'), 'J8: build_playoff_bracket is not executable by anon or authenticated');
select ok(not has_function_privilege('authenticated', 'public.playoff_rank_table(uuid)', 'execute') and not has_function_privilege('anon', 'public.playoff_rank_table(uuid)', 'execute')
  and not has_function_privilege('authenticated', 'public.playoff_h2h(uuid, uuid[], uuid[])', 'execute') and not has_function_privilege('authenticated', 'public.playoff_split(uuid, uuid[], boolean)', 'execute')
  and not has_function_privilege('authenticated', 'public.playoff_totals(uuid, uuid[], boolean)', 'execute') and not has_function_privilege('authenticated', 'public.playoff_counted_results(uuid)', 'execute')
  and not has_function_privilege('authenticated', 'public.tournament_playoff_nodes(uuid[], boolean, date[], timestamptz)', 'execute')
  and not has_function_privilege('authenticated', 'public.tournament_store_bracket(uuid, jsonb, uuid)', 'execute')
  and not has_function_privilege('authenticated', 'public.playoff_notify_tie(uuid)', 'execute') and not has_function_privilege('authenticated', 'public.playoff_auto_generate()', 'execute'),
  'J9: the ranking helpers, the store function and the trigger functions are internal');
select ok(has_function_privilege('authenticated', 'public.generate_playoff_bracket(uuid)', 'execute') and not has_function_privilege('anon', 'public.generate_playoff_bracket(uuid)', 'execute'), 'J10: generate_playoff_bracket is executable by authenticated only');

--
-- K. the notification table: each user reads only the own rows, nobody writes
--
select is(pg_temp.call_as('authenticated', pg_temp.uid(1)::text, '(select count(*) from public.user_notifications where user_id <> ''' || pg_temp.uid(1) || ''')'), 'ok:0', 'K1: the owner sees no row of another user');
select is(pg_temp.call_as('authenticated', pg_temp.uid(2)::text, '(select count(*) from public.user_notifications where league_id = ''' || pg_temp.lid(3) || ''')'), 'ok:1', 'K2: the admin reads the own notification of the tied league');
select is(pg_temp.call_as('authenticated', pg_temp.uid(3)::text, '(select count(*) from public.user_notifications)'), 'ok:0', 'K3: the viewer reads none');
select is(pg_temp.call_as('authenticated', pg_temp.uid(4)::text, '(select count(*) from public.user_notifications)'), 'ok:0', 'K4: a stranger reads none');
select is(pg_temp.call_as('anon', null, '(select count(*) from public.user_notifications)'), 'error:42501', 'K5: anon has no privilege on the table');
select is(pg_temp.stmt_as('authenticated', pg_temp.uid(1)::text, format('insert into public.user_notifications (user_id, league_id, kind) values (%L, %L, ''playoff_tie'')', pg_temp.uid(1), pg_temp.lid(1))), 'error:42501', 'K6: a client cannot insert a notification');
select is(pg_temp.stmt_as('authenticated', pg_temp.uid(1)::text, 'update public.user_notifications set read_at = now()'), 'error:42501', 'K7: a client cannot update a notification');
select is(pg_temp.stmt_as('authenticated', pg_temp.uid(1)::text, 'delete from public.user_notifications'), 'error:42501', 'K8: a client cannot delete a notification');
select ok((select relrowsecurity from pg_class where oid = 'public.user_notifications'::regclass), 'K9: RLS is enabled on user_notifications');

--
-- M. the automation fails loudly on an unexpected error, a member without an address, the dedupe, the guards
--
-- an unexpected error inside the automation fails the result write (D5)
create function pg_temp.boom() returns trigger language plpgsql as $$ begin raise exception 'probe_boom'; end $$;
create trigger probe_boom before insert on public.user_notifications for each row execute function pg_temp.boom();
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(12), 'knockout', '{"playoff_qualifiers":2}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(12) and id <> pg_temp.match_of(12, 3, 4);
select throws_ok(format($$update public.matches set status = 'FINISHED', home_score = 3, away_score = 0 where id = %L$$, pg_temp.match_of(12, 3, 4)),
  'P0001', 'probe_boom', 'M1: an unexpected error inside the automation fails the result write');
select is((select status::text from public.matches where id = pg_temp.match_of(12, 3, 4)), 'SCHEDULED', 'M2: the last match stays SCHEDULED');
drop trigger probe_boom on public.user_notifications;
select pg_temp.win(pg_temp.match_of(12, 3, 4));
select is((select count(*)::int from public.user_notifications where league_id = pg_temp.lid(12)), 2, 'M3: the tie notifies the owner and the admin');
select public.playoff_notify_tie(pg_temp.lid(12));
select is((select count(*)::int from public.user_notifications where league_id = pg_temp.lid(12)), 2, 'M4: a second block adds no notification');
select is((select count(*)::int from public.email_outbox where template = 'playoff_tie' and payload ->> 'leagueId' = pg_temp.lid(12)::text), 2, 'M5: and no second mail');

-- an admin without an address keeps the notification, gets no mail, and the result write succeeds
update auth.users set email = null where id = pg_temp.uid(2);
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(13), 'knockout', '{"playoff_qualifiers":2}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(13) and id <> pg_temp.match_of(13, 3, 4);
select lives_ok(format($$update public.matches set status = 'FINISHED', home_score = 3, away_score = 0 where id = %L$$, pg_temp.match_of(13, 3, 4)),
  'M6: the last result is saved although the admin has no address');
select is((select count(*)::int from public.user_notifications where league_id = pg_temp.lid(13)), 2, 'M7: both keep the notification row');
select is((select count(*)::int from public.email_outbox where template = 'playoff_tie' and payload ->> 'leagueId' = pg_temp.lid(13)::text), 1, 'M8: only the owner gets a mail');
update auth.users set email = 's157-admin@test.io' where id = pg_temp.uid(2);

-- a reopened league with an unplayed match and no tie: only the reopen (the regular season must be over)
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(14) and id <> pg_temp.match_of(14, 1, 4);
update public.leagues set status = 'FINISHED', finished_at = now() where id = pg_temp.lid(14);
select pg_temp.act(pg_temp.uid(1));
select lives_ok(format($$select public.configure_stage(%L, 'knockout', '{"playoff_qualifiers":2}')$$, pg_temp.lid(14)), 'M9: configure_stage reopens the league');
select pg_temp.act(null);
select is(pg_temp.status_of(14) || '/' || pg_temp.nodes(14), 'STARTED/0', 'M10: no bracket while a regular match is unplayed, even without a tie');

-- a playoff and no regular match is not ready
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(16), 'knockout', '{"playoff_qualifiers":2}');
select throws_ok(format($$select public.generate_playoff_bracket(%L)$$, pg_temp.lid(16)), '42501', 'stage_not_ready', 'M11: a league without regular matches is not ready');
select pg_temp.act(null);

-- the system and archive accounts get neither a notification nor a mail
insert into public.league_members (league_id, user_id, role) values (pg_temp.lid(18), '00000000-0000-0000-0000-000000000001', 'admin');
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(18), 'knockout', '{"playoff_qualifiers":2}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(18);
select is((select count(*)::int from public.user_notifications where league_id = pg_temp.lid(18)), 2, 'M12: the tie notifies the owner and the admin, not the system account');
select is((select count(*)::int from public.email_outbox where template = 'playoff_tie' and payload ->> 'leagueId' = pg_temp.lid(18)::text), 2, 'M13: and mails only them');

-- the 22023 handler is narrow: another error of the mail insert still fails the result write
create function pg_temp.boom_outbox() returns trigger language plpgsql as $$ begin raise exception 'probe_outbox'; end $$;
create trigger probe_outbox before insert on public.email_outbox for each row execute function pg_temp.boom_outbox();
select pg_temp.act(pg_temp.uid(1));
select public.configure_stage(pg_temp.lid(19), 'knockout', '{"playoff_qualifiers":2}');
select pg_temp.act(null);
select pg_temp.win(id) from public.matches where league_id = pg_temp.lid(19) and id <> pg_temp.match_of(19, 3, 4);
select throws_ok(format($$update public.matches set status = 'FINISHED', home_score = 3, away_score = 0 where id = %L$$, pg_temp.match_of(19, 3, 4)),
  'P0001', 'probe_outbox', 'M14: an error of the mail insert other than 22023 fails the result write');
drop trigger probe_outbox on public.email_outbox;

select * from finish();
rollback;
