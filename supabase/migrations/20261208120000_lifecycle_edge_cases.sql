-- migration: 20261208120000_lifecycle_edge_cases.sql
-- purpose: S71, fixes three quirks found while squashing the migrations (docs/legacy/migration-squash-report.md):
--   1. the lifecycle advanced only ONE step per match write (PLANNED -> STARTED needed one write,
--      STARTED -> FINISHED another). The trigger now computes the target status in one pass.
--   2. finishing a league whose start_date is in the future violated leagues_dates_logical
--      (finished_at must be > start_date). finished_at = greatest(now(), start_date + 1 second).
--   3. the match trigger compared start_date with now(), the cron with current_date. Both now use
--      the same predicate: start_date <= current_date (see transition_planned_leagues_to_started,
--      unchanged by this migration).
-- The trigger keeps its signature, SECURITY INVOKER (no security definer) and search_path pin;
-- create or replace keeps the existing trigger binding and comment.
-- The applied baseline (20260101000100_functions_triggers_views.sql) is not edited.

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

  -- one pass: PLANNED -> STARTED, then STARTED -> FINISHED, decided from the current state
  v_target := v_status;
  if v_target = 'PLANNED' and (v_start_date <= current_date or v_has_finished) then
    v_target := 'STARTED';
  end if;
  if v_target = 'STARTED' and v_has_matches and not v_has_scheduled then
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
comment on function update_league_status_from_matches() is 'Automatically transition league status based on match results (one pass to the final status; day boundary: start_date <= current_date, same as the cron)';
