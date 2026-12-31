-- migration: 20261231100400_walkover.sql
-- spec: specification/2026-12-29_1132-walkover-result.md (S160), design record S145 (Q4, T16)
--
--   1. matches.walkover (boolean, default false) with a consistency check; clients cannot write it (the S150 column grants
--      do not list it), the S160 RPCs and the service role do
--   2. match_result_log.source accepts 'walkover'
--   3. record_walkover(p_match_id, p_winner_team_id): owner or admin; a SCHEDULED match that has not started becomes FINISHED with
--      sets_to_win : 0 for the winner (effective rules, S158), sets_to_win sets of 25:0, walkover = true; the result log row
--      is tagged source 'walkover'; the S151 triggers run as for any result (a knockout winner advances)
--   4. correct_match_result (S69): the corrected result is a real result, so walkover is reset to false (same signature)
--   5. clear_walkover(p_match_id, p_reason): the S69 correction that takes a walkover back (match SCHEDULED, no result, no rules
--      snapshot); owner only, reason required, logged as corrected; the S151 locks apply (the update is the guarded one); a
--      knockout winner is taken out of the next node (and the third place node) and its not yet played match is removed
-- Additive only.

--
-- 1. the flag
--
alter table public.matches add column walkover boolean not null default false;
alter table public.matches add constraint matches_walkover_finished_check check (not walkover or status = 'FINISHED');
comment on column public.matches.walkover is 'S160: true when the match ended by a walkover (record_walkover): FINISHED, sets_to_win : 0 for the winner, every set 25:0. Written only by the S160 RPCs; correct_match_result resets it.';

--
-- 2. log source
--
alter table public.match_result_log drop constraint match_result_log_source_check;
alter table public.match_result_log add constraint match_result_log_source_check check (source in ('referee_proposal', 'walkover'));
comment on column public.match_result_log.source is 'Where the result came from when it is not a direct entry: referee_proposal (approved through approve_match_result), walkover (record_walkover, S160), otherwise null';

--
-- 3. record_walkover
--
create function public.record_walkover(p_match_id uuid, p_winner_team_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_match public.matches%rowtype;
  v_sets_to_win integer;
  v_home_wins boolean;
  v_sets jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_match from public.matches m where m.id = p_match_id for update;
  if not found or not public.has_league_role(v_match.league_id, array['owner', 'admin']::public.league_role[]) then
    raise exception 'not_league_admin' using errcode = '42501';
  end if;

  -- a match a referee has started (live, or finished through a referee result) is not for a walkover; its live row stays untouched
  if v_match.started_at is not null then
    raise exception 'match_started' using errcode = 'P0001';
  end if;
  if v_match.status <> 'SCHEDULED' then
    raise exception 'match_finished' using errcode = 'P0001';
  end if;
  if p_winner_team_id is null or p_winner_team_id not in (v_match.home_team_id, v_match.away_team_id) then
    raise exception 'invalid_winner' using errcode = '22023';
  end if;

  v_home_wins := p_winner_team_id = v_match.home_team_id;
  v_sets_to_win := (public.effective_match_rules(p_match_id) ->> 'sets_to_win')::integer;
  select jsonb_build_object('sets', jsonb_agg(
           case when v_home_wins then jsonb_build_object('home', 25, 'away', 0)
                else jsonb_build_object('home', 0, 'away', 25) end))
  into v_sets
  from generate_series(1, v_sets_to_win);

  -- validate_set_scores freezes the effective rules on the match; the S151 triggers (advancement, locks) run as for any result
  update public.matches
  set status = 'FINISHED',
      home_score = case when v_home_wins then v_sets_to_win else 0 end,
      away_score = case when v_home_wins then 0 else v_sets_to_win end,
      set_scores = v_sets,
      walkover = true
  where id = p_match_id;

  -- the log row this update wrote (changed_by = the caller); named here, not by a setting, so a client cannot label its own write
  update public.match_result_log
  set source = 'walkover'
  where id = (
    select l.id from public.match_result_log l
    where l.match_id = p_match_id and l.new_status = 'FINISHED' and l.source is null
    order by l.changed_at desc, l.id desc
    limit 1
  );
end;
$$;
comment on function public.record_walkover(uuid, uuid) is 'S160: league owner or admin records a walkover for p_winner_team_id: a SCHEDULED match that has not started becomes FINISHED with sets_to_win : 0 (effective rules) and sets_to_win sets of 25:0, walkover = true; the result log row has source walkover. Errors: 42501 not_authenticated, 42501 not_league_admin (also viewer, stranger, unknown match), P0001 match_started, P0001 match_finished, 22023 invalid_winner. Security definer, search_path empty.';
revoke all on function public.record_walkover(uuid, uuid) from public, anon;
grant execute on function public.record_walkover(uuid, uuid) to authenticated;

--
-- 4. correct_match_result: the S69 body, and the corrected result is a real result (not a walkover any more)
--
create or replace function public.correct_match_result(
  p_match_id uuid,
  p_home smallint,
  p_away smallint,
  p_set_scores jsonb,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_match public.matches%rowtype;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_match from public.matches where id = p_match_id for update;
  if not found or not public.has_league_role(v_match.league_id, '{owner}'::public.league_role[]) then
    raise exception 'not_league_owner' using errcode = '42501';
  end if;

  if length(v_reason) = 0 then
    raise exception 'reason_required' using errcode = '22023';
  end if;
  if length(v_reason) > 500 then
    raise exception 'reason_too_long' using errcode = '22023';
  end if;

  if v_match.status is distinct from 'FINISHED' then
    raise exception 'match_not_finished' using errcode = 'P0001';
  end if;
  if p_home is null or p_away is null or p_set_scores is null then
    raise exception 'invalid_result' using errcode = '22023';
  end if;
  if v_match.home_score is not distinct from p_home
     and v_match.away_score is not distinct from p_away
     and v_match.set_scores is not distinct from p_set_scores then
    raise exception 'correction_no_change' using errcode = 'P0001';
  end if;

  perform set_config('app.result_correction_reason', v_reason, true);
  perform set_config('app.result_correction', 'on', true);
  update public.matches
  set home_score = p_home,
      away_score = p_away,
      set_scores = p_set_scores,
      walkover = false
  where id = p_match_id;
  perform set_config('app.result_correction', 'off', true);
  perform set_config('app.result_correction_reason', '', true);
end;
$$;
comment on function public.correct_match_result(uuid, smallint, smallint, jsonb, text) is 'League owner only (not admin): corrects the result of a FINISHED match. Reason required (max 500). Written through the bypass of guard_finished_result and logged as kind corrected in match_result_log. S160: the corrected result is a real result, so walkover is reset to false.';

--
-- 5. clear_walkover
--
-- takes a team out of one slot of a node whose match has no result (the S151 lock guarantees it): the match, if any, is removed
-- (the node keeps its other team and gets a match again once both teams are known). Internal.
create function public.tournament_clear_node_slot(p_node_id uuid, p_slot text)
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
  update public.bracket_nodes
  set home_team_id = case when p_slot = 'home' then null else home_team_id end,
      away_team_id = case when p_slot = 'away' then null else away_team_id end
  where id = v_node.id;
  if v_node.match_id is not null then
    -- bracket_nodes.match_id is set null by the delete
    delete from public.matches where id = v_node.match_id;
  end if;
end;
$$;
comment on function public.tournament_clear_node_slot(uuid, text) is 'S160: empties the home or away slot of a bracket node and removes the node match (it has no result: the S151 lock). Internal. Security definer, search_path empty.';
revoke execute on function public.tournament_clear_node_slot(uuid, text) from public, anon, authenticated;

create function public.clear_walkover(p_match_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_match public.matches%rowtype;
  v_node public.bracket_nodes%rowtype;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_match from public.matches m where m.id = p_match_id for update;
  if not found or not public.has_league_role(v_match.league_id, '{owner}'::public.league_role[]) then
    raise exception 'not_league_owner' using errcode = '42501';
  end if;

  if length(v_reason) = 0 then
    raise exception 'reason_required' using errcode = '22023';
  end if;
  if length(v_reason) > 500 then
    raise exception 'reason_too_long' using errcode = '22023';
  end if;
  if not v_match.walkover then
    raise exception 'not_a_walkover' using errcode = 'P0001';
  end if;

  -- a knockout walkover: the next match (and the third place match) is removed below; refuse while a referee is pending or
  -- confirmed there, so no assignment disappears without the referee being told (S106 mails are not sent for a cascade)
  if exists (
    select 1
    from public.bracket_nodes src
    join public.bracket_nodes nxt on nxt.id in (src.next_node_id, src.loser_next_node_id)
    join public.match_referees mr on mr.match_id = nxt.match_id
    where src.match_id = p_match_id and mr.status in ('pending', 'confirmed')
  ) then
    raise exception 'next_match_has_referee' using errcode = 'P0001';
  end if;

  -- the guarded update: guard_tournament_results refuses it under the S151 locks (group_stage_locked, knockout_result_locked)
  perform set_config('app.result_correction_reason', v_reason, true);
  perform set_config('app.result_correction', 'on', true);
  update public.matches
  set status = 'SCHEDULED',
      home_score = null,
      away_score = null,
      set_scores = null,
      match_rules = null,
      walkover = false
  where id = p_match_id;
  perform set_config('app.result_correction', 'off', true);
  perform set_config('app.result_correction_reason', '', true);

  -- a knockout match: the winner leaves the next node (and a semifinal loser the third place node)
  select * into v_node from public.bracket_nodes n where n.match_id = p_match_id;
  if found then
    update public.bracket_nodes set winner_team_id = null where id = v_node.id;
    if v_node.next_node_id is not null then
      perform public.tournament_clear_node_slot(v_node.next_node_id, v_node.next_slot);
    end if;
    if v_node.loser_next_node_id is not null then
      perform public.tournament_clear_node_slot(v_node.loser_next_node_id, v_node.loser_next_slot);
    end if;
  end if;
end;
$$;
comment on function public.clear_walkover(uuid, text) is 'S160: league owner only (like the S69 correction): takes a walkover back. The match becomes SCHEDULED again without a result and rules snapshot, walkover = false; the result log has a corrected row with the reason. The S151 locks apply (42501 group_stage_locked, knockout_result_locked); a knockout winner leaves the next node and the third place node, and their not yet played matches are removed. Errors: 42501 not_authenticated, not_league_owner; 22023 reason_required, reason_too_long; P0001 not_a_walkover, next_match_has_referee (a pending or confirmed referee on the next knockout match or the third place match). Security definer, search_path empty.';
revoke all on function public.clear_walkover(uuid, text) from public, anon;
grant execute on function public.clear_walkover(uuid, text) to authenticated;
