-- Migration: Add League Lifecycle Management
-- Version: 0.2.0
-- Date: 2025-11-06
-- Description: Add league status, start_date, finished_at, archived_at, and is_public fields
--              Implement automatic status transitions and RLS policies for public leagues

-- ============================================================================
-- 1. Create enum type for league status
-- ============================================================================

create type league_status as enum ('PLANNED', 'STARTED', 'FINISHED');

comment on type league_status is 'League lifecycle states: PLANNED (setup phase), STARTED (active), FINISHED (completed)';

-- ============================================================================
-- 2. Add new columns to leagues table
-- ============================================================================

alter table leagues
  add column status league_status not null default 'PLANNED',
  add column start_date timestamp with time zone,
  add column finished_at timestamp with time zone,
  add column archived_at timestamp with time zone,
  add column is_public boolean not null default false;

comment on column leagues.status is 'Current lifecycle status of the league';
comment on column leagues.start_date is 'Date when the league is scheduled to start (first match date)';
comment on column leagues.finished_at is 'Timestamp when league was marked as finished (all matches completed)';
comment on column leagues.archived_at is 'Timestamp when league was archived (soft delete for started/finished leagues)';
comment on column leagues.is_public is 'Whether league is publicly viewable (true) or private to owner (false)';

-- ============================================================================
-- 3. Add constraints
-- ============================================================================

alter table leagues
  add constraint leagues_dates_logical
  check (finished_at is null or start_date is null or finished_at > start_date);

comment on constraint leagues_dates_logical on leagues is 'Ensure finished_at is always after start_date';

-- ============================================================================
-- 4. Create indexes for performance
-- ============================================================================

create index idx_leagues_status on leagues(status);
create index idx_leagues_start_date on leagues(start_date);
create index idx_leagues_archived on leagues(archived_at) where archived_at is not null;
create index idx_leagues_is_public on leagues(is_public) where is_public = true;
create index idx_leagues_user_status on leagues(user_id, status) where archived_at is null;

-- ============================================================================
-- 5. Migrate existing data
-- ============================================================================

-- For existing leagues, set start_date based on first match or current date
update leagues
set start_date = coalesce(
  -- Use date of first match if schedule exists
  (
    select min(scheduled_at)
    from matches
    where matches.league_id = leagues.id
  ),
  -- Otherwise use current date
  current_date
)
where start_date is null;

-- Make start_date required after migration
alter table leagues
  alter column start_date set not null;

-- ============================================================================
-- 6. Function to update league status from match results
-- ============================================================================

create or replace function update_league_status_from_matches()
returns trigger as $$
begin
  -- When a match result is added, check if league should transition
  update leagues
  set
    status = case
      -- PLANNED -> STARTED: when first match is finished or start_date passed
      when status = 'PLANNED' and (
        start_date <= now() or
        exists (select 1 from matches where league_id = new.league_id and status = 'FINISHED')
      ) then 'STARTED'

      -- STARTED -> FINISHED: when all matches are finished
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
$$ language plpgsql;

comment on function update_league_status_from_matches() is 'Automatically transition league status based on match results';

-- ============================================================================
-- 7. Create trigger for automatic status updates
-- ============================================================================

create trigger trigger_update_league_status_on_match
after insert or update on matches
for each row
execute function update_league_status_from_matches();

comment on trigger trigger_update_league_status_on_match on matches is 'Trigger league status transitions when matches are updated';

-- ============================================================================
-- 8. Function for cron job to transition PLANNED -> STARTED
-- ============================================================================

create or replace function transition_planned_leagues_to_started()
returns void as $$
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
$$ language plpgsql;

comment on function transition_planned_leagues_to_started() is 'Daily cron job: transitions PLANNED leagues to STARTED when start_date is reached';

-- ============================================================================
-- 9. Update RLS policies for public leagues
-- ============================================================================

-- Drop existing SELECT policy for leagues to recreate it
drop policy if exists "Users can view their own leagues" on leagues;

-- New SELECT policy: users can see their own leagues OR public leagues
create policy "Users can view own leagues and public leagues"
on leagues for select
using (
  auth.uid() = user_id  -- Own leagues
  or is_public = true   -- Public leagues
);

comment on policy "Users can view own leagues and public leagues" on leagues is 'Allow users to see their own leagues and any public leagues';

-- Ensure other policies remain unchanged (INSERT, UPDATE, DELETE still require ownership)
-- These policies should already exist from previous migrations:
-- - "Users can create their own leagues" on leagues for insert
-- - "Users can update their own leagues" on leagues for update
-- - "Users can delete their own leagues" on leagues for delete

-- ============================================================================
-- 10. Update RLS policies for related tables (teams, matches, standings)
-- ============================================================================

-- Teams: allow SELECT for public leagues
drop policy if exists "Users can view teams in their own leagues" on teams;

create policy "Users can view teams in own or public leagues"
on teams for select
using (
  exists (
    select 1 from leagues
    where leagues.id = teams.league_id
    and (leagues.user_id = auth.uid() or leagues.is_public = true)
  )
);

-- Matches: allow SELECT for public leagues
drop policy if exists "Users can view matches in their own leagues" on matches;

create policy "Users can view matches in own or public leagues"
on matches for select
using (
  exists (
    select 1 from leagues
    where leagues.id = matches.league_id
    and (leagues.user_id = auth.uid() or leagues.is_public = true)
  )
);

-- League standings view: allow SELECT for public leagues
-- Note: RLS policies on views inherit from base tables, so this should work automatically
-- If needed, we can create a separate policy on the league_standings view

-- ============================================================================
-- Migration completed successfully
-- ============================================================================
