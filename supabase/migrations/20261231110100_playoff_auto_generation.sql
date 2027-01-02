-- migration: 20261231110100_playoff_auto_generation.sql
-- spec: specification/2026-12-29_1152-playoff-auto-generation-in-db.md (S157), design record S145 section 8; ranking in 20261231110000
--
-- The write side of the playoff automation: the bracket of a league playoff is built by the database when the last regular
-- match becomes FINISHED (league_stages.auto_generate), or on demand by the owner and admins. Additive only; the S151 functions
-- generate_bracket and configure_stage are replaced (same signatures and grants), no applied migration is edited.
--   1. tournament_store_bracket: the body of generate_bracket without the caller check (internal); generate_bracket calls it
--   2. build_playoff_bracket(league): ranks the table, builds the S148 bracket, stores it through tournament_store_bracket (internal)
--   3. playoff_notify_tie: one notification and one outbox mail per owner and admin when a tie blocks the playoff (internal)
--   4. the trigger playoff_auto_generate on matches
--   5. generate_playoff_bracket(league): the manual path (owner, admin)
--   6. configure_stage: a playoff added to a FINISHED league generates the bracket at once when the regular season is fully played
-- Errors: SQLSTATE 42501 with the code as the message (stage_not_ready, playoff_tie_blocks, not_league_admin, not_authenticated).

--
-- 1. the shared storing code path
--
create function public.tournament_store_bracket(p_league_id uuid, p_nodes jsonb, p_uid uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := p_uid;
  v_league public.leagues%rowtype;
  v_stage public.league_stages%rowtype;
  v_groups_stage public.league_stages%rowtype;
  v_problem text;
  v_teams uuid[];
  v_team_count integer;
  v_all_teams integer;
  v_rounds integer;
  v_size integer;
  v_byes integer;
  v_expected integer;
  v_seed_order uuid[];
  v_positions integer[];
  v_node public.bracket_nodes%rowtype;
  v_nodes integer;
  v_matches integer;
begin
  select * into v_league from public.leagues l where l.id = p_league_id;
  if not found then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  select * into v_stage from public.league_stages s where s.league_id = p_league_id and s.kind = 'knockout' for update;
  if not found or v_stage.generated_at is not null or v_league.status = 'FINISHED' then
    raise exception 'stage_not_ready' using errcode = '42501';
  end if;

  -- the state per format (S151 Behaviour)
  if v_league.format = 'groups_knockout' then
    select * into v_groups_stage from public.league_stages s where s.league_id = p_league_id and s.kind = 'groups';
    if not found or v_groups_stage.drawn_at is null
       or not exists (select 1 from public.matches m where m.stage_id = v_groups_stage.id)
       or exists (select 1 from public.matches m where m.stage_id = v_groups_stage.id and m.status <> 'FINISHED') then
      raise exception 'stage_not_ready' using errcode = '42501';
    end if;
  elsif v_league.format = 'knockout' then
    if v_stage.drawn_at is null then
      raise exception 'stage_not_ready' using errcode = '42501';
    end if;
  else
    if not exists (select 1 from public.matches m where m.league_id = p_league_id and m.stage_id is null)
       or exists (select 1 from public.matches m where m.league_id = p_league_id and m.stage_id is null and m.status <> 'FINISHED') then
      raise exception 'stage_not_ready' using errcode = '42501';
    end if;
  end if;

  -- structure and the teams in round 1
  begin
    v_problem := public.tournament_bracket_problem(p_nodes, v_stage.third_place_match);
    if v_problem is not null then
      raise exception 'bracket_invalid' using errcode = '23514', detail = v_problem;
    end if;
    select array_agg(t order by t), count(*) into v_teams, v_team_count
    from (select r.home_team_id as t from public.tournament_bracket_rows(p_nodes) r where r.node_round = 1 and r.node_kind = 'main' and r.home_team_id is not null
          union all
          select r.away_team_id from public.tournament_bracket_rows(p_nodes) r where r.node_round = 1 and r.node_kind = 'main' and r.away_team_id is not null) as q;
    select max(r.node_round) into v_rounds from public.tournament_bracket_rows(p_nodes) r where r.node_kind = 'main';
  exception
    when invalid_text_representation or numeric_value_out_of_range or datetime_field_overflow or invalid_datetime_format
         or invalid_parameter_value or null_value_not_allowed then
      raise exception 'bracket_invalid' using errcode = '23514', detail = 'a node value has the wrong type';
  end;
  v_size := power(2, v_rounds)::integer;
  v_byes := v_size - v_team_count;

  -- every team once, all of this league
  if (select count(distinct t) from unnest(v_teams) as t) <> v_team_count
     or (select count(*) from public.teams t where t.league_id = p_league_id and t.id = any (v_teams)) <> v_team_count then
    raise exception 'bracket_invalid' using errcode = '23514', detail = 'a team is repeated or not a team of the league';
  end if;

  if v_league.format = 'groups_knockout' then
    select count(*) * coalesce(v_stage.qualifiers_per_group, 0) + coalesce(v_stage.best_next_placed, 0) into v_expected
    from public.league_groups g where g.stage_id = v_groups_stage.id;
    if v_team_count <> v_expected
       or (select count(*) from public.league_group_teams gt join public.league_groups g on g.id = gt.group_id
           where g.stage_id = v_groups_stage.id and gt.team_id = any (v_teams)) <> v_team_count then
      raise exception 'bracket_invalid' using errcode = '23514', detail = 'the teams must be exactly Q teams (g * q + k), each drawn into a group of the stage';
    end if;
  elsif v_league.format = 'knockout' then
    select count(*) into v_all_teams from public.teams t where t.league_id = p_league_id;
    select array(select (e ->> 'team_id')::uuid from jsonb_array_elements(d.result -> 'seeds') as e order by (e ->> 'seed')::integer)
    into v_seed_order
    from public.league_draws d
    where d.stage_id = v_stage.id and d.kind = 'seeding' and d.reset_at is null
    order by d.number desc limit 1;
    -- round 1 follows the drawn order at the standard positions of S145 section 5: node p holds the seeds order[2p - 1] and
    -- order[2p] (seed 1 and seed 2 can meet only in the final), a seed above the team count is a bye, every other side is
    -- seed:n with the team of the drawn list at n
    v_positions := public.tournament_seed_positions(v_size);
    if v_team_count <> v_all_teams
       or v_seed_order is null
       or exists (select 1 from public.tournament_bracket_rows(p_nodes) r
                  where r.node_round = 1 and r.node_kind = 'main'
                    and not (public.tournament_seed_side_ok(r.home_source, r.home_team_id, v_positions[2 * r.node_position - 1], v_team_count, v_seed_order)
                             and public.tournament_seed_side_ok(r.away_source, r.away_team_id, v_positions[2 * r.node_position], v_team_count, v_seed_order))) then
      raise exception 'bracket_invalid' using errcode = '23514', detail = 'round 1 does not follow the drawn seed order at the standard positions';
    end if;
  else
    -- playoff: the N qualifiers of the table at the standard positions of S145 section 5, like seed:n (node p holds the places
    -- order[2p - 1] and order[2p], a place above N is a bye, so places are distinct, in 1 .. N and byes meet the top places);
    -- which team stands behind table:n is the app's (S151 Non-goals)
    v_positions := public.tournament_seed_positions(v_size);
    if v_team_count <> v_stage.playoff_qualifiers
       or exists (select 1 from public.tournament_bracket_rows(p_nodes) r
                  where r.node_round = 1 and r.node_kind = 'main'
                    and not (public.tournament_place_side_ok(r.home_source, v_positions[2 * r.node_position - 1], v_team_count)
                             and public.tournament_place_side_ok(r.away_source, v_positions[2 * r.node_position], v_team_count))) then
      raise exception 'bracket_invalid' using errcode = '23514', detail = 'the playoff teams or places do not fit the settings (standard positions table:n)';
    end if;
  end if;

  -- write the nodes, the links, the bye winners and the matches that are already complete
  begin
    insert into public.bracket_nodes (stage_id, round, position, kind, home_source, away_source, home_team_id, away_team_id, planned_at, court)
    select v_stage.id, r.node_round, r.node_position, r.node_kind, r.home_source, r.away_source, r.home_team_id, r.away_team_id,
           r.planned_at, r.court
    from public.tournament_bracket_rows(p_nodes) r;
  exception
    when check_violation or not_null_violation or unique_violation then
      raise exception 'bracket_invalid' using errcode = '23514', detail = 'a node value is refused by the table';
  end;

  update public.bracket_nodes n
  set next_node_id = t.id, next_slot = r.next_slot
  from public.tournament_bracket_rows(p_nodes) r
  join public.bracket_nodes t on t.stage_id = v_stage.id and t.kind = 'main' and t.round = r.next_round and t.position = r.next_position
  where n.stage_id = v_stage.id and n.kind = r.node_kind and n.round = r.node_round and n.position = r.node_position
    and r.next_round is not null;
  update public.bracket_nodes n
  set loser_next_node_id = t.id, loser_next_slot = r.loser_slot
  from public.tournament_bracket_rows(p_nodes) r
  join public.bracket_nodes t on t.stage_id = v_stage.id and t.kind = 'third_place' and t.round = r.loser_round and t.position = r.loser_position
  where n.stage_id = v_stage.id and n.kind = r.node_kind and n.round = r.node_round and n.position = r.node_position
    and r.loser_round is not null;

  for v_node in
    select * from public.bracket_nodes n
    where n.stage_id = v_stage.id and n.round = 1 and n.kind = 'main' and (n.home_source = 'bye' or n.away_source = 'bye')
    order by n.position
  loop
    update public.bracket_nodes set winner_team_id = coalesce(v_node.home_team_id, v_node.away_team_id) where id = v_node.id;
    perform public.tournament_set_node_slot(v_node.next_node_id, v_node.next_slot, coalesce(v_node.home_team_id, v_node.away_team_id));
  end loop;

  for v_node in
    select * from public.bracket_nodes n
    where n.stage_id = v_stage.id and n.home_team_id is not null and n.away_team_id is not null and n.match_id is null
    order by n.round, n.position
  loop
    perform public.tournament_create_node_match(v_node.id);
  end loop;

  update public.league_stages set generated_at = now(), updated_at = now(), updated_by = v_uid where id = v_stage.id;

  select count(*) into v_nodes from public.bracket_nodes n where n.stage_id = v_stage.id;
  select count(*) into v_matches from public.matches m where m.stage_id = v_stage.id;
  return jsonb_build_object('stage_id', v_stage.id, 'nodes', v_nodes, 'matches', v_matches, 'byes', v_byes);
end;
$$;

comment on function public.tournament_store_bracket(uuid, jsonb, uuid) is 'S157: the body of generate_bracket (S151) without the caller check: validates the node list against the league and stage state, writes the nodes, links, bye winners and the matches whose teams are known, sets generated_at; p_uid is the actor stored in updated_by (the caller, auth.uid(); on the trigger path the user who wrote the result, or null for cron or postgres). Used by generate_bracket and build_playoff_bracket, so both paths store a bracket the same way. Internal. Security definer, search_path empty.';
revoke all on function public.tournament_store_bracket(uuid, jsonb, uuid) from public, anon, authenticated;

create or replace function public.generate_bracket(p_league_id uuid, p_nodes jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.tournament_admin_league(p_league_id);
  return public.tournament_store_bracket(p_league_id, p_nodes, auth.uid());
end;
$$;

--
-- 2. build_playoff_bracket
--
create function public.build_playoff_bracket(p_league_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_league public.leagues%rowtype;
  v_stage public.league_stages%rowtype;
  v_n integer;
  v_top uuid[];
  v_tied uuid[];
  v_nodes jsonb;
begin
  select * into v_league from public.leagues l where l.id = p_league_id for no key update;
  if not found or v_league.format <> 'league' or v_league.archived_at is not null or v_league.status = 'FINISHED' then
    return jsonb_build_object('result', 'not_ready');
  end if;
  select * into v_stage from public.league_stages s where s.league_id = p_league_id and s.kind = 'knockout' for update;
  if not found or v_stage.playoff_qualifiers is null or v_stage.generated_at is not null then
    return jsonb_build_object('result', 'not_ready');
  end if;
  -- the regular season is over: at least one match, every one FINISHED
  if not exists (select 1 from public.matches m where m.league_id = p_league_id and m.stage_id is null)
     or exists (select 1 from public.matches m where m.league_id = p_league_id and m.stage_id is null and m.status <> 'FINISHED') then
    return jsonb_build_object('result', 'not_ready');
  end if;
  v_n := v_stage.playoff_qualifiers;

  select array_agg(r.team_id order by r.rank) filter (where r.rank <= v_n),
         array_agg(r.team_id order by r.rank) filter (where r.blocking)
  into v_top, v_tied
  from public.playoff_rank_table(p_league_id) r;
  if coalesce(cardinality(v_top), 0) < v_n then
    return jsonb_build_object('result', 'not_ready');
  end if;
  if v_tied is not null then
    return jsonb_build_object('result', 'blocked', 'teams', to_jsonb(v_tied));
  end if;

  v_nodes := public.tournament_playoff_nodes(v_top, v_stage.third_place_match, v_stage.round_dates, v_stage.first_match_at);
  return public.tournament_store_bracket(p_league_id, v_nodes, auth.uid()) || jsonb_build_object('result', 'generated');
end;
$$;
comment on function public.build_playoff_bracket(uuid) is 'S157: ranks the regular season (playoff_rank_table), and when no tie blocks the top N builds the S148 bracket (tournament_playoff_nodes) and stores it through tournament_store_bracket, the code path of generate_bracket. Returns {result: generated, stage_id, nodes, matches, byes}, {result: blocked, teams: [ids of the tied teams]} without writing, or {result: not_ready} without writing (no playoff stage with qualifiers, bracket exists, not a league, archived or FINISHED, the regular season is not over, fewer than N teams); it raises no exception for these expected outcomes. Internal: no API execute. Security definer, search_path empty.';
revoke all on function public.build_playoff_bracket(uuid) from public, anon, authenticated;

--
-- 3. the tie notification
--
create function public.playoff_notify_tie(p_league_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  v_stage uuid;
  v_member record;
begin
  select l.name into v_name from public.leagues l where l.id = p_league_id;
  select s.id into v_stage from public.league_stages s where s.league_id = p_league_id and s.kind = 'knockout';
  for v_member in
    select distinct lm.user_id from public.league_members lm
    where lm.league_id = p_league_id and lm.role in ('owner', 'admin') and not public.is_system_user(lm.user_id)
  loop
    insert into public.user_notifications (user_id, league_id, kind)
    select v_member.user_id, p_league_id, 'playoff_tie'
    where not exists (select 1 from public.user_notifications n
                      where n.user_id = v_member.user_id and n.league_id = p_league_id and n.kind = 'playoff_tie');
    -- one mail per league, stage and recipient (the key repeats, so a second block never sends again)
    -- a member without a deliverable address (enqueue_email: 22023) gets the notification row but no mail; the result write must not fail for it
    begin
      perform public.enqueue_email(
        'playoff_tie', v_member.user_id, null::text,
        jsonb_build_object('leagueName', regexp_replace(left(v_name, 200), '[\x01-\x1f\x7f]', ' ', 'g'), 'leagueId', p_league_id::text),
        'playoff_tie:' || p_league_id::text || ':' || v_stage::text || ':' || v_member.user_id::text);
    exception when sqlstate '22023' then
      null;
    end;
  end loop;
end;
$$;
comment on function public.playoff_notify_tie(uuid) is 'S157: one user_notifications row (kind playoff_tie, once per user and league) and one S104 outbox mail (template playoff_tie, key playoff_tie:<league>:<stage>:<user>) for each owner and admin of the league; a member whose address enqueue_email refuses (22023) gets the notification row and no mail. Internal. Security definer, search_path empty.';
revoke all on function public.playoff_notify_tie(uuid) from public, anon, authenticated;

--
-- 4. the trigger: the last regular match becomes FINISHED
--
create function public.playoff_auto_generate()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_stage public.league_stages%rowtype;
  v_result jsonb;
begin
  -- one writer at a time: two last matches finished in parallel transactions cannot both miss the other
  perform 1 from public.leagues l where l.id = new.league_id and l.format = 'league' and l.archived_at is null for no key update;
  if not found then
    return new;
  end if;
  select * into v_stage from public.league_stages s where s.league_id = new.league_id and s.kind = 'knockout';
  if not found or not v_stage.auto_generate or v_stage.generated_at is not null or v_stage.playoff_qualifiers is null then
    return new;
  end if;
  if exists (select 1 from public.matches m where m.league_id = new.league_id and m.stage_id is null and m.status <> 'FINISHED') then
    return new;
  end if;

  -- expected outcomes (not ready, blocking tie) come back as a result and raise nothing; an unexpected error fails the result write
  v_result := public.build_playoff_bracket(new.league_id);
  if v_result ->> 'result' = 'blocked' then
    perform public.playoff_notify_tie(new.league_id);
  end if;
  return new;
end;
$$;
comment on function public.playoff_auto_generate() is 'S157: AFTER UPDATE OF status on matches, when a match without a stage becomes FINISHED: in a league (format league, not archived) whose playoff stage has auto_generate, qualifiers and no bracket, and whose regular matches are all FINISHED, builds the bracket in the same transaction (build_playoff_bracket); a tie that blocks the top N writes no node and notifies each owner and admin (playoff_notify_tie). The league stays STARTED (the S151 finish rule waits for the final). A correction of a FINISHED result does not fire it; the automation catches no error except the 22023 mail refusal inside playoff_notify_tie (the notification row stays): expected outcomes (not ready, blocking tie) are results of build_playoff_bracket, an unexpected error fails the result write. Security definer, search_path empty.';
revoke execute on function public.playoff_auto_generate() from public, anon, authenticated;

create trigger playoff_auto_generate
  after update of status on public.matches
  for each row
  when (old.status is distinct from 'FINISHED' and new.status = 'FINISHED' and new.stage_id is null)
  execute function public.playoff_auto_generate();

--
-- 5. the manual path
--
create function public.generate_playoff_bracket(p_league_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  perform public.tournament_admin_league(p_league_id);
  v_result := public.build_playoff_bracket(p_league_id);
  if v_result ->> 'result' = 'not_ready' then
    raise exception 'stage_not_ready' using errcode = '42501';
  end if;
  if v_result ->> 'result' = 'blocked' then
    raise exception 'playoff_tie_blocks' using errcode = '42501', detail = (v_result -> 'teams')::text;
  end if;
  return v_result - 'result';
end;
$$;
comment on function public.generate_playoff_bracket(uuid) is 'S157: league owner or admin builds the playoff bracket of a league from the regular season table (S145 section 8: no automation, after the tie dialog, or a reopened FINISHED league); the same code path as the automation. Returns {stage_id, nodes, matches, byes}. Errors (42501): not_authenticated, not_league_admin, league_state_forbids_stage (archived), stage_not_ready (no playoff stage with qualifiers, bracket exists, regular season not over), playoff_tie_blocks (a tie includes a place 1 to N; detail lists the team ids; decide it with set_manual_ranks scope playoff). Security definer, search_path empty.';
revoke all on function public.generate_playoff_bracket(uuid) from public, anon;
grant execute on function public.generate_playoff_bracket(uuid) to authenticated;

--
-- 6. configure_stage (S151) with the reopened FINISHED league
--
create or replace function public.configure_stage(p_league_id uuid, p_kind public.stage_kind, p_settings jsonb)
returns public.league_stages
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_league public.leagues%rowtype;
  v_old public.league_stages%rowtype;
  v_row public.league_stages%rowtype;
  v_key text;
  v_settings jsonb := coalesce(p_settings, '{}'::jsonb);
  v_position smallint;
  v_teams integer;
  v_sizes integer[];
  v_exists boolean;
begin
  v_league := public.tournament_admin_league(p_league_id);

  if jsonb_typeof(v_settings) <> 'object' then
    raise exception 'stage_shape_invalid' using errcode = '23514';
  end if;

  select * into v_old from public.league_stages s where s.league_id = p_league_id and s.kind = p_kind for update;
  v_exists := found;

  -- the kind must fit the format (the shape trigger checks it too)
  if (p_kind = 'groups' and v_league.format <> 'groups_knockout') then
    raise exception 'stage_shape_invalid' using errcode = '23514';
  end if;

  -- never once the bracket exists. A playoff (league format): any state but archived. A tournament: the groups stage
  -- while PLANNED; the knockout stage while PLANNED or STARTED, so its qualifiers can still be fixed after the draw
  -- (a started tournament must never get stuck without a bracket that fits)
  if v_exists and v_old.generated_at is not null then
    raise exception 'league_state_forbids_stage' using errcode = '42501';
  end if;
  if v_league.format <> 'league'
     and not (v_league.status = 'PLANNED' or (p_kind = 'knockout' and v_league.status = 'STARTED')) then
    raise exception 'league_state_forbids_stage' using errcode = '42501';
  end if;

  v_position := case when p_kind = 'groups' or v_league.format = 'knockout' then 1 else 2 end;

  if v_exists then
    v_row := v_old;
  else
    v_row.third_place_match := true;
    v_row.courts := 2;
    v_row.slot_minutes := 50;
    v_row.stage_break_minutes := 15;
    v_row.auto_generate := true;
  end if;

  begin
    for v_key in select k from jsonb_object_keys(v_settings) as k loop
      case v_key
        when 'qualifiers_per_group' then v_row.qualifiers_per_group := public.tournament_setting_int(v_settings, v_key, 1, 7, true);
        when 'best_next_placed' then v_row.best_next_placed := public.tournament_setting_int(v_settings, v_key, 0, 15, true);
        when 'playoff_qualifiers' then v_row.playoff_qualifiers := public.tournament_setting_int(v_settings, v_key, 2, 16, true);
        when 'courts' then v_row.courts := public.tournament_setting_int(v_settings, v_key, 1, 8, false);
        when 'slot_minutes' then v_row.slot_minutes := public.tournament_setting_int(v_settings, v_key, 30, 180, false);
        when 'stage_break_minutes' then v_row.stage_break_minutes := public.tournament_setting_int(v_settings, v_key, 0, 120, false);
        when 'third_place_match' then
          if jsonb_typeof(v_settings -> v_key) <> 'boolean' then
            raise exception 'stage_shape_invalid' using errcode = '23514';
          end if;
          v_row.third_place_match := (v_settings ->> v_key)::boolean;
        when 'auto_generate' then
          if jsonb_typeof(v_settings -> v_key) <> 'boolean' then
            raise exception 'stage_shape_invalid' using errcode = '23514';
          end if;
          v_row.auto_generate := (v_settings ->> v_key)::boolean;
        when 'first_match_at' then
          if jsonb_typeof(v_settings -> v_key) = 'null' then
            v_row.first_match_at := null;
          elsif jsonb_typeof(v_settings -> v_key) = 'string' then
            v_row.first_match_at := (v_settings ->> v_key)::timestamptz;
          else
            raise exception 'stage_shape_invalid' using errcode = '23514';
          end if;
        when 'round_dates' then
          if jsonb_typeof(v_settings -> v_key) = 'null' then
            v_row.round_dates := null;
          elsif jsonb_typeof(v_settings -> v_key) = 'array'
                and not exists (select 1 from jsonb_array_elements(v_settings -> v_key) e where jsonb_typeof(e) <> 'string') then
            v_row.round_dates := array(select e::date from jsonb_array_elements_text(v_settings -> v_key) as e);
          else
            raise exception 'stage_shape_invalid' using errcode = '23514';
          end if;
        when 'match_rules' then
          if jsonb_typeof(v_settings -> v_key) = 'null' then
            v_row.match_rules := null;
          else
            v_row.match_rules := v_settings -> v_key;
          end if;
        else
          raise exception 'stage_shape_invalid' using errcode = '23514';
      end case;
    end loop;
  exception
    when invalid_datetime_format or datetime_field_overflow or invalid_text_representation or numeric_value_out_of_range then
      raise exception 'stage_shape_invalid' using errcode = '23514';
  end;

  -- which settings belong to which stage
  if p_kind = 'groups' then
    if v_row.qualifiers_per_group is not null or v_row.best_next_placed is not null or v_row.playoff_qualifiers is not null
       or v_row.round_dates is not null then
      raise exception 'stage_shape_invalid' using errcode = '23514';
    end if;
  elsif v_league.format = 'groups_knockout' then
    if v_row.qualifiers_per_group is null or v_row.playoff_qualifiers is not null or v_row.round_dates is not null then
      raise exception 'stage_shape_invalid' using errcode = '23514';
    end if;
    v_row.best_next_placed := coalesce(v_row.best_next_placed, 0);
    -- q and k against the groups that are already drawn (draw_groups checks the planned sizes before the draw)
    v_sizes := array(select (select count(*) from public.league_group_teams gt where gt.group_id = g.id)::integer
                     from public.league_groups g join public.league_stages gs on gs.id = g.stage_id
                     where gs.league_id = p_league_id and gs.kind = 'groups'
                     order by g.position);
    if cardinality(v_sizes) > 0
       and not public.tournament_qualifiers_fit(v_row.qualifiers_per_group, v_row.best_next_placed, v_sizes) then
      raise exception 'stage_shape_invalid' using errcode = '23514';
    end if;
  elsif v_league.format = 'knockout' then
    if v_row.qualifiers_per_group is not null or v_row.best_next_placed is not null or v_row.playoff_qualifiers is not null
       or v_row.round_dates is not null then
      raise exception 'stage_shape_invalid' using errcode = '23514';
    end if;
  else
    -- playoff of a league
    select count(*) into v_teams from public.teams t where t.league_id = p_league_id and not public.team_is_declined(t);
    if v_row.playoff_qualifiers is null or v_row.playoff_qualifiers > v_teams
       or v_row.qualifiers_per_group is not null or v_row.best_next_placed is not null then
      raise exception 'stage_shape_invalid' using errcode = '23514';
    end if;
  end if;

  if v_exists then
    update public.league_stages s
    set qualifiers_per_group = v_row.qualifiers_per_group, best_next_placed = v_row.best_next_placed,
        playoff_qualifiers = v_row.playoff_qualifiers, third_place_match = v_row.third_place_match,
        courts = v_row.courts, slot_minutes = v_row.slot_minutes, stage_break_minutes = v_row.stage_break_minutes,
        first_match_at = v_row.first_match_at, round_dates = v_row.round_dates, auto_generate = v_row.auto_generate,
        match_rules = v_row.match_rules, updated_at = now(), updated_by = v_uid
    where s.id = v_old.id
    returning * into v_row;
  else
    insert into public.league_stages (league_id, kind, position, qualifiers_per_group, best_next_placed, playoff_qualifiers,
                                      third_place_match, courts, slot_minutes, stage_break_minutes, first_match_at,
                                      round_dates, auto_generate, match_rules, created_by, updated_by)
    values (p_league_id, p_kind, v_position, v_row.qualifiers_per_group, v_row.best_next_placed, v_row.playoff_qualifiers,
            v_row.third_place_match, v_row.courts, v_row.slot_minutes, v_row.stage_break_minutes, v_row.first_match_at,
            v_row.round_dates, v_row.auto_generate, v_row.match_rules, v_uid, v_uid)
    returning * into v_row;
  end if;

  -- a playoff added to a FINISHED league reopens it (S145 T15). S157: the bracket is built at once when the regular season is fully
  -- played; a tie that blocks the playoff leaves the league STARTED without nodes (the app shows the tie dialog, then calls
  -- generate_playoff_bracket)
  if v_league.format = 'league' and v_league.status = 'FINISHED' then
    update public.league_stages
    set finished_at_before_playoff = coalesce(finished_at_before_playoff, v_league.finished_at)
    where id = v_row.id
    returning * into v_row;
    update public.leagues set status = 'STARTED', finished_at = null where id = p_league_id;
    -- regardless of auto_generate: the regular season is fully played when the league was FINISHED; with unplayed regular matches
    -- (a league finished by hand) build_playoff_bracket returns not_ready and only the reopen happens; a tie leaves STARTED, no nodes
    perform public.build_playoff_bracket(p_league_id);
    select * into v_row from public.league_stages s where s.id = v_row.id;
  end if;

  return v_row;
end;
$$;

comment on function public.configure_stage(uuid, public.stage_kind, jsonb) is 'S151: league owner or admin creates or updates the stage of a kind from typed settings (qualifiers_per_group, best_next_placed, playoff_qualifiers, third_place_match, courts, slot_minutes, stage_break_minutes, first_match_at, round_dates, auto_generate, match_rules; absent keys stay). A tournament groups stage while PLANNED, a tournament knockout stage while PLANNED or STARTED, a playoff in any state but archived, never once the bracket exists or for an archived league (42501 league_state_forbids_stage); a wrong shape is 23514 stage_shape_invalid. A playoff added to a FINISHED league stores finished_at_before_playoff, sets STARTED and clears finished_at; S157: when the regular season is fully played it then builds the bracket at once, whatever auto_generate says (a blocking tie or unplayed regular matches leave the league STARTED without nodes, no notification). Security definer, search_path empty.';
