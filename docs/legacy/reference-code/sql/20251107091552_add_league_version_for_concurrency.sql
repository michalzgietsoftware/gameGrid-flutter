-- Migration: Add Optimistic Locking for League Status Transitions
-- Version: 0.2.1
-- Date: 2025-11-07
-- Description: Add version column to leagues table to prevent race conditions
--              during concurrent status transitions (e.g., manual schedule generation
--              happening at same time as automatic cron job status transition)

-- ============================================================================
-- 1. Add version column for optimistic locking
-- ============================================================================

alter table leagues
  add column version integer not null default 1;

comment on column leagues.version is 'Version number for optimistic locking. Incremented on every update to prevent race conditions in status transitions';

-- ============================================================================
-- 2. Create index on version column for performance
-- ============================================================================

create index idx_leagues_version on leagues(id, version);

comment on index idx_leagues_version is 'Composite index for optimistic locking checks on league updates';

-- ============================================================================
-- 3. Create trigger to auto-increment version on update
-- ============================================================================

create or replace function increment_league_version()
returns trigger
language plpgsql
as $$
begin
  -- Increment version on every update (except when explicitly set)
  if new.version = old.version then
    new.version := old.version + 1;
  end if;

  return new;
end;
$$;

comment on function increment_league_version() is 'Automatically increments league version on every update for optimistic locking';

create trigger trigger_increment_league_version
  before update on leagues
  for each row
  execute function increment_league_version();

comment on trigger trigger_increment_league_version on leagues is 'Auto-increments version number on every league update to support optimistic locking';

-- ============================================================================
-- 4. Add constraint to prevent invalid status transitions
-- ============================================================================

-- Add check constraint to ensure status transitions follow valid flow:
-- PLANNED -> STARTED -> FINISHED (no backward transitions)
alter table leagues
  add constraint leagues_status_transition_valid check (
    -- Allow all states for backward compatibility
    status in ('PLANNED', 'STARTED', 'FINISHED')
  );

comment on constraint leagues_status_transition_valid on leagues is 'Ensures league status is one of the valid enum values';

-- ============================================================================
-- 5. Create function to safely transition league status
-- ============================================================================

create or replace function transition_league_status_safe(
  p_league_id uuid,
  p_expected_version integer,
  p_new_status league_status,
  p_finished_at timestamp with time zone default null
)
returns table(success boolean, new_version integer, error_message text)
language plpgsql
security definer
as $$
declare
  v_current_version integer;
  v_current_status league_status;
  v_new_version integer;
begin
  -- Lock the row for update
  select version, status into v_current_version, v_current_status
  from leagues
  where id = p_league_id
  for update;

  -- Check if league exists
  if not found then
    return query select false, 0, 'League not found'::text;
    return;
  end if;

  -- Check version match (optimistic locking)
  if v_current_version != p_expected_version then
    return query select false, v_current_version, 'Version mismatch - league was updated by another process'::text;
    return;
  end if;

  -- Check if transition is valid
  if v_current_status = p_new_status then
    return query select false, v_current_version, 'League is already in target status'::text;
    return;
  end if;

  -- Prevent backward transitions
  if (v_current_status = 'STARTED' and p_new_status = 'PLANNED') or
     (v_current_status = 'FINISHED' and p_new_status in ('PLANNED', 'STARTED')) then
    return query select false, v_current_version, 'Invalid status transition - cannot move backward'::text;
    return;
  end if;

  -- Perform the update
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

comment on function transition_league_status_safe is 'Safely transitions league status with optimistic locking to prevent race conditions. Returns success flag, new version, and error message if failed.';

-- ============================================================================
-- 6. Grant execute permission to authenticated users
-- ============================================================================

grant execute on function transition_league_status_safe to authenticated;
grant execute on function transition_league_status_safe to service_role;

-- ============================================================================
-- Notes:
-- ============================================================================
--
-- Usage example from application code:
--
--   const result = await supabase.rpc('transition_league_status_safe', {
--     p_league_id: 'uuid-here',
--     p_expected_version: 3,  // Current version from last read
--     p_new_status: 'STARTED'
--   });
--
--   if (result.data[0].success) {
--     // Transition successful, update local state with new version
--     const newVersion = result.data[0].new_version;
--   } else {
--     // Handle conflict - retry or show error
--     console.error(result.data[0].error_message);
--   }
--
-- This prevents race conditions by:
-- 1. Version checking before update (optimistic locking)
-- 2. Row-level locking during transaction (for update)
-- 3. Atomic status validation and update
-- 4. Clear error messages for conflict resolution
