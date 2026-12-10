-- migration: 20261208150200_referee_link_fixes2.sql
-- purpose: S86 slice A1b verifier fixes (iteration 3, final), applied on top of 20261208150100_referee_link_fixes.sql
--          (not edited).
-- contents:
--   1. guard_live_match: a started match that is FINISHED cannot be reopened (status FINISHED -> other) by a
--      client; the error is match_is_live. Score corrections that keep FINISHED stay allowed (decision 0002).
--      Matches with started_at null are unaffected.
--   2. push_match_live: completed_sets may hold current_set - 1 sets, or current_set sets when one side has won
--      3 sets (the final state before submit_match_result). The other checks stay.
-- The rate limit in claim_match_referee is not serialised by design (see the spec Backtrack).

--
-- 1. live lock with the reopen rule
--
create or replace function guard_live_match()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if coalesce(current_setting('app.referee_rpc', true), '') = 'on'
     and current_user not in ('authenticated', 'anon') then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.started_at is not null or new.started_by is not null or new.stats_status <> 'none' then
      raise exception 'match_state_rpc_only';
    end if;
    return new;
  end if;

  -- UPDATE. started_by may only be cleared (FK set null when the auth user is deleted); no other change
  -- of started_by, and no change of started_at or stats_status, is allowed without the RPC.
  if new.started_at is distinct from old.started_at
     or new.stats_status is distinct from old.stats_status
     or (new.started_by is distinct from old.started_by
         and not (new.started_by is null and old.started_by is not null)) then
    raise exception 'match_state_rpc_only';
  end if;

  -- a started match that is FINISHED cannot be reopened by a client (the referee's result stands
  -- until a correction keeps it FINISHED, decision 0002)
  if old.started_at is not null
     and old.status = 'FINISHED'
     and new.status <> 'FINISHED' then
    raise exception 'match_is_live';
  end if;

  -- live only: started and not FINISHED
  if old.started_at is not null
     and old.status <> 'FINISHED'
     and (new.status is distinct from old.status
          or new.home_score is distinct from old.home_score
          or new.away_score is distinct from old.away_score
          or new.set_scores is distinct from old.set_scores) then
    raise exception 'match_is_live';
  end if;

  return new;
end;
$$;
comment on function guard_live_match() is 'BEFORE INSERT OR UPDATE on matches. Without the RPC bypass (app.referee_rpc = on and a non-client current_user): rejects setting started_at, started_by or stats_status; reopening a started FINISHED match; and status, home_score, away_score, set_scores while a match is live (started and not FINISHED).';

--
-- 2. push_match_live with the final-state length rule
--
create or replace function push_match_live(p_match_id uuid, p_rev integer, p_live jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match matches%rowtype;
  v_serving text;
  v_sets jsonb;
  v_set jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  select * into v_match from matches where id = p_match_id for update;
  if not found or not exists (
    select 1 from match_referees where match_id = p_match_id and referee_user_id = v_uid
  ) then
    raise exception 'not_match_referee' using errcode = '42501';
  end if;

  if v_match.status = 'FINISHED' then
    raise exception 'match_finished';
  end if;
  if v_match.started_at is null then
    raise exception 'match_not_started';
  end if;

  -- payload validation (rev cap, every range, completed_sets shape and count, serving)
  if p_rev is null or p_rev < 0 or p_rev > 1000000 then
    raise exception 'invalid_live_payload';
  end if;
  if p_live is null or jsonb_typeof(p_live) <> 'object' then
    raise exception 'invalid_live_payload';
  end if;
  if not (referee_json_int_in_range(p_live -> 'current_set', 1, 5)
          and referee_json_int_in_range(p_live -> 'home_points', 0, 99)
          and referee_json_int_in_range(p_live -> 'away_points', 0, 99)
          and referee_json_int_in_range(p_live -> 'home_sets', 0, 3)
          and referee_json_int_in_range(p_live -> 'away_sets', 0, 3)) then
    raise exception 'invalid_live_payload';
  end if;

  v_serving := p_live ->> 'serving';
  if v_serving is not null and v_serving not in ('home', 'away') then
    raise exception 'invalid_live_payload';
  end if;

  v_sets := p_live -> 'completed_sets';
  if v_sets is null or jsonb_typeof(v_sets) <> 'array' or jsonb_array_length(v_sets) > 5 then
    raise exception 'invalid_live_payload';
  end if;
  -- the sets before the current one (current_set - 1); or, in the final state before submit_match_result
  -- (one side has won 3 sets), all sets including the current one (current_set)
  if not (
    jsonb_array_length(v_sets) = (p_live ->> 'current_set')::integer - 1
    or (jsonb_array_length(v_sets) = (p_live ->> 'current_set')::integer
        and greatest((p_live ->> 'home_sets')::integer, (p_live ->> 'away_sets')::integer) = 3)
  ) then
    raise exception 'invalid_live_payload';
  end if;
  for v_set in select value from jsonb_array_elements(v_sets)
  loop
    if jsonb_typeof(v_set) <> 'object'
       or not (v_set ? 'home' and v_set ? 'away')
       or (select count(*) from jsonb_object_keys(v_set)) <> 2
       or not referee_json_int_in_range(v_set -> 'home', 0, 99)
       or not referee_json_int_in_range(v_set -> 'away', 0, 99) then
      raise exception 'invalid_live_payload';
    end if;
  end loop;

  -- the row is created by start_match, so only an update can happen here
  update match_live
  set rev = p_rev,
      current_set = (p_live ->> 'current_set')::smallint,
      home_points = (p_live ->> 'home_points')::smallint,
      away_points = (p_live ->> 'away_points')::smallint,
      home_sets = (p_live ->> 'home_sets')::smallint,
      away_sets = (p_live ->> 'away_sets')::smallint,
      completed_sets = v_sets,
      serving = v_serving,
      updated_at = now(),
      updated_by = v_uid
  where match_id = p_match_id and rev < p_rev;

  return (select to_jsonb(ml) from match_live ml where ml.match_id = p_match_id);
end;
$$;
comment on function push_match_live(uuid, integer, jsonb) is 'Assigned referee: stores the live state when p_rev is higher than the stored rev (cap 1000000), otherwise returns the stored row. Raises invalid_live_payload for out-of-range or malformed values, or completed_sets whose length is not current_set - 1 (or current_set when one side has 3 sets).';
