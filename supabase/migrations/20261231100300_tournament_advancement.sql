-- migration: 20261231100300_tournament_advancement.sql
-- spec: specification/2026-12-29_1130-tournament-rpcs-and-advancement.md (S151), design record S145 sections 2, 5, 6
--
--   1. advance_knockout_winner: a knockout match that becomes FINISHED (any writer: owner entry, S69 correction,
--      approved referee proposal) moves its winner (and a semifinal loser) to the next node and creates the next match
--   2. update_league_status_from_matches: a league with a knockout stage finishes after its final (and third place match, when the bracket has that node)
--   3. guard_tournament_results: result locks (group_stage_locked, knockout_result_locked)
--   4. guard_stage_match_changes: clients cannot delete or re-team a stage match (bracket integrity)
--   5. guard_tournament_match_insert: clients cannot insert a stage-less match into a tournament, or into a league whose
--      playoff bracket exists
--   6. tournament_start_ready, guard_tournament_start: a tournament leaves PLANNED only when its first stage is drawn and its
--      first matches exist (the S132 cron and the match trigger wait, a status update is refused)
-- Additive only.

--
-- 1. advancement
--
create function public.advance_knockout_winner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_node public.bracket_nodes%rowtype;
  v_winner uuid;
  v_loser uuid;
begin
  -- the trigger WHEN clause already limits this to a FINISHED stage match
  select * into v_node from public.bracket_nodes n where n.match_id = new.id for update;
  if not found then
    return new;
  end if;

  -- a knockout match needs a winner
  if new.home_score is null or new.away_score is null or new.home_score = new.away_score then
    raise exception 'knockout_result_invalid' using errcode = '23514';
  end if;
  if new.home_score > new.away_score then
    v_winner := new.home_team_id;
    v_loser := new.away_team_id;
  else
    v_winner := new.away_team_id;
    v_loser := new.home_team_id;
  end if;

  update public.bracket_nodes set winner_team_id = v_winner where id = v_node.id;
  -- first result or a correction: the next node (and its SCHEDULED match) takes the team in place
  if v_node.next_node_id is not null then
    perform public.tournament_set_node_slot(v_node.next_node_id, v_node.next_slot, v_winner);
  end if;
  if v_node.loser_next_node_id is not null then
    perform public.tournament_set_node_slot(v_node.loser_next_node_id, v_node.loser_next_slot, v_loser);
  end if;
  return new;
end;
$$;
comment on function public.advance_knockout_winner() is 'S151: AFTER UPDATE OF status, home_score, away_score on matches for a FINISHED stage match that has a bracket node: stores the winner on the node, writes the winner into the next node slot and a semifinal loser into the third place node, creates the next match once both teams are known; a correction that changes the winner replaces the team in the next node and its SCHEDULED match in place (same match id). A tie or a missing score is refused (23514 knockout_result_invalid). Security definer, search_path empty.';
revoke execute on function public.advance_knockout_winner() from public, anon, authenticated;

create trigger advance_knockout_winner
  after update of status, home_score, away_score on public.matches
  for each row
  when (new.status = 'FINISHED' and new.stage_id is not null)
  execute function public.advance_knockout_winner();

--
-- 2. lifecycle
--
-- the S132 version, with the new FINISHED rule: a league with a knockout stage finishes after its final, and the
-- PLANNED -> STARTED step of a tournament also needs its first stage drawn and scheduled (tournament_start_ready, section 6)
create or replace function update_league_status_from_matches()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_status league_status;
  v_start_date timestamp with time zone;
  v_target league_status;
  v_has_matches boolean;
  v_has_scheduled boolean;
  v_has_finished boolean;
  v_knockout_stage uuid;
  v_knockout_complete boolean;
  v_now timestamp with time zone := now();
begin
  select l.status, l.start_date
  into v_status, v_start_date
  from leagues l
  where l.id = new.league_id;

  if not found then
    return new;
  end if;

  select
    exists (select 1 from matches m where m.league_id = new.league_id),
    exists (select 1 from matches m where m.league_id = new.league_id and m.status = 'SCHEDULED'),
    exists (select 1 from matches m where m.league_id = new.league_id and m.status = 'FINISHED')
  into v_has_matches, v_has_scheduled, v_has_finished;
  -- S151: null without a knockout stage, else true when the final node match and the third place node match (if any)
  -- are FINISHED. Read as the caller (RLS applies, like league_start_conditions_met): an owner or admin sees all rows.
  select s.id into v_knockout_stage from league_stages s where s.league_id = new.league_id and s.kind = 'knockout';
  if v_knockout_stage is not null then
    v_knockout_complete :=
      exists (select 1 from bracket_nodes n join matches m on m.id = n.match_id
              where n.stage_id = v_knockout_stage and n.kind = 'main'
                and n.round = (select max(n2.round) from bracket_nodes n2 where n2.stage_id = v_knockout_stage and n2.kind = 'main')
                and m.status = 'FINISHED')
      -- a third place node exists only where it can fill (generate_bracket refuses it for Q = 3)
      and not exists (select 1 from bracket_nodes n left join matches m on m.id = n.match_id
                      where n.stage_id = v_knockout_stage and n.kind = 'third_place' and (m.id is null or m.status <> 'FINISHED'));
  end if;

  -- one pass: PLANNED -> STARTED, then STARTED -> FINISHED, decided from the current state
  v_target := v_status;
  if v_target = 'PLANNED'
     and ((v_start_date <= current_date and public.league_start_conditions_met(new.league_id))
          or v_has_finished)
     and public.tournament_start_ready(new.league_id) then
    v_target := 'STARTED';
  end if;
  -- S151: with a knockout stage the final (and the third place match) decides, else every match FINISHED (S71)
  if v_target = 'STARTED'
     and ((v_knockout_complete is null and v_has_matches and not v_has_scheduled)
          or v_knockout_complete is true) then
    v_target := 'FINISHED';
  end if;

  update leagues
  set
    status = v_target,
    -- strictly after start_date (leagues_dates_logical), also when start_date is in the future
    finished_at = case
      when v_target = 'FINISHED' and v_status <> 'FINISHED'
        then greatest(v_now, v_start_date + interval '1 second')
      else finished_at
    end,
    updated_at = v_now
  where id = new.league_id;

  return new;
end;
$$;
comment on function update_league_status_from_matches() is 'Automatically transition league status based on match results (one pass to the final status; day boundary: start_date <= current_date, same as the cron; S132: PLANNED -> STARTED also needs the start conditions, or a FINISHED match; S151: a league with a knockout stage finishes when its final, and its third place match when the bracket has that node, are FINISHED, not before; S151: a tournament starts only when its first stage is drawn and scheduled)';

--
-- 3. locks
--
create function public.guard_tournament_results()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_kind public.stage_kind;
  v_node public.bracket_nodes%rowtype;
  v_target uuid;
begin
  -- the trigger WHEN clause already limits this to a FINISHED old row; an unchanged result passes
  if new.status is not distinct from old.status
     and new.home_score is not distinct from old.home_score
     and new.away_score is not distinct from old.away_score
     and new.set_scores is not distinct from old.set_scores then
    return new;
  end if;

  if old.stage_id is not null then
    select s.kind into v_kind from public.league_stages s where s.id = old.stage_id;
  end if;
  if old.stage_id is null or v_kind = 'groups' then
    -- a regular season match or a group match once the knockout bracket exists
    if exists (select 1 from public.league_stages s
               where s.league_id = old.league_id and s.kind = 'knockout' and s.generated_at is not null) then
      raise exception 'group_stage_locked' using errcode = '42501';
    end if;
  elsif v_kind = 'knockout' then
    select * into v_node from public.bracket_nodes n where n.match_id = old.id;
    if found then
      -- the match it feeds (and the third place match, for a semifinal) has started or has a result
      for v_target in select unnest(array[v_node.next_node_id, v_node.loser_next_node_id]) loop
        if v_target is not null and exists (
             select 1
             from public.bracket_nodes n
             join public.matches m on m.id = n.match_id
             where n.id = v_target
               and (m.started_at is not null or m.status = 'FINISHED' or m.home_score is not null or m.away_score is not null)) then
          raise exception 'knockout_result_locked' using errcode = '42501';
        end if;
      end loop;
    end if;
  end if;
  return new;
end;
$$;
comment on function public.guard_tournament_results() is 'S151: BEFORE UPDATE OF status, home_score, away_score, set_scores on matches, for a FINISHED match whose result changes (it fires before trigger_guard_finished_result, so before the S69 correction path): a group match, or a regular league match, once the knockout bracket exists is refused (42501 group_stage_locked); a knockout match whose next node match (or third place match) has started, has a result or is FINISHED is refused (42501 knockout_result_locked). Security definer, search_path empty.';
revoke execute on function public.guard_tournament_results() from public, anon, authenticated;

create trigger guard_tournament_results
  before update of status, home_score, away_score, set_scores on public.matches
  for each row
  when (old.status = 'FINISHED')
  execute function public.guard_tournament_results();

--
-- 4. a client cannot delete a stage match or change its teams (the bracket and the group schedule go through the RPCs)
--
create function public.guard_stage_match_changes()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user not in ('authenticated', 'anon') or old.stage_id is null then
    if tg_op = 'DELETE' then
      return old;
    end if;
    return new;
  end if;

  if tg_op = 'DELETE' then
    -- a league delete cascade passes (the league row is gone)
    if exists (select 1 from public.leagues l where l.id = old.league_id) then
      raise exception 'stage_match_protected' using errcode = '42501';
    end if;
    return old;
  end if;

  if new.home_team_id is distinct from old.home_team_id or new.away_team_id is distinct from old.away_team_id then
    raise exception 'stage_match_protected' using errcode = '42501';
  end if;
  return new;
end;
$$;
comment on function public.guard_stage_match_changes() is 'S151: BEFORE DELETE and BEFORE UPDATE OF home_team_id, away_team_id on matches. For authenticated and anon, a match of a stage (group or knockout) cannot be deleted (a league delete cascade passes) and its teams cannot change (42501 stage_match_protected); the S151 RPCs and the advancement trigger run as the owner and are not guarded. Other roles are not guarded.';
revoke execute on function public.guard_stage_match_changes() from public, anon, authenticated;

create trigger guard_stage_match_delete
  before delete on public.matches
  for each row execute function public.guard_stage_match_changes();
create trigger guard_stage_match_teams
  before update of home_team_id, away_team_id on public.matches
  for each row execute function public.guard_stage_match_changes();

--
-- 5. a client cannot insert a match without a stage into a tournament (the S150 stage_id column grant keeps clients off stage
--    matches; without this a stage-less insert starts an undrawn tournament and blocks its draw for good), nor into a league
--    whose playoff bracket exists (the regular table is frozen, like generate_league_schedule)
--
create function public.guard_tournament_match_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- security invoker on purpose: current_user is the API role; the league and its stages are read under their RLS (a caller who
  -- cannot see the league cannot insert)
  if current_user in ('authenticated', 'anon') and new.stage_id is null then
    if exists (select 1 from public.leagues l where l.id = new.league_id and l.format <> 'league') then
      raise exception 'use_tournament_rpc' using errcode = '42501';
    end if;
    if exists (select 1 from public.league_stages s
               where s.league_id = new.league_id and s.kind = 'knockout' and s.generated_at is not null) then
      raise exception 'group_stage_locked' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;
comment on function public.guard_tournament_match_insert() is 'S151: BEFORE INSERT on matches. For authenticated and anon, a match without a stage is refused in a league whose format is not league (a tournament; 42501 use_tournament_rpc: its matches come from the S151 RPCs and the advancement trigger, which run as the owner and are not guarded) and in a league whose playoff bracket exists (42501 group_stage_locked: the regular table is frozen). Security invoker (current_user is the caller), search_path empty.';
revoke execute on function public.guard_tournament_match_insert() from public, anon, authenticated;

create trigger guard_tournament_match_insert
  before insert on public.matches
  for each row execute function public.guard_tournament_match_insert();

--
-- 6. a tournament leaves PLANNED only when its first stage is drawn and its first matches exist (a groups_knockout league: the
--    groups drawn and the group schedule generated; a knockout league: the seeding drawn and the bracket generated, which is when its first match exists). A league
--    of the league format is not affected. The S132 cron and the match trigger test the predicate and wait; a status update
--    (transition_league_status_safe or a direct client update) is refused with stage_not_ready
--
create function public.tournament_start_ready(p_league_id uuid)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(
    (select case l.format
              when 'league' then true
              when 'groups_knockout' then exists (
                select 1 from public.league_stages s join public.matches m on m.stage_id = s.id
                where s.league_id = l.id and s.kind = 'groups' and s.drawn_at is not null)
              else exists (
                select 1 from public.league_stages s join public.matches m on m.stage_id = s.id
                where s.league_id = l.id and s.kind = 'knockout' and s.drawn_at is not null)
            end
     from public.leagues l where l.id = p_league_id),
    false);
$$;
comment on function public.tournament_start_ready(uuid) is 'S151: true for a league of the league format; for a groups_knockout league when the groups stage is drawn and has a match (the group schedule); for a knockout league when the knockout stage is drawn and has a match (the bracket is generated; generate_bracket creates the round 1 matches before it sets generated_at, so the match is the test); false for an unknown league. Used by the S132 cron, the match trigger and guard_tournament_start. Stable, security invoker (RLS applies to the caller, like league_start_conditions_met), search_path empty.';
revoke all on function public.tournament_start_ready(uuid) from public, anon;
grant execute on function public.tournament_start_ready(uuid) to authenticated, service_role;

create function public.guard_tournament_start()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.status = 'PLANNED' and new.status <> 'PLANNED' and new.format <> 'league'
     and not public.tournament_start_ready(new.id) then
    raise exception 'stage_not_ready' using errcode = '42501';
  end if;
  return new;
end;
$$;
comment on function public.guard_tournament_start() is 'S151: BEFORE UPDATE OF status on leagues. A league whose format is not league cannot leave PLANNED until tournament_start_ready (first stage drawn, first matches exist): 42501 stage_not_ready, for every writer (transition_league_status_safe, a direct client update). The S132 cron and the match trigger test the predicate first and do not start the league. Security invoker, search_path empty.';
revoke execute on function public.guard_tournament_start() from public, anon, authenticated;

create trigger guard_tournament_start
  before update of status on public.leagues
  for each row execute function public.guard_tournament_start();

-- the S132 cron: PLANNED -> STARTED also needs tournament_start_ready (grants kept by create or replace)
create or replace function transition_planned_leagues_to_started()
returns void
language plpgsql
set search_path = public
as $$
begin
  update leagues
  set
    status = 'STARTED',
    updated_at = now()
  where
    status = 'PLANNED'
    and start_date <= current_date
    and archived_at is null
    and public.league_start_conditions_met(id)
    and public.tournament_start_ready(id);
end;
$$;
comment on function transition_planned_leagues_to_started() is 'Daily cron job: transitions PLANNED leagues to STARTED when start_date is reached and the start conditions are met (S132: at least 4 teams and a match; S151: a tournament also needs its first stage drawn and scheduled, tournament_start_ready)';
