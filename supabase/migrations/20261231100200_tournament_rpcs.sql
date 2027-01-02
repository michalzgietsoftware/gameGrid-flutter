-- migration: 20261231100200_tournament_rpcs.sql
-- spec: specification/2026-12-29_1130-tournament-rpcs-and-advancement.md (S151), design record S145, schema S150
--
-- The write side of tournaments: the RPCs of owners and admins. The advancement trigger, the lifecycle rule and the
-- result locks are in the next migration (20261231100300). Additive only; no applied migration is edited.
--   0. league_stages.playoff_tie_order: the owner's order of tied teams for a league playoff (written only by set_manual_ranks)
--   1. internal helpers (no API execute): admin check, invitation check, group sizes, qualifier fit, random draw, seeding
--      positions, bracket checks, node match creation, the draw steps shared by both draws
--   2. configure_stage, remove_stage
--   3. draw_groups, draw_seeding
--   4. generate_group_schedule, set_manual_ranks
--   5. generate_bracket, delete_bracket
--   6. generate_league_schedule: refuses a tournament and a league whose playoff bracket exists, never deletes stage matches
--
-- Every RPC: security definer, search_path empty, revoke from public and anon, execute for authenticated, auth.uid()
-- checked first, owner or admin through has_league_role, the league row locked (for no key update). No dynamic SQL.
-- Errors: SQLSTATE 42501 (state and permission), 23514 (shape of the input) or P0002 (stage_not_found) with the code as the message.

--
-- 0. the playoff tie order (S157 reads it): an ordered team list on the playoff stage, written only by set_manual_ranks
--
alter table public.league_stages add column playoff_tie_order uuid[] null;
comment on column public.league_stages.playoff_tie_order is 'S151: the owner''s order of tied teams for a league playoff (best first); written only by set_manual_ranks(scope playoff) while the bracket does not exist; readable like the stage row.';

--
-- 1. helpers
--

-- the caller is owner or admin of the league and the league is not archived; returns the league row, locked
create function public.tournament_admin_league(p_league_id uuid)
returns public.leagues
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_league public.leagues%rowtype;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if not public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;
  select * into v_league from public.leagues l where l.id = p_league_id for no key update;
  if not found then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;
  if v_league.archived_at is not null then
    raise exception 'league_state_forbids_stage' using errcode = '42501';
  end if;
  return v_league;
end;
$$;
comment on function public.tournament_admin_league(uuid) is 'S151: raises not_authenticated or not_league_admin (42501) unless the caller is owner or admin of the league, league_state_forbids_stage (42501) for an archived league; returns the league row locked for no key update. Internal. Security definer, search_path empty.';
revoke execute on function public.tournament_admin_league(uuid) from public, anon, authenticated;

-- S150 D4: a pending or declined invitation entry blocks a draw
create function public.tournament_has_open_invitations(p_league_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.teams t
    where t.league_id = p_league_id
      and (public.team_is_declined(t)
           or (t.added_for_link
               and exists (select 1 from public.team_link_requests r where r.team_id = t.id and r.status = 'pending')))
  );
$$;
comment on function public.tournament_has_open_invitations(uuid) is 'S151 (S150 decision D4): true when the league has a declined invitation entry or an entry added for a link request that is still pending. Internal. Security definer, search_path empty.';
revoke execute on function public.tournament_has_open_invitations(uuid) from public, anon, authenticated;

-- S145 section 3: the group sizes (the first n mod g groups get one more team), null when the count is refused.
-- Valid: 1 to 16 groups, base = n / g >= 3, and base + 1 <= 8 or (n mod g = 0 and base <= 8). The Dart rule (S146) is the same.
create function public.tournament_group_sizes(p_teams integer, p_groups integer)
returns integer[]
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_base integer;
  v_extra integer;
begin
  if p_teams is null or p_groups is null or p_teams < 1 or p_groups < 1 or p_groups > 16 then
    return null;
  end if;
  v_base := p_teams / p_groups;
  v_extra := p_teams % p_groups;
  if not (v_base >= 3 and (v_base + 1 <= 8 or (v_extra = 0 and v_base <= 8))) then
    return null;
  end if;
  return array(select case when i <= v_extra then v_base + 1 else v_base end from generate_series(1, p_groups) as i);
end;
$$;
comment on function public.tournament_group_sizes(integer, integer) is 'S151: group sizes of S145 section 3 (base = n / g, the first n mod g groups get base + 1; valid when 3 <= base and (base + 1 <= 8 or (n mod g = 0 and base <= 8)); at most 16 groups); null when refused. Internal.';
revoke execute on function public.tournament_group_sizes(integer, integer) from public, anon, authenticated;

-- S145 section 4: the qualifiers fit the group sizes: 1 <= q <= smallest group - 1, 0 <= k <= groups - 1, Q = groups * q + k >= 2
create function public.tournament_qualifiers_fit(p_q integer, p_k integer, p_sizes integer[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_q is not null and p_k is not null and coalesce(array_length(p_sizes, 1), 0) > 0
    and p_q between 1 and (select min(s) from unnest(p_sizes) as s) - 1
    and p_k between 0 and array_length(p_sizes, 1) - 1
    and array_length(p_sizes, 1) * p_q + p_k >= 2;
$$;
comment on function public.tournament_qualifiers_fit(integer, integer, integer[]) is 'S151: qualifiers_per_group q and best_next_placed k fit the group sizes (S145 section 4: 1 <= q <= smallest size - 1, 0 <= k <= groups - 1, groups * q + k >= 2). Internal.';
revoke execute on function public.tournament_qualifiers_fit(integer, integer, integer[]) from public, anon, authenticated;

-- the standard seeding positions of S145 section 5 for a bracket of p_size (a power of two): order(2) = [1, 2],
-- order(2m) = for s in order(m): [s, 2m + 1 - s]; round 1 node p holds the seeds order[2p - 1] and order[2p]
create function public.tournament_seed_positions(p_size integer)
returns integer[]
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_order integer[] := array[1, 2];
  v_next integer[];
  v_m integer := 2;
  v_seed integer;
begin
  while v_m < p_size loop
    v_next := '{}'::integer[];
    foreach v_seed in array v_order loop
      v_next := v_next || v_seed || (2 * v_m + 1 - v_seed);
    end loop;
    v_order := v_next;
    v_m := v_m * 2;
  end loop;
  return v_order;
end;
$$;
comment on function public.tournament_seed_positions(integer) is 'S151: the standard seeding order of S145 section 5 for a bracket of 2^r places (order(2) = [1, 2], order(2m) = for s in order(m): [s, 2m + 1 - s]); seed 1 and seed 2 can meet only in the final. Internal.';
revoke execute on function public.tournament_seed_positions(integer) from public, anon, authenticated;

-- one side of a round 1 node of a knockout bracket: the seed of the standard position (a bye above the team count),
-- its label seed:n and the team of the drawn order. No cast of caller text.
create function public.tournament_seed_side_ok(p_source text, p_team uuid, p_seed integer, p_count integer, p_seed_order uuid[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case when p_seed > p_count then p_source = 'bye' and p_team is null
              else p_source = 'seed:' || p_seed and p_team is not null and p_team = p_seed_order[p_seed] end;
$$;
comment on function public.tournament_seed_side_ok(text, uuid, integer, integer, uuid[]) is 'S151: a side of a round 1 knockout node is right when it is the bye (seed above the team count, no team) or seed:n with the team of the drawn order at n. Internal.';
revoke execute on function public.tournament_seed_side_ok(text, uuid, integer, integer, uuid[]) from public, anon, authenticated;

-- one side of a round 1 node of a playoff bracket: the place of the standard position (a bye above the team count) and its
-- label table:n. No cast of caller text.
create function public.tournament_place_side_ok(p_source text, p_place integer, p_count integer)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case when p_place > p_count then p_source = 'bye' else p_source = 'table:' || p_place end;
$$;
comment on function public.tournament_place_side_ok(text, integer, integer) is 'S151: a side of a round 1 playoff node is right when it is the bye (place above the team count) or table:n for the place of the standard position. Internal.';
revoke execute on function public.tournament_place_side_ok(text, integer, integer) from public, anon, authenticated;

-- the teams of a league, sorted by id (the base of both draws)
create function public.tournament_league_team_ids(p_league_id uuid)
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(t.id order by t.id), '{}'::uuid[]) from public.teams t where t.league_id = p_league_id;
$$;
comment on function public.tournament_league_team_ids(uuid) is 'S151: the team ids of a league sorted by id (empty array when none). Internal. Security definer, search_path empty.';
revoke execute on function public.tournament_league_team_ids(uuid) from public, anon, authenticated;

-- the first steps of both draws: lock the stage of the kind (the row has null fields when it does not exist yet),
-- refuse a drawn stage and an open invitation entry (S150 D4)
create function public.tournament_open_draw(p_league_id uuid, p_kind public.stage_kind)
returns public.league_stages
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_stage public.league_stages%rowtype;
begin
  select * into v_stage from public.league_stages s where s.league_id = p_league_id and s.kind = p_kind for update;
  if found and v_stage.drawn_at is not null then
    raise exception 'already_drawn' using errcode = '42501';
  end if;
  if public.tournament_has_open_invitations(p_league_id) then
    raise exception 'draw_invitations_open' using errcode = '42501';
  end if;
  return v_stage;
end;
$$;
comment on function public.tournament_open_draw(uuid, public.stage_kind) is 'S151: locks the stage of a kind for a draw (an all-null row when it does not exist), raises already_drawn when it is drawn and draw_invitations_open while a pending or declined invitation entry exists (42501). Internal. Security definer, search_path empty.';
revoke execute on function public.tournament_open_draw(uuid, public.stage_kind) from public, anon, authenticated;

-- the last steps of both draws: number the draw log row, insert it and stamp the stage; returns the draw number
create function public.tournament_log_draw(p_stage_id uuid, p_kind text, p_options jsonb, p_result jsonb, p_drawn_at timestamptz)
returns smallint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_number smallint;
begin
  select coalesce(max(d.number), 0) + 1 into v_number from public.league_draws d where d.stage_id = p_stage_id;
  insert into public.league_draws (stage_id, number, kind, options, result, drawn_at, drawn_by)
  values (p_stage_id, v_number, p_kind, p_options, p_result, p_drawn_at, v_uid);
  update public.league_stages set drawn_at = p_drawn_at, drawn_by = v_uid, updated_at = now(), updated_by = v_uid
  where id = p_stage_id;
  return v_number;
end;
$$;
comment on function public.tournament_log_draw(uuid, text, jsonb, jsonb, timestamptz) is 'S151: appends the numbered league_draws row of a draw and sets drawn_at and drawn_by on the stage; returns the draw number. Internal. Security definer, search_path empty.';
revoke execute on function public.tournament_log_draw(uuid, text, jsonb, jsonb, timestamptz) from public, anon, authenticated;

-- uniform random integer 0 .. n-1 from gen_random_bytes (rejection sampling, no modulo bias)
create function public.tournament_random_int(p_n integer)
returns integer
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_limit bigint;
  v_val bigint;
  v_bytes bytea;
begin
  if p_n is null or p_n < 1 then
    raise exception 'invalid_random_range' using errcode = '22023';
  end if;
  v_limit := 4294967296 - (4294967296 % p_n);
  loop
    v_bytes := extensions.gen_random_bytes(4);
    v_val := get_byte(v_bytes, 0)::bigint * 16777216 + get_byte(v_bytes, 1)::bigint * 65536
             + get_byte(v_bytes, 2)::bigint * 256 + get_byte(v_bytes, 3)::bigint;
    exit when v_val < v_limit;
  end loop;
  return (v_val % p_n)::integer;
end;
$$;
comment on function public.tournament_random_int(integer) is 'S151: uniform random integer from 0 to n-1 (cryptographic source gen_random_bytes, rejection sampling). Internal.';
revoke execute on function public.tournament_random_int(integer) from public, anon, authenticated;

-- Fisher-Yates shuffle (any element type: uuid lists and the group numbers)
create function public.tournament_shuffle(p_items anycompatiblearray)
returns anycompatiblearray
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_items p_items%type := p_items;
  v_pair p_items%type;
  v_j integer;
begin
  for v_i in reverse coalesce(array_length(v_items, 1), 0) .. 2 loop
    v_j := public.tournament_random_int(v_i) + 1;
    v_pair := array[v_items[v_j], v_items[v_i]];
    v_items[v_i] := v_pair[1];
    v_items[v_j] := v_pair[2];
  end loop;
  return v_items;
end;
$$;
comment on function public.tournament_shuffle(anycompatiblearray) is 'S151: Fisher-Yates shuffle of a list with tournament_random_int. Internal.';
revoke execute on function public.tournament_shuffle(anycompatiblearray) from public, anon, authenticated;

-- the draw of S145 section 3: seeded teams first, one per group, in random group order; the other teams are shuffled
-- and dealt into the free places, bigger groups first. One row per team: its group position (1 based) and the seeded flag.
create function public.tournament_plan_groups(p_team_ids uuid[], p_seeded uuid[], p_group_count integer)
returns table (group_position integer, team_id uuid, seeded boolean)
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_sizes integer[] := public.tournament_group_sizes(coalesce(array_length(p_team_ids, 1), 0), p_group_count);
  v_free integer[];
  v_order integer[];
  v_rest uuid[];
  v_k integer := 1;
begin
  if v_sizes is null then
    raise exception 'groups_invalid' using errcode = '23514';
  end if;
  v_free := v_sizes;
  -- random group order: the seeded teams take the groups in this order
  v_order := public.tournament_shuffle(array(select i from generate_series(1, p_group_count) as i));

  for v_pos in 1 .. coalesce(array_length(p_seeded, 1), 0) loop
    group_position := v_order[v_pos];
    v_free[group_position] := v_free[group_position] - 1;
    team_id := p_seeded[v_pos];
    seeded := true;
    return next;
  end loop;

  v_rest := public.tournament_shuffle(array(
    select t from unnest(p_team_ids) as t where not (t = any (coalesce(p_seeded, '{}'::uuid[])))));
  for v_pos in 1 .. p_group_count loop
    for v_slot in 1 .. v_free[v_pos] loop
      group_position := v_pos;
      team_id := v_rest[v_k];
      seeded := false;
      v_k := v_k + 1;
      return next;
    end loop;
  end loop;
end;
$$;
comment on function public.tournament_plan_groups(uuid[], uuid[], integer) is 'S151: the group draw of S145 section 3 as a pure plan (no table is written): seeded teams one per group in random group order, then the shuffled rest in the free places, bigger groups first. Internal.';
revoke execute on function public.tournament_plan_groups(uuid[], uuid[], integer) from public, anon, authenticated;

-- creates the match of a node once both teams are known (S145 section 5, lazy creation); returns the match id or null
create function public.tournament_create_node_match(p_node_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_node public.bracket_nodes%rowtype;
  v_stage public.league_stages%rowtype;
  v_match_id uuid;
begin
  select * into v_node from public.bracket_nodes n where n.id = p_node_id for update;
  if not found or v_node.match_id is not null or v_node.home_team_id is null or v_node.away_team_id is null then
    return null;
  end if;
  select * into v_stage from public.league_stages s where s.id = v_node.stage_id;
  insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status, stage_id, court)
  values (v_stage.league_id, v_node.home_team_id, v_node.away_team_id, coalesce(v_node.planned_at, now()),
          'SCHEDULED', v_stage.id, v_node.court)
  returning id into v_match_id;
  update public.bracket_nodes set match_id = v_match_id where id = v_node.id;
  return v_match_id;
end;
$$;
comment on function public.tournament_create_node_match(uuid) is 'S151: inserts the SCHEDULED match of a bracket node (stage_id, scheduled_at = coalesce(planned_at, now()), court) when both teams are known and the node has no match; returns its id, else null. Internal. Security definer, search_path empty.';
revoke execute on function public.tournament_create_node_match(uuid) from public, anon, authenticated;

-- puts a team into one slot of a node. A SCHEDULED match of the node follows in place (the match id stays); a node
-- that now has both teams and no match gets its match.
create function public.tournament_set_node_slot(p_node_id uuid, p_slot text, p_team_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_node public.bracket_nodes%rowtype;
begin
  select * into v_node from public.bracket_nodes n where n.id = p_node_id for update;
  if not found then
    return;
  end if;
  if (p_slot = 'home' and v_node.home_team_id is not distinct from p_team_id)
     or (p_slot = 'away' and v_node.away_team_id is not distinct from p_team_id) then
    return;
  end if;
  update public.bracket_nodes
  set home_team_id = case when p_slot = 'home' then p_team_id else home_team_id end,
      away_team_id = case when p_slot = 'away' then p_team_id else away_team_id end
  where id = v_node.id;
  if v_node.match_id is not null then
    update public.matches
    set home_team_id = case when p_slot = 'home' then p_team_id else home_team_id end,
        away_team_id = case when p_slot = 'away' then p_team_id else away_team_id end
    where id = v_node.match_id;
  end if;
  perform public.tournament_create_node_match(v_node.id);
end;
$$;
comment on function public.tournament_set_node_slot(uuid, text, uuid) is 'S151: writes a team into the home or away slot of a bracket node; the SCHEDULED match of the node follows in place (same id), a node with two teams and no match gets one. Internal. Security definer, search_path empty.';
revoke execute on function public.tournament_set_node_slot(uuid, text, uuid) from public, anon, authenticated;

-- the node list of generate_bracket as rows (the app sends next and loser_next as {round, position, slot})
create function public.tournament_bracket_rows(p_nodes jsonb)
returns table (
  node_round smallint, node_position smallint, node_kind text, home_source text, away_source text,
  home_team_id uuid, away_team_id uuid,
  next_round smallint, next_position smallint, next_slot text,
  loser_round smallint, loser_position smallint, loser_slot text,
  planned_at timestamptz, court smallint
)
language sql
stable
set search_path = ''
as $$
  select x.round, x.position, coalesce(x.kind, 'main'), x.home_source, x.away_source, x.home_team_id, x.away_team_id,
         case when jsonb_typeof(x.next) = 'object' then (x.next ->> 'round')::smallint end,
         case when jsonb_typeof(x.next) = 'object' then (x.next ->> 'position')::smallint end,
         case when jsonb_typeof(x.next) = 'object' then x.next ->> 'slot' end,
         case when jsonb_typeof(x.loser_next) = 'object' then (x.loser_next ->> 'round')::smallint end,
         case when jsonb_typeof(x.loser_next) = 'object' then (x.loser_next ->> 'position')::smallint end,
         case when jsonb_typeof(x.loser_next) = 'object' then x.loser_next ->> 'slot' end,
         x.planned_at, x.court
  from jsonb_to_recordset(p_nodes) as x(
    round smallint, position smallint, kind text, home_source text, away_source text,
    home_team_id uuid, away_team_id uuid, next jsonb, loser_next jsonb, planned_at timestamptz, court smallint);
$$;
comment on function public.tournament_bracket_rows(jsonb) is 'S151: the generate_bracket node list as rows; a malformed value raises the cast error, the caller turns it into bracket_invalid. Internal.';
revoke execute on function public.tournament_bracket_rows(jsonb) from public, anon, authenticated;

-- structure of a bracket: a full binary tree of 2^r leaves, the standard links, the source codes, byes only in round 1.
-- Returns null when it is sound, else a short reason (the detail of bracket_invalid).
create function public.tournament_bracket_problem(p_nodes jsonb, p_third boolean)
returns text
language plpgsql
stable
set search_path = ''
as $$
declare
  v_main integer;
  v_third integer;
  v_bad_kind integer;
  v_r integer;
  v_p integer;
  v_q integer;
begin
  if p_nodes is null or jsonb_typeof(p_nodes) <> 'array' or jsonb_array_length(p_nodes) not between 1 and 64 then
    return 'nodes must be an array of 1 to 64 nodes';
  end if;

  select max(r.node_round) filter (where r.node_kind = 'main'),
         count(*) filter (where r.node_kind = 'main'),
         count(*) filter (where r.node_kind = 'third_place'),
         count(*) filter (where r.node_kind not in ('main', 'third_place') or r.node_round is null or r.node_position is null)
  into v_r, v_main, v_third, v_bad_kind
  from public.tournament_bracket_rows(p_nodes) r;

  if v_bad_kind > 0 then
    return 'kind, round and position are required (kind main or third_place)';
  end if;
  if v_r is null or v_r not between 1 and 6 then
    return 'a bracket has 1 to 6 rounds';
  end if;
  v_p := power(2, v_r)::integer;
  if v_main <> v_p - 1 then
    return 'the main nodes must be a full tree of ' || (v_p - 1);
  end if;
  if exists (select 1 from public.tournament_bracket_rows(p_nodes) r
             where r.node_kind = 'main'
               and (r.node_round < 1 or r.node_position < 1 or r.node_position > v_p / power(2, r.node_round)::integer)) then
    return 'a main node is outside its round';
  end if;
  if (select count(distinct (r.node_round, r.node_position)) from public.tournament_bracket_rows(p_nodes) r
      where r.node_kind = 'main') <> v_main then
    return 'two main nodes share a round and position';
  end if;
  -- Q: the teams of round 1 (every side that is not a bye). With 3 qualifiers there is one semifinal loser only, so no third
  -- place node (owner decision 2026-12-30); it exists exactly when the match is on and round 1 holds at least 4 teams
  select coalesce(sum((r.home_source is distinct from 'bye')::integer + (r.away_source is distinct from 'bye')::integer), 0)
  into v_q
  from public.tournament_bracket_rows(p_nodes) r
  where r.node_kind = 'main' and r.node_round = 1;
  if v_third <> (case when p_third and v_q >= 4 then 1 else 0 end) then
    return 'the third place node must exist exactly when the third place match is on and round 1 holds at least 4 teams';
  end if;
  if v_third = 1 and not exists (select 1 from public.tournament_bracket_rows(p_nodes) r
                                 where r.node_kind = 'third_place' and r.node_round = v_r and r.node_position = 1) then
    return 'the third place node is in the last round at position 1';
  end if;

  -- links of the winners
  if exists (
    select 1 from public.tournament_bracket_rows(p_nodes) r
    where case
            when r.node_kind = 'main' and r.node_round < v_r then
              not coalesce(r.next_round = r.node_round + 1 and r.next_position = (r.node_position + 1) / 2
                           and r.next_slot = case when r.node_position % 2 = 1 then 'home' else 'away' end, false)
            else r.next_round is not null or r.next_position is not null or r.next_slot is not null
          end) then
    return 'the winner links are not the standard ones';
  end if;
  -- links of the semifinal losers
  if exists (
    select 1 from public.tournament_bracket_rows(p_nodes) r
    where case
            when r.node_kind = 'main' and r.node_round = v_r - 1 and v_third = 1 then
              not coalesce(r.loser_round = v_r and r.loser_position = 1
                           and r.loser_slot = case when r.node_position % 2 = 1 then 'home' else 'away' end, false)
            else r.loser_round is not null or r.loser_position is not null or r.loser_slot is not null
          end) then
    return 'the loser links are not the standard ones';
  end if;

  -- source codes of the nodes that are fed by other nodes. A side of a round 2 node fed by a round 1 bye node is either
  -- winner:1:p without a team, or (the S148 shape: "Round-1 bye nodes carry no match; their team is already placed in the round-2
  -- node") the source and the team id of the bye team of that feeder. Anything else is refused.
  if exists (
    select 1 from public.tournament_bracket_rows(p_nodes) r
    where (r.node_kind = 'main' and r.node_round >= 2
           and exists (
             select 1
             from (values (r.home_source, r.home_team_id, 2 * r.node_position - 1),
                          (r.away_source, r.away_team_id, 2 * r.node_position)) as s(src, team, feeder_pos)
             left join public.tournament_bracket_rows(p_nodes) f
               on f.node_kind = 'main' and f.node_round = r.node_round - 1 and f.node_position = s.feeder_pos
             where not coalesce(
               (s.src = 'winner:' || (r.node_round - 1) || ':' || s.feeder_pos and s.team is null)
               or (r.node_round = 2 and (f.home_source = 'bye') <> (f.away_source = 'bye')
                   and s.team = coalesce(f.home_team_id, f.away_team_id)
                   and s.src = case when f.home_source = 'bye' then f.away_source else f.home_source end),
               false)))
       or (r.node_kind = 'third_place'
           and (r.home_source is distinct from 'loser:' || (v_r - 1) || ':1'
                or r.away_source is distinct from 'loser:' || (v_r - 1) || ':2'))) then
    return 'the sources of a later round must be the winners (losers for the third place node) of the feeding nodes, or the bye team of a round 1 bye node';
  end if;

  -- round 1: no winner or loser source, never two byes, a team exactly where there is no bye; no team elsewhere
  if exists (
    select 1 from public.tournament_bracket_rows(p_nodes) r
    where r.node_kind = 'main' and r.node_round = 1
      and (coalesce(r.home_source, '') ~ '^(winner|loser):' or coalesce(r.away_source, '') ~ '^(winner|loser):'
           or (r.home_source = 'bye' and r.away_source = 'bye')
           or (r.home_source = 'bye') <> (r.home_team_id is null)
           or (r.away_source = 'bye') <> (r.away_team_id is null))) then
    return 'round 1 sources or teams are wrong (a bye has no team, a side without a bye has one)';
  end if;
  if exists (
    select 1 from public.tournament_bracket_rows(p_nodes) r
    where r.node_kind = 'third_place' and (r.home_team_id is not null or r.away_team_id is not null)) then
    return 'only round 1 nodes (and the bye team in round 2) carry teams';
  end if;
  if not exists (
    select 1 from public.tournament_bracket_rows(p_nodes) r
    where r.node_kind = 'main' and r.node_round = 1 and r.home_source <> 'bye' and r.away_source <> 'bye') then
    return 'round 1 needs at least one match';
  end if;
  return null;
end;
$$;
comment on function public.tournament_bracket_problem(jsonb, boolean) is 'S151: structure check of a generate_bracket node list (full binary tree of 2^r, standard links and source codes, byes only in round 1, a third place node exactly when wanted); returns null or a reason. Internal.';
revoke execute on function public.tournament_bracket_problem(jsonb, boolean) from public, anon, authenticated;

-- an integer setting of configure_stage: a JSON integer in the range, or null when allowed
create function public.tournament_setting_int(p_settings jsonb, p_key text, p_min integer, p_max integer, p_nullable boolean)
returns smallint
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_value jsonb := p_settings -> p_key;
  v_num numeric;
begin
  if jsonb_typeof(v_value) = 'null' then
    if p_nullable then
      return null;
    end if;
    raise exception 'stage_shape_invalid' using errcode = '23514';
  end if;
  if jsonb_typeof(v_value) is distinct from 'number' then
    raise exception 'stage_shape_invalid' using errcode = '23514';
  end if;
  v_num := (v_value #>> '{}')::numeric;
  if v_num <> trunc(v_num) or v_num < p_min or v_num > p_max then
    raise exception 'stage_shape_invalid' using errcode = '23514';
  end if;
  return v_num::smallint;
end;
$$;
comment on function public.tournament_setting_int(jsonb, text, integer, integer, boolean) is 'S151: reads an integer setting of configure_stage within [min, max]; anything else raises stage_shape_invalid (23514). Internal.';
revoke execute on function public.tournament_setting_int(jsonb, text, integer, integer, boolean) from public, anon, authenticated;

--
-- 2. configure_stage, remove_stage
--
create function public.configure_stage(p_league_id uuid, p_kind public.stage_kind, p_settings jsonb)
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

  -- a playoff added to a FINISHED league reopens it (S145 T15); the bracket follows in S157 (not built yet)
  if v_league.format = 'league' and v_league.status = 'FINISHED' then
    update public.league_stages
    set finished_at_before_playoff = coalesce(finished_at_before_playoff, v_league.finished_at)
    where id = v_row.id
    returning * into v_row;
    update public.leagues set status = 'STARTED', finished_at = null where id = p_league_id;
  end if;

  return v_row;
end;
$$;
comment on function public.configure_stage(uuid, public.stage_kind, jsonb) is 'S151: league owner or admin creates or updates the stage of a kind from typed settings (qualifiers_per_group, best_next_placed, playoff_qualifiers, third_place_match, courts, slot_minutes, stage_break_minutes, first_match_at, round_dates, auto_generate, match_rules; absent keys stay). A tournament groups stage while PLANNED, a tournament knockout stage while PLANNED or STARTED, a playoff in any state but archived, never once the bracket exists or for an archived league (42501 league_state_forbids_stage); a wrong shape is 23514 stage_shape_invalid. A playoff added to a FINISHED league stores finished_at_before_playoff, sets STARTED and clears finished_at. Security definer, search_path empty.';
revoke all on function public.configure_stage(uuid, public.stage_kind, jsonb) from public, anon;
grant execute on function public.configure_stage(uuid, public.stage_kind, jsonb) to authenticated;

create function public.remove_stage(p_league_id uuid, p_kind public.stage_kind)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_league public.leagues%rowtype;
  v_stage public.league_stages%rowtype;
begin
  v_league := public.tournament_admin_league(p_league_id);

  select * into v_stage from public.league_stages s where s.league_id = p_league_id and s.kind = p_kind for update;
  if not found then
    raise exception 'stage_not_found' using errcode = 'P0002';
  end if;

  -- the knockout stage of a tournament stays once the tournament is under way (drawn groups or a started league):
  -- without it no bracket can ever be built
  if p_kind = 'knockout' and v_league.format <> 'league'
     and (v_league.status <> 'PLANNED'
          or exists (select 1 from public.league_stages g where g.league_id = p_league_id and g.kind = 'groups' and g.drawn_at is not null)) then
    raise exception 'stage_in_use' using errcode = '42501';
  end if;

  -- a drawn stage keeps its draw log (S150 D5), so it cannot be removed; a started or finished match blocks it too
  if exists (select 1 from public.league_draws d where d.stage_id = v_stage.id)
     or exists (select 1 from public.matches m
                where m.stage_id = v_stage.id and (m.started_at is not null or m.status = 'FINISHED')) then
    raise exception 'stage_in_use' using errcode = '42501';
  end if;

  delete from public.matches m where m.stage_id = v_stage.id;
  delete from public.league_stages s where s.id = v_stage.id;

  -- a league that a playoff had reopened goes back to FINISHED with its old finished_at
  if v_stage.finished_at_before_playoff is not null then
    update public.leagues set status = 'FINISHED', finished_at = v_stage.finished_at_before_playoff
    where id = p_league_id;
  end if;
  -- S71 rule again (the lifecycle trigger fires on match changes only, and a playoff without a match stays when removed):
  -- a STARTED league without a knockout stage whose matches all exist and are FINISHED is FINISHED. The same decision is
  -- in update_league_status_from_matches; a shared helper would need an API execute grant (see the S151 Backtrack).
  if v_stage.finished_at_before_playoff is null and v_league.status = 'STARTED'
     and not exists (select 1 from public.league_stages s where s.league_id = p_league_id and s.kind = 'knockout')
     and exists (select 1 from public.matches m where m.league_id = p_league_id)
     and not exists (select 1 from public.matches m where m.league_id = p_league_id and m.status = 'SCHEDULED') then
    update public.leagues set status = 'FINISHED', finished_at = greatest(now(), start_date + interval '1 second')
    where id = p_league_id;
  end if;
end;
$$;
comment on function public.remove_stage(uuid, public.stage_kind) is 'S151: league owner or admin removes a stage with its nodes, groups and SCHEDULED matches while no match of the stage has started or finished and the stage has no draw (42501 stage_in_use); the knockout stage of a tournament only while the league is PLANNED and its groups are not drawn; a reopened league goes back to FINISHED with finished_at_before_playoff, and a STARTED league whose matches are all FINISHED after the removal of a playoff becomes FINISHED (S71 rule). stage_not_found is P0002. Security definer, search_path empty.';
revoke all on function public.remove_stage(uuid, public.stage_kind) from public, anon;
grant execute on function public.remove_stage(uuid, public.stage_kind) to authenticated;

--
-- 3. the draws
--
create function public.draw_groups(p_league_id uuid, p_group_count integer, p_seeded uuid[] default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_league public.leagues%rowtype;
  v_stage public.league_stages%rowtype;
  v_knockout public.league_stages%rowtype;
  v_team_ids uuid[];
  v_seeded uuid[] := coalesce(p_seeded, '{}'::uuid[]);
  v_n integer;
  v_sizes integer[];
  v_plan jsonb;
  v_group_ids uuid[] := '{}'::uuid[];
  v_group_id uuid;
  v_number smallint;
  v_groups jsonb;
  v_drawn_at timestamptz := now();
begin
  v_league := public.tournament_admin_league(p_league_id);
  if v_league.status <> 'PLANNED' or v_league.format <> 'groups_knockout' then
    raise exception 'league_state_forbids_stage' using errcode = '42501';
  end if;
  v_stage := public.tournament_open_draw(p_league_id, 'groups');

  v_team_ids := public.tournament_league_team_ids(p_league_id);
  v_n := coalesce(array_length(v_team_ids, 1), 0);
  v_sizes := public.tournament_group_sizes(v_n, p_group_count);
  if v_n < 4 or v_n > 64 or v_sizes is null then
    raise exception 'groups_invalid' using errcode = '23514';
  end if;
  if exists (select 1 from unnest(v_seeded) as s where s is null)
     or (select count(distinct s) from unnest(v_seeded) as s) <> coalesce(array_length(v_seeded, 1), 0)
     or coalesce(array_length(v_seeded, 1), 0) > p_group_count
     or exists (select 1 from unnest(v_seeded) as s where not (s = any (v_team_ids))) then
    raise exception 'groups_invalid' using errcode = '23514';
  end if;

  -- the knockout stage must exist and its q and k must fit the planned group sizes, so the bracket can always be built
  select * into v_knockout from public.league_stages s where s.league_id = p_league_id and s.kind = 'knockout';
  if not found or v_knockout.qualifiers_per_group is null then
    raise exception 'stage_not_ready' using errcode = '42501';
  end if;
  if not public.tournament_qualifiers_fit(v_knockout.qualifiers_per_group, coalesce(v_knockout.best_next_placed, 0), v_sizes) then
    raise exception 'stage_shape_invalid' using errcode = '23514';
  end if;

  if v_stage.id is null then
    insert into public.league_stages (league_id, kind, position, created_by, updated_by)
    values (p_league_id, 'groups', 1, auth.uid(), auth.uid())
    returning * into v_stage;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('group_position', p.group_position, 'team_id', p.team_id, 'seeded', p.seeded)), '[]'::jsonb)
  into v_plan
  from public.tournament_plan_groups(v_team_ids, v_seeded, p_group_count) p;

  for v_i in 1 .. p_group_count loop
    insert into public.league_groups (stage_id, name, position)
    values (v_stage.id, chr(64 + v_i), v_i)
    returning id into v_group_id;
    v_group_ids := v_group_ids || v_group_id;
  end loop;

  insert into public.league_group_teams (team_id, group_id, pot)
  select x.team_id, v_group_ids[x.group_position], case when x.seeded then 1::smallint end
  from jsonb_to_recordset(v_plan) as x(group_position integer, team_id uuid, seeded boolean);

  select jsonb_agg(jsonb_build_object(
           'group_id', g.id, 'name', g.name, 'position', g.position,
           'teams', (select jsonb_agg(jsonb_build_object('team_id', gt.team_id, 'name', t.name, 'pot', gt.pot)
                                      order by gt.pot nulls last, t.name, gt.team_id)
                     from public.league_group_teams gt join public.teams t on t.id = gt.team_id
                     where gt.group_id = g.id))
         order by g.position)
  into v_groups
  from public.league_groups g where g.stage_id = v_stage.id;

  v_number := public.tournament_log_draw(v_stage.id, 'groups',
    jsonb_build_object('group_count', p_group_count, 'seeded', to_jsonb(v_seeded)),
    jsonb_build_object('groups', v_groups), v_drawn_at);

  return jsonb_build_object('stage_id', v_stage.id, 'draw_number', v_number, 'drawn_at', v_drawn_at, 'groups', v_groups);
end;
$$;
comment on function public.draw_groups(uuid, integer, uuid[]) is 'S151: league owner or admin draws the groups of a PLANNED groups_knockout league that is not drawn yet (S145 section 3, gen_random_bytes): creates the groups and group teams, sets drawn_at and drawn_by on the groups stage (created with defaults when missing) and appends the league_draws row; returns the groups as jsonb. The knockout stage must be configured first and its qualifiers_per_group and best_next_placed must fit the planned group sizes (S145 section 4). Errors: league_state_forbids_stage, already_drawn, draw_invitations_open (a pending or declined invitation entry, S150 D4), stage_not_ready (no knockout stage) (42501); groups_invalid (23514: fewer than 4 or more than 64 teams, a count the size rule or the limit of 16 refuses, seeded teams repeated, foreign or more than the groups), stage_shape_invalid (23514: q or k do not fit). Security definer, search_path empty.';
revoke all on function public.draw_groups(uuid, integer, uuid[]) from public, anon;
grant execute on function public.draw_groups(uuid, integer, uuid[]) to authenticated;

create function public.draw_seeding(p_league_id uuid, p_protected uuid[] default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_league public.leagues%rowtype;
  v_stage public.league_stages%rowtype;
  v_team_ids uuid[];
  v_protected uuid[] := coalesce(p_protected, '{}'::uuid[]);
  v_order uuid[];
  v_n integer;
  v_number smallint;
  v_seeds jsonb;
  v_drawn_at timestamptz := now();
begin
  v_league := public.tournament_admin_league(p_league_id);
  if v_league.status <> 'PLANNED' or v_league.format <> 'knockout' then
    raise exception 'league_state_forbids_stage' using errcode = '42501';
  end if;
  v_stage := public.tournament_open_draw(p_league_id, 'knockout');
  -- the knockout stage must exist (configure_stage), so the bracket can always be built
  if v_stage.id is null then
    raise exception 'stage_not_ready' using errcode = '42501';
  end if;

  v_team_ids := public.tournament_league_team_ids(p_league_id);
  v_n := coalesce(array_length(v_team_ids, 1), 0);
  if v_n < 4 or v_n > 64
     or exists (select 1 from unnest(v_protected) as s where s is null)
     or (select count(distinct s) from unnest(v_protected) as s) <> coalesce(array_length(v_protected, 1), 0)
     or exists (select 1 from unnest(v_protected) as s where not (s = any (v_team_ids))) then
    raise exception 'seeding_invalid' using errcode = '23514';
  end if;

  -- protected teams take the top seed numbers in drawn order, the others follow in drawn order
  v_order := public.tournament_shuffle(v_protected)
             || public.tournament_shuffle(array(select t from unnest(v_team_ids) as t where not (t = any (v_protected))));

  select jsonb_agg(jsonb_build_object('seed', s.ord, 'team_id', s.team_id, 'name', t.name, 'protected', s.team_id = any (v_protected))
                   order by s.ord)
  into v_seeds
  from unnest(v_order) with ordinality as s(team_id, ord)
  join public.teams t on t.id = s.team_id;

  v_number := public.tournament_log_draw(v_stage.id, 'seeding', jsonb_build_object('protected', to_jsonb(v_protected)),
                                         jsonb_build_object('seeds', v_seeds), v_drawn_at);

  return jsonb_build_object('stage_id', v_stage.id, 'draw_number', v_number, 'drawn_at', v_drawn_at, 'seeds', v_seeds);
end;
$$;
comment on function public.draw_seeding(uuid, uuid[]) is 'S151: league owner or admin draws the seed order of a PLANNED knockout league that is not drawn yet: protected teams first, then the others, each group shuffled with gen_random_bytes; stored in league_draws.result.seeds and on the knockout stage (drawn_at, drawn_by); returns the seeds as jsonb. The knockout stage must exist (configure_stage). Errors: league_state_forbids_stage, already_drawn, draw_invitations_open, stage_not_ready (no knockout stage) (42501); seeding_invalid (23514: fewer than 4 or more than 64 teams, protected teams repeated or foreign). Security definer, search_path empty.';
revoke all on function public.draw_seeding(uuid, uuid[]) from public, anon;
grant execute on function public.draw_seeding(uuid, uuid[]) to authenticated;

--
-- 4. group schedule and manual ranks
--
create function public.generate_group_schedule(p_league_id uuid, p_matches jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_league public.leagues%rowtype;
  v_stage public.league_stages%rowtype;
  v_total integer;
  v_bad integer;
  v_outside integer;
  v_pairs integer;
  v_created integer;
begin
  v_league := public.tournament_admin_league(p_league_id);
  if v_league.status <> 'PLANNED' or v_league.format <> 'groups_knockout' then
    raise exception 'league_state_forbids_stage' using errcode = '42501';
  end if;
  select * into v_stage from public.league_stages s where s.league_id = p_league_id and s.kind = 'groups' for update;
  if not found or v_stage.drawn_at is null then
    raise exception 'stage_not_ready' using errcode = '42501';
  end if;
  -- every team has a group (a team added after the draw cannot exist: the team list is frozen)
  if exists (select 1 from public.teams t
             where t.league_id = p_league_id
               and not exists (select 1 from public.league_group_teams gt where gt.team_id = t.id)) then
    raise exception 'group_schedule_invalid' using errcode = '23514';
  end if;
  if p_matches is null or jsonb_typeof(p_matches) <> 'array' then
    raise exception 'group_schedule_invalid' using errcode = '23514';
  end if;

  begin
    select count(*),
           count(*) filter (where x.group_id is null or x.home_team_id is null or x.away_team_id is null
                                  or x.scheduled_at is null or x.home_team_id = x.away_team_id
                                  or (x.court is not null and x.court not between 1 and 8)),
           count(*) filter (where (select count(*) from public.league_group_teams gt
                                   join public.league_groups g on g.id = gt.group_id
                                   where g.stage_id = v_stage.id and g.id = x.group_id
                                     and gt.team_id in (x.home_team_id, x.away_team_id)) <> 2),
           count(distinct (x.group_id, least(x.home_team_id::text, x.away_team_id::text),
                           greatest(x.home_team_id::text, x.away_team_id::text)))
    into v_total, v_bad, v_outside, v_pairs
    from jsonb_to_recordset(p_matches) as x(group_id uuid, home_team_id uuid, away_team_id uuid, scheduled_at timestamptz, court smallint);
  exception
    when invalid_text_representation or numeric_value_out_of_range or datetime_field_overflow or invalid_datetime_format
         or invalid_parameter_value then
      raise exception 'group_schedule_invalid' using errcode = '23514';
  end;
  if v_bad > 0 or v_outside > 0 or v_pairs <> v_total then
    raise exception 'group_schedule_invalid' using errcode = '23514';
  end if;

  delete from public.matches m where m.league_id = p_league_id and m.group_id is not null and m.status = 'SCHEDULED';

  insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status, stage_id, group_id, court)
  select p_league_id, x.home_team_id, x.away_team_id, x.scheduled_at, 'SCHEDULED', v_stage.id, x.group_id, x.court
  from jsonb_to_recordset(p_matches) as x(group_id uuid, home_team_id uuid, away_team_id uuid, scheduled_at timestamptz, court smallint);
  get diagnostics v_created = row_count;

  update public.league_stages set updated_at = now(), updated_by = v_uid where id = v_stage.id;
  return v_created;
end;
$$;
comment on function public.generate_group_schedule(uuid, jsonb) is 'S151: league owner or admin replaces the SCHEDULED group matches of a PLANNED, drawn groups_knockout league with the given ones (array of {group_id, home_team_id, away_team_id, scheduled_at, court}); both teams must be in the group, a pair appears once; returns the number created. Errors: league_state_forbids_stage, stage_not_ready (not drawn) (42501), group_schedule_invalid (23514). Security definer, search_path empty.';
revoke all on function public.generate_group_schedule(uuid, jsonb) from public, anon;
grant execute on function public.generate_group_schedule(uuid, jsonb) to authenticated;

-- scope 'group': manual_rank orders ties inside one group; scope 'cross': cross_rank orders cross-group ties (the pool of
-- the k best of rank q+1, the seed order within one rank); scope 'playoff': the owner's order of tied teams for a league
-- playoff, stored as one ordered list on the playoff stage (league_stages.playoff_tie_order, best first, the whole list
-- is replaced by every call). p_ranks: [{team_id, rank}]; rank null clears the group and cross values and leaves a team out
-- of the playoff list.
create function public.set_manual_ranks(p_league_id uuid, p_scope text, p_ranks jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_league public.leagues%rowtype;
  v_stage public.league_stages%rowtype;
  v_total integer;
  v_distinct integer;
  v_known integer;
  v_bad integer;
  v_updated integer;
begin
  v_league := public.tournament_admin_league(p_league_id);
  if p_scope is null or p_scope not in ('group', 'cross', 'playoff') or p_ranks is null or jsonb_typeof(p_ranks) <> 'array' then
    raise exception 'ranks_invalid' using errcode = '23514';
  end if;

  if p_scope = 'playoff' then
    -- the tie order of a league playoff: the playoff stage must exist, and the order is frozen with the bracket
    if v_league.format <> 'league' then
      raise exception 'ranks_invalid' using errcode = '23514';
    end if;
    select * into v_stage from public.league_stages s where s.league_id = p_league_id and s.kind = 'knockout' for update;
    if not found then
      raise exception 'stage_not_ready' using errcode = '42501';
    end if;
    if v_stage.generated_at is not null then
      raise exception 'group_stage_locked' using errcode = '42501';
    end if;
  else
    select * into v_stage from public.league_stages s where s.league_id = p_league_id and s.kind = 'groups';
    if not found or v_stage.drawn_at is null then
      raise exception 'stage_not_ready' using errcode = '42501';
    end if;
    -- the group stage is locked once the bracket exists
    if exists (select 1 from public.league_stages s where s.league_id = p_league_id and s.kind = 'knockout' and s.generated_at is not null) then
      raise exception 'group_stage_locked' using errcode = '42501';
    end if;
  end if;

  begin
    select count(*), count(distinct x.team_id), count(*) filter (where x.team_id is null or x.rank < 1),
           count(*) filter (where case when p_scope = 'playoff'
                                       then exists (select 1 from public.teams t where t.id = x.team_id and t.league_id = p_league_id)
                                       else exists (select 1 from public.league_group_teams gt
                                                    join public.league_groups g on g.id = gt.group_id
                                                    where gt.team_id = x.team_id and g.stage_id = v_stage.id) end)
    into v_total, v_distinct, v_bad, v_known
    from jsonb_to_recordset(p_ranks) as x(team_id uuid, rank smallint);
  exception
    when invalid_text_representation or numeric_value_out_of_range or invalid_parameter_value then
      raise exception 'ranks_invalid' using errcode = '23514';
  end;
  if v_bad > 0 or v_distinct <> v_total or v_known <> v_total then
    raise exception 'ranks_invalid' using errcode = '23514';
  end if;

  if p_scope = 'playoff' then
    update public.league_stages
    set playoff_tie_order = nullif(array(select x.team_id
                                         from jsonb_to_recordset(p_ranks) as x(team_id uuid, rank smallint)
                                         where x.rank is not null
                                         order by x.rank, x.team_id), '{}'::uuid[]),
        updated_at = now(), updated_by = v_uid
    where id = v_stage.id;
    return coalesce(cardinality((select s.playoff_tie_order from public.league_stages s where s.id = v_stage.id)), 0);
  end if;

  update public.league_group_teams gt
  set manual_rank = case when p_scope = 'group' then x.rank else gt.manual_rank end,
      cross_rank = case when p_scope = 'cross' then x.rank else gt.cross_rank end
  from jsonb_to_recordset(p_ranks) as x(team_id uuid, rank smallint)
  where gt.team_id = x.team_id;
  get diagnostics v_updated = row_count;

  update public.league_stages set updated_at = now(), updated_by = v_uid where id = v_stage.id;
  return v_updated;
end;
$$;
comment on function public.set_manual_ranks(uuid, text, jsonb) is 'S151: league owner or admin stores the order of tied teams. Scope group sets league_group_teams.manual_rank (ties inside a group), scope cross sets cross_rank (ties between groups: the pool of the k best of rank q+1 and the seed order within one rank), scope playoff (league format only) replaces league_stages.playoff_tie_order of the playoff stage with the teams ordered by rank, then team id (a null rank leaves a team out; an empty list clears it). p_ranks is [{team_id, rank}]; a null rank clears group and cross values. Returns the number of rows (teams) written. Errors: stage_not_ready (groups not drawn, no playoff stage), group_stage_locked (the bracket exists) (42501), ranks_invalid (23514: scope, shape, team of another league, scope playoff outside a league). Security definer, search_path empty.';
revoke all on function public.set_manual_ranks(uuid, text, jsonb) from public, anon;
grant execute on function public.set_manual_ranks(uuid, text, jsonb) to authenticated;

--
-- 5. the bracket
--
create function public.generate_bracket(p_league_id uuid, p_nodes jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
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
  v_league := public.tournament_admin_league(p_league_id);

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
comment on function public.generate_bracket(uuid, jsonb) is 'S151: league owner or admin stores the bracket the app built (S148: array of {round, position, kind, home_source, away_source, home_team_id, away_team_id, next {round, position, slot}, loser_next {...}, planned_at, court}) when the stage is ready (groups_knockout: every group match FINISHED; knockout: seeding drawn; playoff: every regular match FINISHED), resolves the byes and creates the matches whose teams are known; returns {stage_id, nodes, matches, byes}. Errors: league_state_forbids_stage, stage_not_ready (42501), bracket_invalid (23514, detail names the reason: not a full tree of 2^r, wrong links or sources, a team repeated or of another league, not Q teams of the groups, round 1 not in the drawn order at the standard positions, playoff round 1 not at the standard positions table:n, a third place node where Q < 4 or missing where Q >= 4). Security definer, search_path empty.';
revoke all on function public.generate_bracket(uuid, jsonb) from public, anon;
grant execute on function public.generate_bracket(uuid, jsonb) to authenticated;

create function public.delete_bracket(p_league_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_stage public.league_stages%rowtype;
begin
  perform public.tournament_admin_league(p_league_id);
  select * into v_stage from public.league_stages s where s.league_id = p_league_id and s.kind = 'knockout' for update;
  if not found or v_stage.generated_at is null then
    raise exception 'stage_not_ready' using errcode = '42501';
  end if;
  if exists (select 1 from public.matches m
             where m.stage_id = v_stage.id
               and (m.started_at is not null or m.status = 'FINISHED' or m.home_score is not null or m.away_score is not null)) then
    raise exception 'knockout_started' using errcode = '42501';
  end if;

  delete from public.matches m where m.stage_id = v_stage.id;
  delete from public.bracket_nodes n where n.stage_id = v_stage.id;
  update public.league_stages set generated_at = null, updated_at = now(), updated_by = v_uid where id = v_stage.id;
end;
$$;
comment on function public.delete_bracket(uuid) is 'S151: league owner or admin deletes the bracket nodes and the SCHEDULED knockout matches and clears generated_at while no knockout match has started or finished (42501 knockout_started); stage_not_ready when there is no bracket. The league status is left as it is. Security definer, search_path empty.';
revoke all on function public.delete_bracket(uuid) from public, anon;
grant execute on function public.delete_bracket(uuid) to authenticated;

--
-- 6. generate_league_schedule: the S140 version, plus: a tournament is refused (use_tournament_rpc), and only matches
--    without a stage are replaced, so group and playoff matches are never deleted
--
create or replace function generate_league_schedule(
  p_league_id uuid,
  p_matches jsonb
)
returns table(success boolean, matches_created integer, error_message text)
language plpgsql
set search_path = public
as $$
declare
  v_inserted_count integer;
  v_league_status public.league_status;
  v_league_format public.competition_format;
begin
  if not public.has_league_role(p_league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  select l.status, l.format into v_league_status, v_league_format
  from public.leagues l
  where l.id = p_league_id;

  -- S151: a tournament has its own RPCs (generate_group_schedule, generate_bracket)
  if v_league_format is distinct from 'league' then
    raise exception 'use_tournament_rpc' using errcode = '42501';
  end if;

  -- S151: the regular season is frozen once the playoff bracket exists (S145 section 2)
  if exists (select 1 from public.league_stages s
             where s.league_id = p_league_id and s.kind = 'knockout' and s.generated_at is not null) then
    raise exception 'group_stage_locked' using errcode = '42501';
  end if;

  -- S140: declined entries are a PLANNED-league rule (see 20261228120000_team_invitation_entry.sql)
  if v_league_status = 'PLANNED' and exists (
    select 1
    from jsonb_array_elements(case when jsonb_typeof(p_matches) = 'array' then p_matches else '[]'::jsonb end) as m
    join public.teams t
      on t.league_id = p_league_id
     and (t.id::text = m->>'home_team_id' or t.id::text = m->>'away_team_id')
    where public.team_is_declined(t)
  ) then
    raise exception 'team_declined' using errcode = 'P0001';
  end if;

  begin
    -- S151: only the regular season (no stage); playoff matches stay
    delete from matches
    where league_id = p_league_id
      and status = 'SCHEDULED'
      and stage_id is null;

    if v_league_status = 'PLANNED' then
      delete from teams t
      where t.league_id = p_league_id
        and public.team_is_declined(t)
        and not exists (
          select 1 from matches m
          where m.home_team_id = t.id or m.away_team_id = t.id
        );
    end if;

    insert into matches (league_id, home_team_id, away_team_id, scheduled_at, status)
    select
      p_league_id,
      (m->>'home_team_id')::uuid,
      (m->>'away_team_id')::uuid,
      (m->>'scheduled_at')::timestamp with time zone,
      'SCHEDULED'::match_status
    from jsonb_array_elements(p_matches) as m;

    get diagnostics v_inserted_count = row_count;

    return query select true, v_inserted_count, null::text;
  exception when others then
    -- the inner block is rolled back as a unit; report the error to the caller
    return query select false, 0::integer, sqlerrm;
  end;
end;
$$;
comment on function generate_league_schedule(uuid, jsonb) is 'Atomically replaces the SCHEDULED matches without a stage of a league with the given matches (jsonb array of {home_team_id, away_team_id, scheduled_at}). S151: refuses a tournament (42501 use_tournament_rpc) and a league whose playoff bracket exists (42501 group_stage_locked), and never deletes stage (group or playoff) matches.';
