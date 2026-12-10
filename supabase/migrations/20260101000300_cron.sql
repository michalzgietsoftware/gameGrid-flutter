-- migration: 20260101000300_cron.sql
-- purpose: daily PLANNED -> STARTED transition via pg_cron (00:05 UTC; 00:05 avoids midnight edge cases).
-- cron.schedule upserts by job name, so re-running is safe.
-- manual run: select public.transition_planned_leagues_to_started();
-- unschedule: select cron.unschedule('transition-planned-leagues-to-started');

create extension if not exists pg_cron;

select cron.schedule(
  'transition-planned-leagues-to-started',
  '5 0 * * *',
  $$ select public.transition_planned_leagues_to_started(); $$
);
