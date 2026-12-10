-- migration: 20260101000100_functions_triggers_views.sql
-- purpose: consolidated functions, triggers and views (final versions only).
-- conventions: every function pins search_path; RPC functions are SECURITY INVOKER
--              so RLS decides who may do what; execute grants are explicit.

--
-- view: league_standings
-- security_invoker so the underlying RLS of teams/matches applies to the caller
-- (a plain view runs as its owner and would expose private leagues to anon).
--
create view league_standings with (security_invoker = true) as
select
  t.league_id,
  t.id as team_id,
  count(m.id) filter (where m.status = 'FINISHED') as matches_played,
  sum(case when m.home_team_id = t.id and m.home_score > m.away_score then 1
           when m.away_team_id = t.id and m.away_score > m.home_score then 1
           else 0 end) as wins,
  sum(case when m.status = 'FINISHED'
           and ((m.home_team_id = t.id and m.home_score < m.away_score)
             or (m.away_team_id = t.id and m.away_score < m.home_score)) then 1
           else 0 end) as losses,
  sum(case when m.home_team_id = t.id then
             case m.home_score
               when 3 then case when m.away_score in (0,1) then 3 when m.away_score = 2 then 2 end
               when 2 then case when m.away_score = 3 then 1 end
             end
           when m.away_team_id = t.id then
             case m.away_score
               when 3 then case when m.home_score in (0,1) then 3 when m.home_score = 2 then 2 end
               when 2 then case when m.home_score = 3 then 1 end
             end end) as points,
  sum(case when m.home_team_id = t.id then m.home_score when m.away_team_id = t.id then m.away_score end) as sets_won,
  sum(case when m.home_team_id = t.id then m.away_score when m.away_team_id = t.id then m.home_score end) as sets_lost
from teams t
left join matches m on m.home_team_id = t.id or m.away_team_id = t.id
group by t.league_id, t.id;
comment on view league_standings is 'provides aggregated standings for each team in a league (volleyball points: 3-0/3-1 = 3, 3-2 = 2, 2-3 = 1). Runs with the caller''s RLS.';

grant select on league_standings to anon, authenticated, service_role;

--
-- audit columns (profiles, leagues)
-- authenticated callers: created_by/updated_by are always auth.uid().
-- no auth.uid() (service role, triggers, system jobs): the values supplied by the
-- caller are kept and must be present on insert.
--
create function handle_audit_fields()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    if auth.uid() is not null then
      new.created_by := auth.uid();
      new.updated_by := auth.uid();
    elsif new.created_by is null or new.updated_by is null then
      raise exception 'created_by and updated_by must be provided when not authenticated';
    end if;
  elsif tg_op = 'UPDATE' then
    if current_setting('app.archiving_profile', true) = 'on' then
      -- set by handle_profile_deletion: keep the audit columns it assigned
      null;
    elsif auth.uid() is not null then
      new.updated_by := auth.uid();
    elsif new.updated_by is null then
      raise exception 'updated_by must be provided when not authenticated';
    end if;
  end if;
  return new;
end;
$$;
comment on function handle_audit_fields() is 'Sets created_by/updated_by from auth.uid() when authenticated, otherwise keeps (and requires) the values supplied by the caller.';

create trigger trigger_set_audit_fields
  before insert or update on profiles
  for each row execute function handle_audit_fields();

create trigger trigger_set_audit_fields
  before insert or update on leagues
  for each row execute function handle_audit_fields();

--
-- profile on signup
--
create function handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- full_name = part of the email before '@' (fallback 'user'); an error here aborts the signup (atomic).
  insert into profiles (id, full_name, created_by, updated_by)
  values (new.id, coalesce(split_part(new.email, '@', 1), 'user'), new.id, new.id);
  return new;
end;
$$;
comment on function handle_new_user() is 'automatically creates a user profile when a new user signs up';

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();

--
-- profile deletion: hand the user's leagues to the archive user
-- SECURITY DEFINER: runs for the auth admin / the deleting user, who can neither read
-- auth.users nor update foreign leagues. Audit columns are rewritten too, otherwise the
-- FKs to auth.users would block deleting the auth user.
--
create function handle_profile_deletion()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  archive_user_id constant uuid := '00000000-0000-0000-0000-000000000002';
begin
  if exists (select 1 from auth.users where id = archive_user_id) then
    perform set_config('app.archiving_profile', 'on', true);  -- transaction-local, read by handle_audit_fields
    update leagues
    set user_id = archive_user_id,
        created_by = archive_user_id,
        updated_by = archive_user_id
    where user_id = old.id;
    perform set_config('app.archiving_profile', 'off', true);
  end if;
  return old;
end;
$$;
comment on function handle_profile_deletion() is 'transfers ownership of leagues from a deleted user to the archive user.';

create trigger trigger_handle_profile_deletion
  before delete on profiles
  for each row execute function handle_profile_deletion();

--
-- anonymize_team (RPC): keeps match history, removes identity. RLS limits it to league owners.
--
create function anonymize_team(team_id uuid) returns void
language plpgsql
set search_path = public
as $$
begin
  update teams
  set name = 'Team_' || team_id,
      logo_url = null
  where id = team_id;
end;
$$;
comment on function anonymize_team(uuid) is 'anonymizes team data for a given team_id.';

--
-- league version (optimistic locking)
--
create function increment_league_version()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  -- bump on every update unless the caller set the version explicitly
  if new.version = old.version then
    new.version := old.version + 1;
  end if;
  return new;
end;
$$;
comment on function increment_league_version() is 'Automatically increments league version on every update for optimistic locking';

create trigger trigger_increment_league_version
  before update on leagues
  for each row execute function increment_league_version();

--
-- set_scores validation
--
create function validate_set_scores()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_set jsonb;
  v_home_sets_won integer;
  v_away_sets_won integer;
  v_total_sets integer;
  v_set_index integer := 0;
  v_is_fifth_set boolean;
  v_win_threshold integer;
begin
  if new.set_scores is null then
    return new;
  end if;

  if jsonb_typeof(new.set_scores) != 'object' then
    raise exception 'set_scores must be a JSON object';
  end if;

  if not (new.set_scores ? 'sets') then
    raise exception 'set_scores must contain "sets" property';
  end if;

  if jsonb_typeof(new.set_scores -> 'sets') != 'array' then
    raise exception 'set_scores.sets must be an array';
  end if;

  for v_set in select jsonb_array_elements(new.set_scores -> 'sets')
  loop
    if jsonb_typeof(v_set) != 'object' then
      raise exception 'each set in set_scores.sets must be an object';
    end if;

    if not (v_set ? 'home' and v_set ? 'away') then
      raise exception 'each set must have "home" and "away" properties';
    end if;

    if (v_set ->> 'home')::integer < 0 or (v_set ->> 'home')::integer > 99 then
      raise exception 'home set score must be between 0 and 99';
    end if;

    if (v_set ->> 'away')::integer < 0 or (v_set ->> 'away')::integer > 99 then
      raise exception 'away set score must be between 0 and 99';
    end if;
  end loop;

  v_total_sets := jsonb_array_length(new.set_scores -> 'sets');
  v_home_sets_won := (
    select count(*)
    from jsonb_array_elements(new.set_scores -> 'sets') as s
    where (s ->> 'home')::integer > (s ->> 'away')::integer
  );
  v_away_sets_won := v_total_sets - v_home_sets_won;

  if v_total_sets < 3 or v_total_sets > 5 then
    raise exception 'total sets must be between 3 and 5';
  end if;

  if not ((v_home_sets_won = 3 and v_away_sets_won between 0 and 2) or
          (v_away_sets_won = 3 and v_home_sets_won between 0 and 2)) then
    raise exception 'winner must have 3 sets and loser must have 0-2 sets';
  end if;

  if new.home_score is not null and new.away_score is not null then
    if new.home_score != v_home_sets_won or new.away_score != v_away_sets_won then
      raise exception 'set_scores must match final home_score (%) and away_score (%)', v_home_sets_won, v_away_sets_won;
    end if;
  end if;

  -- per-set rules: 25 points (15 in a 5th set), 2 point margin, exactly 2 after the threshold
  for v_set in select jsonb_array_elements(new.set_scores -> 'sets')
  loop
    v_set_index := v_set_index + 1;
    v_is_fifth_set := (v_set_index = 5 and v_total_sets = 5);
    v_win_threshold := case when v_is_fifth_set then 15 else 25 end;

    declare
      v_home integer := (v_set ->> 'home')::integer;
      v_away integer := (v_set ->> 'away')::integer;
      v_winner_score integer;
      v_loser_score integer;
    begin
      if v_home = v_away then
        raise exception 'set scores cannot be equal for set %', v_set_index;
      end if;

      if v_home > v_away then
        v_winner_score := v_home;
        v_loser_score := v_away;
      else
        v_winner_score := v_away;
        v_loser_score := v_home;
      end if;

      if v_winner_score < v_win_threshold then
        raise exception 'set winner must score at least % points in set %', v_win_threshold, v_set_index;
      end if;

      if v_winner_score >= v_win_threshold and (v_winner_score - v_loser_score) < 2 then
        raise exception 'set must be won by at least 2 points in set %', v_set_index;
      end if;

      if v_winner_score > v_win_threshold and (v_winner_score - v_loser_score) <> 2 then
        raise exception 'deuce sets must be won by exactly 2 points in set %', v_set_index;
      end if;
    end;
  end loop;

  return new;
end;
$$;
comment on function validate_set_scores() is 'Validates matches.set_scores: structure, 3-5 sets, winner has 3, consistency with home/away score, per-set volleyball rules.';

create trigger validate_set_scores_trigger
  before insert or update on matches
  for each row execute function validate_set_scores();

--
-- league lifecycle driven by match changes
-- PLANNED -> STARTED when start_date passed or a match is finished,
-- STARTED -> FINISHED when no SCHEDULED match remains.
--
create function update_league_status_from_matches()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  update leagues
  set
    status = case
      when status = 'PLANNED' and (
        start_date <= now() or
        exists (select 1 from matches where league_id = new.league_id and status = 'FINISHED')
      ) then 'STARTED'

      when status = 'STARTED' and not exists (
        select 1 from matches where league_id = new.league_id and status = 'SCHEDULED'
      ) and exists (
        select 1 from matches where league_id = new.league_id
      ) then 'FINISHED'

      else status
    end,
    finished_at = case
      when status = 'STARTED' and not exists (
        select 1 from matches where league_id = new.league_id and status = 'SCHEDULED'
      ) then now()
      else finished_at
    end,
    updated_at = now()
  where id = new.league_id;

  return new;
end;
$$;
comment on function update_league_status_from_matches() is 'Automatically transition league status based on match results';

create trigger trigger_update_league_status_on_match
  after insert or update on matches
  for each row execute function update_league_status_from_matches();

--
-- cron job target: PLANNED -> STARTED when start_date is reached.
-- Only the scheduler (postgres) and the transition-league-status edge function (service_role) may call it.
--
create function transition_planned_leagues_to_started()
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
    and archived_at is null;
end;
$$;
comment on function transition_planned_leagues_to_started() is 'Daily cron job: transitions PLANNED leagues to STARTED when start_date is reached';

--
-- RPC: transition_league_status_safe (optimistic locking, forward-only)
-- SECURITY INVOKER: RLS limits it to the league owner (service_role bypasses RLS).
--
create function transition_league_status_safe(
  p_league_id uuid,
  p_expected_version integer,
  p_new_status league_status,
  p_finished_at timestamp with time zone default null
)
returns table(success boolean, new_version integer, error_message text)
language plpgsql
set search_path = public
as $$
declare
  v_current_version integer;
  v_current_status league_status;
  v_new_version integer;
begin
  select version, status into v_current_version, v_current_status
  from leagues
  where id = p_league_id
  for update;

  if not found then
    return query select false, 0, 'League not found'::text;
    return;
  end if;

  if v_current_version != p_expected_version then
    return query select false, v_current_version, 'Version mismatch - league was updated by another process'::text;
    return;
  end if;

  if v_current_status = p_new_status then
    return query select false, v_current_version, 'League is already in target status'::text;
    return;
  end if;

  if (v_current_status = 'STARTED' and p_new_status = 'PLANNED') or
     (v_current_status = 'FINISHED' and p_new_status in ('PLANNED', 'STARTED')) then
    return query select false, v_current_version, 'Invalid status transition - cannot move backward'::text;
    return;
  end if;

  update leagues
  set
    status = p_new_status,
    finished_at = case when p_new_status = 'FINISHED' then coalesce(p_finished_at, now()) else finished_at end,
    updated_at = now()
  where id = p_league_id
  returning version into v_new_version;

  return query select true, v_new_version, null::text;
end;
$$;
comment on function transition_league_status_safe(uuid, integer, league_status, timestamp with time zone) is 'Safely transitions league status with optimistic locking. Returns success flag, new version, and error message if failed.';

--
-- RPC: generate_league_schedule (atomic replace of SCHEDULED matches)
-- SECURITY INVOKER: delete/insert go through the matches RLS, so only the league owner succeeds.
-- All rows are inserted into p_league_id (a league_id inside p_matches is ignored).
--
create function generate_league_schedule(
  p_league_id uuid,
  p_matches jsonb
)
returns table(success boolean, matches_created integer, error_message text)
language plpgsql
set search_path = public
as $$
declare
  v_inserted_count integer;
begin
  begin
    delete from matches
    where league_id = p_league_id
      and status = 'SCHEDULED';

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
comment on function generate_league_schedule(uuid, jsonb) is 'Atomically replaces all SCHEDULED matches of a league with the given matches (jsonb array of {home_team_id, away_team_id, scheduled_at}).';

--
-- function execute grants
-- functions are executable by PUBLIC by default; lock down explicitly.
--
revoke execute on function
  handle_audit_fields(), handle_new_user(), handle_profile_deletion(),
  increment_league_version(), validate_set_scores(), update_league_status_from_matches(),
  transition_planned_leagues_to_started(),
  anonymize_team(uuid), generate_league_schedule(uuid, jsonb),
  transition_league_status_safe(uuid, integer, league_status, timestamp with time zone)
  from public, anon, authenticated;

grant execute on function
  anonymize_team(uuid), generate_league_schedule(uuid, jsonb),
  transition_league_status_safe(uuid, integer, league_status, timestamp with time zone)
  to authenticated, service_role;

grant execute on function transition_planned_leagues_to_started() to service_role;
