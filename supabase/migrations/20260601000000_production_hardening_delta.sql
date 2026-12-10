-- migration: 20260601000000_production_hardening_delta.sql
-- purpose: forward delta from the LEGACY schema (13 legacy migrations, as hosted before the
--          squash) to the final state of the squashed baseline 20260101000000..000400.
--          Applied after the history repair and before the S86 migrations (20261208*).
-- spec: specification/2026-12-09_1200-production-hardening-delta-migration.md (S89)
-- implements docs/legacy/migration-squash-report.md, "Behaviour changes":
--   1. league_standings is security_invoker (view option)
--   2. generate_league_schedule and transition_league_status_safe are SECURITY INVOKER, search_path pinned
--   3. EXECUTE revoked from public/anon/authenticated where the baseline does; cron command schema-qualified
--   4. archive user's leagues are no longer readable by every authenticated user (policy set)
--   5. matches insert/update require both teams to belong to the match's league (policy set)
--   6. handle_profile_deletion is SECURITY DEFINER and reassigns audit columns; handle_audit_fields
--      honours the transaction-local flag app.archiving_profile (audit function body)
--   7. leagues_status_transition_valid and idx_leagues_version dropped; RLS policies renamed and merged
--   8. search_path pinned on every function
-- Only DDL: create or replace, drop ... if exists, alter ... if exists, comment, grant/revoke,
-- cron.schedule (upserts by job name). No insert, update or delete: no data changes.
-- Re-running the file changes nothing (gate B).

--
-- 1. view: league_standings is security_invoker (squash item 1)
--
alter view public.league_standings set (security_invoker = true);
comment on view league_standings is 'provides aggregated standings for each team in a league (volleyball points: 3-0/3-1 = 3, 3-2 = 2, 2-3 = 1). Runs with the caller''s RLS.';

--
-- 2. dropped tautological constraint and redundant index (squash item 7)
--
alter table public.leagues drop constraint if exists leagues_status_transition_valid;
drop index if exists public.idx_leagues_version;

--
-- 3. comments that exist only in the legacy schema
--
comment on index public.idx_leagues_user_id is null;
comment on index public.idx_matches_away_team_id is null;
comment on index public.idx_matches_home_team_id is null;
comment on index public.idx_matches_league_id is null;
comment on index public.idx_matches_scheduled_at is null;
comment on index public.idx_matches_status is null;
comment on index public.idx_teams_league_id is null;
comment on trigger trigger_handle_profile_deletion on public.profiles is null;
comment on trigger trigger_increment_league_version on public.leagues is null;
comment on trigger trigger_set_audit_fields on public.leagues is null;
comment on trigger trigger_set_audit_fields on public.profiles is null;
comment on trigger trigger_update_league_status_on_match on public.matches is null;

--
-- 4. column comments of the baseline
--
comment on column leagues.version is 'Version number for optimistic locking. Incremented on every update (trigger_increment_league_version) to prevent race conditions in status transitions';
comment on column matches.set_scores is 'Optional detailed set-by-set scores in format: {"sets": [{"home": <0-99>, "away": <0-99>}, ...]}. Each set must have 0-99 points. Entire object is optional. Validated by trigger validate_set_scores_trigger.';

--
-- 5. functions: baseline bodies, security mode and search_path (squash items 2, 6, 8)
--
create or replace function handle_audit_fields()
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

create or replace function handle_new_user()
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

create or replace function handle_profile_deletion()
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

create or replace function anonymize_team(team_id uuid) returns void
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

create or replace function increment_league_version()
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

create or replace function validate_set_scores()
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

create or replace function update_league_status_from_matches()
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
    and archived_at is null;
end;
$$;

create or replace function transition_league_status_safe(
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

comment on function handle_audit_fields() is 'Sets created_by/updated_by from auth.uid() when authenticated, otherwise keeps (and requires) the values supplied by the caller.';
comment on function handle_new_user() is 'automatically creates a user profile when a new user signs up';
comment on function handle_profile_deletion() is 'transfers ownership of leagues from a deleted user to the archive user.';
comment on function anonymize_team(uuid) is 'anonymizes team data for a given team_id.';
comment on function increment_league_version() is 'Automatically increments league version on every update for optimistic locking';
comment on function validate_set_scores() is 'Validates matches.set_scores: structure, 3-5 sets, winner has 3, consistency with home/away score, per-set volleyball rules.';
comment on function update_league_status_from_matches() is 'Automatically transition league status based on match results';
comment on function transition_planned_leagues_to_started() is 'Daily cron job: transitions PLANNED leagues to STARTED when start_date is reached';
comment on function transition_league_status_safe(uuid, integer, league_status, timestamp with time zone) is 'Safely transitions league status with optimistic locking. Returns success flag, new version, and error message if failed.';
comment on function generate_league_schedule(uuid, jsonb) is 'Atomically replaces all SCHEDULED matches of a league with the given matches (jsonb array of {home_team_id, away_team_id, scheduled_at}).';

--
-- 6. RLS policies: drop the legacy-only names, then the baseline set (squash items 4, 5, 7)
--
drop policy if exists "Users can view matches in own or public leagues" on public.matches;
drop policy if exists "Users can view own leagues and public leagues" on public.leagues;
drop policy if exists "Users can view teams in own or public leagues" on public.teams;
drop policy if exists "allow auth users to delete matches in their leagues" on public.matches;
drop policy if exists "allow auth users to delete teams in their leagues" on public.teams;
drop policy if exists "allow auth users to delete their own leagues" on public.leagues;
drop policy if exists "allow auth users to delete their own profile" on public.profiles;
drop policy if exists "allow auth users to insert matches in their leagues" on public.matches;
drop policy if exists "allow auth users to insert teams in their leagues" on public.teams;
drop policy if exists "allow auth users to insert their own leagues" on public.leagues;
drop policy if exists "allow auth users to insert their own profile" on public.profiles;
drop policy if exists "allow auth users to read matches in their leagues" on public.matches;
drop policy if exists "allow auth users to read teams in their leagues" on public.teams;
drop policy if exists "allow auth users to read their own leagues" on public.leagues;
drop policy if exists "allow auth users to read their own profile" on public.profiles;
drop policy if exists "allow auth users to update matches in their leagues" on public.matches;
drop policy if exists "allow auth users to update teams in their leagues" on public.teams;
drop policy if exists "allow auth users to update their own leagues" on public.leagues;
drop policy if exists "allow auth users to update their own profile" on public.profiles;
drop policy if exists allow_anon_read_on_matches_in_public_leagues on public.matches;
drop policy if exists allow_anon_read_on_public_leagues on public.leagues;
drop policy if exists allow_anon_read_on_teams_in_public_leagues on public.teams;

drop policy if exists profiles_select on public.profiles;
drop policy if exists profiles_insert on public.profiles;
drop policy if exists profiles_update on public.profiles;
drop policy if exists profiles_delete on public.profiles;
drop policy if exists leagues_select on public.leagues;
drop policy if exists leagues_insert on public.leagues;
drop policy if exists leagues_update on public.leagues;
drop policy if exists leagues_delete on public.leagues;
drop policy if exists teams_select on public.teams;
drop policy if exists teams_insert on public.teams;
drop policy if exists teams_update on public.teams;
drop policy if exists teams_delete on public.teams;
drop policy if exists matches_select on public.matches;
drop policy if exists matches_insert on public.matches;
drop policy if exists matches_update on public.matches;
drop policy if exists matches_delete on public.matches;

create policy profiles_select on profiles for select to authenticated using (auth.uid() = id);

create policy profiles_insert on profiles for insert to authenticated with check (auth.uid() = id);

create policy profiles_update on profiles for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);

create policy profiles_delete on profiles for delete to authenticated using (auth.uid() = id);

create policy leagues_select on leagues for select to anon, authenticated
  using (is_public = true or auth.uid() = user_id);

create policy leagues_insert on leagues for insert to authenticated with check (auth.uid() = user_id);

create policy leagues_update on leagues for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy leagues_delete on leagues for delete to authenticated using (auth.uid() = user_id);

create policy teams_select on teams for select to anon, authenticated
  using (exists (select 1 from leagues where leagues.id = teams.league_id));

create policy teams_insert on teams for insert to authenticated
  with check (exists (select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()));

create policy teams_update on teams for update to authenticated
  using (exists (select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()))
  with check (exists (select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()));

create policy teams_delete on teams for delete to authenticated
  using (exists (select 1 from leagues where leagues.id = teams.league_id and leagues.user_id = auth.uid()));

create policy matches_select on matches for select to anon, authenticated
  using (exists (select 1 from leagues where leagues.id = matches.league_id));

create policy matches_insert on matches for insert to authenticated
  with check (
    exists (select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid())
    and exists (select 1 from teams where teams.id = matches.home_team_id and teams.league_id = matches.league_id)
    and exists (select 1 from teams where teams.id = matches.away_team_id and teams.league_id = matches.league_id)
  );

create policy matches_update on matches for update to authenticated
  using (exists (select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid()))
  with check (
    exists (select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid())
    and exists (select 1 from teams where teams.id = matches.home_team_id and teams.league_id = matches.league_id)
    and exists (select 1 from teams where teams.id = matches.away_team_id and teams.league_id = matches.league_id)
  );

create policy matches_delete on matches for delete to authenticated
  using (exists (select 1 from leagues where leagues.id = matches.league_id and leagues.user_id = auth.uid()));


--
-- 7. cron job command (squash item 3); cron.schedule upserts by job name
--
create extension if not exists pg_cron;

select cron.schedule(
  'transition-planned-leagues-to-started',
  '5 0 * * *',
  $$ select public.transition_planned_leagues_to_started(); $$
);

--
-- 8. execute grants (squash item 3)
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
