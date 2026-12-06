-- Migration: Setup pg_cron for automatic league status transitions
-- Description: Schedules daily execution of transition_planned_leagues_to_started() function
-- Author: AI Assistant
-- Date: 2025-11-06

-- This migration sets up a cron job using pg_cron extension to automatically
-- transition leagues from PLANNED to STARTED status when their start_date is reached.
--
-- The job runs daily at 00:05 UTC (5 minutes past midnight) to handle timezone edge cases.
--
-- Note: pg_cron is available in Supabase Cloud but may require setup for local development.
-- For local development, you can manually call the function or use the Edge Function.

-- Enable pg_cron extension if not already enabled
create extension if not exists pg_cron;

-- Schedule the cron job to run daily at 00:05 UTC
-- We use 00:05 instead of 00:00 to avoid potential midnight edge cases
select cron.schedule(
  'transition-planned-leagues-to-started', -- job name
  '5 0 * * *',                              -- cron expression: At 00:05 UTC every day
  $$
  select transition_planned_leagues_to_started();
  $$
);

-- Verify the cron job was created
-- You can view scheduled jobs with: SELECT * FROM cron.job;

-- To manually trigger the transition (for testing):
-- SELECT transition_planned_leagues_to_started();

-- To unschedule the cron job (if needed):
-- SELECT cron.unschedule('transition-planned-leagues-to-started');
