-- migration: 20261215130000_email_outbox_retention.sql
-- purpose: S125 payload retention for email_outbox. The S104 outbox wipes a payload only when a row reaches
--          sent or dead; a pending or failed row kept it, and an invitation payload holds the raw invitation
--          token (S60 review). purge_email_outbox_payloads wipes the payload of every row older than 30 days
--          (created_at) and moves the pending or failed ones to dead (retention_expired), in one statement.
--          pg_cron runs it daily at 00:35 UTC (the S104 retention job runs at 00:20).
-- spec: specification/2026-12-15_1000-email-outbox-payload-retention.md (S125)
-- grants: execute revoked from public, anon, authenticated and service_role. Only the owner (postgres, the
--         role that runs pg_cron) may call it. No API role reaches the function.
-- backtrack: the timestamp column (created_at) and the sending rule are recorded in the S125 spec.

-- 1. the job runner. pg_cron is already a dependency of the baseline (20260101000300) and of S104.
create extension if not exists pg_cron;

-- 2. the purge. The default is the one named retention period of the outbox payloads (30 days, docs/smtp-setup.md).
create or replace function public.purge_email_outbox_payloads(p_older_than interval default '30 days')
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_touched integer;
begin
  if p_older_than is null or p_older_than <= interval '0' then
    raise exception 'retention_interval_invalid' using errcode = '22023';
  end if;

  -- One statement, so a row is never half done. The filter is the idempotency rule: a row already purged
  -- has an empty payload and is not pending or failed any more, so a second run matches nothing.
  --   pending or failed: the payload goes to the empty object (the value complete_email uses), the row
  --     becomes dead with retention_expired, so claim_email_batch never returns it.
  --   sending: only the payload goes. The worker already holds the payload of a claimed row; a stale
  --     sending row that is reclaimed later gets an empty payload and the worker refuses it as an invalid
  --     payload (a permanent failure, nothing is sent).
  --   sent or dead: only the payload goes (complete_email already wiped it, so this is a no-op for them).
  update public.email_outbox o
     set payload = '{}'::jsonb,
         status = case when o.status in ('pending', 'failed') then 'dead' else o.status end,
         last_error = case when o.status in ('pending', 'failed') then 'retention_expired' else o.last_error end
   where o.created_at < now() - p_older_than
     and (o.status in ('pending', 'failed') or o.payload <> '{}'::jsonb);
  get diagnostics v_touched = row_count;
  return v_touched;
end;
$$;

comment on function public.purge_email_outbox_payloads(interval) is
  'S125: wipes email_outbox.payload of rows older than the interval (created_at) and moves pending or failed rows to dead (retention_expired). Returns the rows touched. Idempotent. Cron only (postgres).';

-- 3. grants: the cron owner only.
revoke all on function public.purge_email_outbox_payloads(interval) from public, anon, authenticated, service_role;

-- 4. cron: daily at 00:35 UTC. cron.schedule upserts by name, so re-running is safe.
select cron.schedule('email-outbox-payload-purge', '35 0 * * *', $$ select public.purge_email_outbox_payloads(); $$);
