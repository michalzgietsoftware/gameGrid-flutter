-- migration: 20261216100000_league_start_conditions.sql
-- purpose: S132. A PLANNED league becomes STARTED only when its start date is reached AND its start
--          conditions are met (at least 4 teams and at least one match). Also: a one-off repair of leagues
--          that started without the conditions, and a guard that keeps start_date editable only while PLANNED.
-- spec: specification/2026-12-16_1000-league-start-conditions.md (S132, database part)
-- contents:
--   1. league_start_conditions_met(uuid): shared predicate, used by the cron, the match trigger and the repair
--   2. transition_planned_leagues_to_started(): cron, adds the predicate (grants unchanged)
--   3. update_league_status_from_matches(): PLANNED -> STARTED needs (date reached and conditions) or a FINISHED match
--   4. repair: STARTED leagues without a FINISHED match and without the conditions go back to PLANNED
--   5. guard_league_start_date (BEFORE UPDATE OF start_date on leagues): start_date changes only while PLANNED
-- rules:
--   - applied migrations are not edited; the S71 trigger body is copied with the one changed condition
--   - the status transitions do not change start_date, so the guard does not block them
--   - the trigger is SECURITY INVOKER (S71): it runs as the writer of the match, so authenticated and
--     service_role need EXECUTE on the predicate; the cron and the repair run as postgres (owner)
-- rollback: scratchpad s132_rollback.sql (previous bodies; the repair is not reversible by SQL)

--
-- 1. shared predicate
--
-- 4 is the minimum team count of a schedule: LeagueRules.canGenerateSchedule (lib/domain/league_rules.dart).
-- The SQL generator generate_league_schedule does not check it; the app does. Keep the two in step.
create or replace function public.league_start_conditions_met(p_league_id uuid)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select
    (select count(*) from public.teams t where t.league_id = p_league_id) >= 4
    and exists (select 1 from public.matches m where m.league_id = p_league_id);
$$;
comment on function public.league_start_conditions_met(uuid) is 'S132: true when the league has at least 4 teams (the schedule minimum, LeagueRules.canGenerateSchedule) and at least one match. Used by the cron, the match status trigger and the repair. Stable, security invoker (RLS applies to the caller: a caller who cannot see all teams gets false, the start waits for the cron), search_path empty.';

revoke all on function public.league_start_conditions_met(uuid) from public, anon, authenticated;
grant execute on function public.league_start_conditions_met(uuid) to authenticated, service_role;

--
-- 2. cron: PLANNED -> STARTED also needs the conditions (grants of the function are kept by create or replace)
--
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
    and public.league_start_conditions_met(id);
end;
$$;
comment on function transition_planned_leagues_to_started() is 'Daily cron job: transitions PLANNED leagues to STARTED when start_date is reached and the start conditions are met (S132: at least 4 teams and a match)';

--
-- 3. match trigger: the S71 body, with the conditions on the PLANNED -> STARTED step
--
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
  if v_target = 'PLANNED'
     and ((v_start_date <= current_date and public.league_start_conditions_met(new.league_id))
          or v_has_finished) then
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
comment on function update_league_status_from_matches() is 'Automatically transition league status based on match results (one pass to the final status; day boundary: start_date <= current_date, same as the cron; S132: PLANNED -> STARTED also needs the start conditions, or a FINISHED match)';

--
-- 4. one-off repair: a STARTED league that has no FINISHED match and does not meet the start conditions goes
--    back to PLANNED. Archived and FINISHED leagues are left alone. The ids are listed in a notice so that the
--    affected leagues can be found afterwards (the repair cannot be reversed automatically).
--    The leagues guards do not block it: archived_at and user_id do not change, start_date does not change,
--    and handle_audit_fields keeps the existing updated_by (not null for every league row).
--
do $$
declare
  v_ids uuid[];
  v_count integer;
begin
  select coalesce(array_agg(l.id order by l.id), '{}'::uuid[])
  into v_ids
  from public.leagues l
  where l.status = 'STARTED'
    and l.archived_at is null
    and l.finished_at is null
    and not exists (select 1 from public.matches m where m.league_id = l.id and m.status = 'FINISHED')
    and not public.league_start_conditions_met(l.id);

  update public.leagues l
  set status = 'PLANNED', updated_at = now()
  where l.status = 'STARTED'
    and l.archived_at is null
    and l.finished_at is null
    and not exists (select 1 from public.matches m where m.league_id = l.id and m.status = 'FINISHED')
    and not public.league_start_conditions_met(l.id);
  get diagnostics v_count = row_count;

  raise notice 'S132 repair: % started league(s) set back to PLANNED, ids: %', v_count, v_ids;
end;
$$;

--
-- 5. start date guard: start_date changes only while the league is PLANNED (owner and admin, RLS decides who)
--    The status transitions above never change start_date, so they pass the guard. A single UPDATE that changes
--    start_date and status together is refused too: the old and the new status must both be PLANNED.
--
create function public.guard_league_start_date()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.start_date is distinct from old.start_date
     and (old.status <> 'PLANNED' or new.status <> 'PLANNED') then
    raise exception 'league_start_date_locked' using errcode = '42501';
  end if;
  return new;
end;
$$;
comment on function public.guard_league_start_date() is 'S132: refuses a change of leagues.start_date unless the league is PLANNED before and after the update (errcode 42501, league_start_date_locked). Invoker, search_path empty.';

revoke execute on function public.guard_league_start_date() from public, anon, authenticated;

create trigger leagues_guard_start_date
  before update of start_date on public.leagues
  for each row execute function public.guard_league_start_date();
