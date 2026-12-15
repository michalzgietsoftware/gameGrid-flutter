-- migration: 20261214150000_one_time_result_entry.sql
-- purpose: S69, one-time result entry and owner-only correction (decision 0002, Q-05 option b, step 2).
-- contents:
--   1. match_result_log: kind 'corrected' and a reason column (S70 table extended, not edited)
--   2. log_match_result_change (S70 trigger function) writes kind 'corrected' with the reason
--      when the correction bypass is on (create or replace; trigger and grants unchanged)
--   3. guard_finished_result: BEFORE UPDATE on matches. A FINISHED match cannot change status,
--      home_score, away_score or set_scores, unless the correction bypass is on
--      (app.result_correction = on AND current_user not a client role). Error: P0001 result_already_submitted
--   4. correct_match_result(p_match_id, p_home, p_away, p_set_scores, p_reason): SECURITY DEFINER,
--      owner only (has_league_role owner), non-empty reason, sets the bypass for its own update only
-- Not guarded on purpose: schedule columns (scheduled_at, court, ...), team ids, stats/live columns
-- (guard_live_match keeps protecting started_at, started_by, stats_status).
-- The applied migrations are not edited.

--
-- 1. log table: kind 'corrected' and reason
--
alter table match_result_log drop constraint if exists match_result_log_kind_check;
alter table match_result_log
  add constraint match_result_log_kind_check check (kind in ('entered', 'overwritten', 'corrected')),
  add column reason text,
  add constraint match_result_log_reason_check check (kind <> 'corrected' or length(btrim(reason)) > 0);

comment on column match_result_log.kind is 'entered = first result of a match, overwritten = a later change of the result, corrected = owner correction through correct_match_result (reason required)';
comment on column match_result_log.reason is 'Reason given for a corrected row (required for kind corrected, null otherwise)';

--
-- 2. log trigger: a correction is recorded as kind corrected with the reason from the transaction setting
--
create or replace function log_match_result_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_kind text;
  v_reason text := null;
begin
  if old.status is not distinct from new.status
     and old.home_score is not distinct from new.home_score
     and old.away_score is not distinct from new.away_score
     and old.set_scores is not distinct from new.set_scores then
    return new;
  end if;

  if coalesce(current_setting('app.result_correction', true), '') = 'on'
     and current_user not in ('authenticated', 'anon') then
    v_kind := 'corrected';
    v_reason := current_setting('app.result_correction_reason', true);
  elsif (old.home_score is null and old.away_score is null)
     or (old.status <> 'FINISHED' and new.status = 'FINISHED') then
    v_kind := 'entered';
  else
    v_kind := 'overwritten';
  end if;

  insert into match_result_log (
    match_id, league_id, kind, changed_by, reason,
    old_status, new_status,
    old_home_score, new_home_score,
    old_away_score, new_away_score,
    old_set_scores, new_set_scores
  ) values (
    new.id, new.league_id, v_kind, auth.uid(), v_reason,
    old.status, new.status,
    old.home_score, new.home_score,
    old.away_score, new.away_score,
    old.set_scores, new.set_scores
  );

  return new;
end;
$$;
comment on function log_match_result_change() is 'Writes a match_result_log row when status, home_score, away_score or set_scores change on matches: entered (first result), overwritten (later change) or corrected (owner correction, with reason).';

--
-- 3. one-time guard: the result of a FINISHED match is write-once for clients
--
create function guard_finished_result()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if old.status is distinct from 'FINISHED' then
    return new;
  end if;

  if new.status is not distinct from old.status
     and new.home_score is not distinct from old.home_score
     and new.away_score is not distinct from old.away_score
     and new.set_scores is not distinct from old.set_scores then
    return new;
  end if;

  if coalesce(current_setting('app.result_correction', true), '') = 'on'
     and current_user not in ('authenticated', 'anon') then
    return new;
  end if;

  raise exception 'result_already_submitted' using errcode = 'P0001';
end;
$$;
comment on function guard_finished_result() is 'BEFORE UPDATE on matches: a FINISHED match cannot change status, home_score, away_score or set_scores, except through correct_match_result (app.result_correction = on and a non-client current_user). Raises P0001 result_already_submitted.';

revoke execute on function guard_finished_result() from public, anon, authenticated;

create trigger trigger_guard_finished_result
  before update on matches
  for each row execute function guard_finished_result();

--
-- 4. correct_match_result: the owner corrects a FINISHED result with a reason
--
create function correct_match_result(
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
      set_scores = p_set_scores
  where id = p_match_id;
  perform set_config('app.result_correction', 'off', true);
  perform set_config('app.result_correction_reason', '', true);
end;
$$;
comment on function public.correct_match_result(uuid, smallint, smallint, jsonb, text) is 'League owner only (not admin): corrects the result of a FINISHED match. Reason required (max 500). Written through the bypass of guard_finished_result and logged as kind corrected in match_result_log.';

revoke all on function public.correct_match_result(uuid, smallint, smallint, jsonb, text) from public, anon;
grant execute on function public.correct_match_result(uuid, smallint, smallint, jsonb, text) to authenticated;
