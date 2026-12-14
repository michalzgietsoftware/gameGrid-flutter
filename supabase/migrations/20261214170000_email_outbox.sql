-- migration: 20261214170000_email_outbox.sql
-- purpose: S104 transactional email outbox. Business writes call enqueue_email in the same transaction;
--          the Edge Function email-worker claims rows (claim_email_batch), sends them and reports back
--          (complete_email). pg_cron ticks the worker every minute through pg_net; retention runs daily.
-- spec: specification/2026-12-06_1350a-email-outbox-queue.md (S104)
-- decisions: docs/decisions/0009 (provider open: the worker sends through an EmailTransport),
--            docs/decisions/0018 (product name SMYLE-volley in the email texts, not in SQL).
-- grants: the API roles (anon, authenticated) and service_role hold NO privilege on email_outbox.
--         Functions: execute revoked from public, anon, authenticated. enqueue_email, claim_email_batch and
--         complete_email are granted to service_role only. The cron helpers (email_outbox_retention and
--         email_worker_tick) are revoked from service_role too: cron runs as postgres (the owner).
--         Secrets are not in this file: the worker URL and the shared secret are Vault secrets
--         (email_worker_url, email_worker_secret), set per environment (docs/smtp-setup.md).

create extension if not exists pg_net;
create extension if not exists supabase_vault;

-- 1. Locale of the email text (null = app default, English). Written by the app on language change.
alter table public.profiles
  add column preferred_locale text null
  constraint profiles_preferred_locale_check check (preferred_locale in ('en', 'pl'));

-- 2. The outbox.
create table public.email_outbox (
  id uuid primary key default gen_random_uuid(),
  idempotency_key text not null unique,
  template text not null check (template in (
    'league_invitation',
    'referee_assignment_requested',
    'referee_assignment_cancelled',
    'referee_assignment_declined',
    'team_link_requested',
    'result_awaiting_approval'
  )),
  locale text not null check (locale in ('en', 'pl')),
  to_user_id uuid null references auth.users (id) on delete set null,
  to_email text not null,
  payload jsonb not null default '{}'::jsonb check (pg_column_size(payload) <= 8192),
  status text not null default 'pending' check (status in ('pending', 'sending', 'sent', 'failed', 'dead')),
  attempts smallint not null default 0,
  next_attempt_at timestamptz not null default now(),
  locked_at timestamptz null,
  last_error text null check (last_error is null or char_length(last_error) <= 500),
  created_at timestamptz not null default now(),
  sent_at timestamptz null
);

create index email_outbox_status_next_attempt_idx on public.email_outbox (status, next_attempt_at);

alter table public.email_outbox enable row level security;
-- No policy on purpose: only the security definer functions below (and the cron helpers) touch the table.

-- The API roles (anon, authenticated) get nothing on the table. The default privileges of postgres would grant
-- them arwdm, so revoke explicitly. service_role keeps its platform default (S120: service_role keeps
-- TRUNCATE on every relation); the worker reaches the table only through the RPCs below.
revoke all on table public.email_outbox from public, anon, authenticated;

-- 3. enqueue_email: called inside the business transaction. Safe to call twice (idempotency key).
create or replace function public.enqueue_email(
  p_template text,
  p_to_user_id uuid,
  p_to_email text,
  p_payload jsonb,
  p_idempotency_key text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text;
  v_locale text := 'en';
  v_pref text;
  v_id uuid;
begin
  if p_idempotency_key is null or btrim(p_idempotency_key) = '' then
    raise exception 'email_idempotency_key_required' using errcode = '22023';
  end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' then
    raise exception 'email_payload_must_be_object' using errcode = '22023';
  end if;

  if p_to_user_id is not null then
    select u.email::text into v_email from auth.users u where u.id = p_to_user_id;
    select p.preferred_locale into v_pref from public.profiles p where p.id = p_to_user_id;
    if v_pref is not null then
      v_locale := v_pref;
    end if;
  end if;

  -- An explicit address wins; otherwise the address of the user.
  v_email := coalesce(nullif(btrim(p_to_email), ''), v_email);
  if v_email is null then
    raise exception 'email_recipient_required' using errcode = '22023';
  end if;
  -- The address reaches an SMTP command and a header, so no CR, LF, space, '<', '>', quote, comma or
  -- semicolon, one '@', at most 254 characters. The worker checks the same rule (email_transport.ts).
  if char_length(v_email) > 254
     or v_email !~ '^[^[:space:]<>",;]+@[^[:space:]<>",;]+$' then
    raise exception 'email_recipient_invalid' using errcode = '22023';
  end if;

  insert into public.email_outbox (idempotency_key, template, locale, to_user_id, to_email, payload)
  values (p_idempotency_key, p_template, v_locale, p_to_user_id, v_email, p_payload)
  on conflict (idempotency_key) do nothing
  returning id into v_id;

  -- null when the key was already queued.
  return v_id;
end;
$$;

-- 4. claim_email_batch: the worker's only way to take rows. Rows are marked 'sending' in this
--    transaction, so two workers never get the same row (for update skip locked, and the status flip).
--    Global cap per run: the constant below (app_config_int does not exist yet, S91; default 30).
--    Per recipient: 10 sent in the last hour; the rest are deferred to the next full hour, never dropped.
create or replace function public.claim_email_batch(p_limit int default 30)
returns table (
  email_id uuid,
  email_template text,
  email_locale text,
  email_to text,
  email_payload jsonb,
  email_attempts smallint
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_cap constant int := 30;
  v_per_recipient constant int := 10;
  v_limit int := least(greatest(coalesce(p_limit, v_cap), 1), v_cap);
  v_now timestamptz := now();
  v_claimed int := 0;
  v_sent_recent int;
  v_in_batch int;
  v_seen text[] := array[]::text[];
  r record;
begin
  for r in
    select o.id, o.template, o.locale, o.to_email, o.payload, o.attempts, o.status
    from public.email_outbox o
    where (o.status in ('pending', 'failed') and o.next_attempt_at <= v_now)
       or (o.status = 'sending' and o.locked_at < v_now - interval '10 minutes')
    order by o.next_attempt_at, o.created_at
    limit 500
    for update skip locked
  loop
    exit when v_claimed >= v_limit;

    -- A stale 'sending' row that already used its last attempt is dead, not sent again.
    if r.status = 'sending' and r.attempts >= 6 then
      update public.email_outbox o
         set status = 'dead', locked_at = null, payload = '{}'::jsonb, last_error = 'stale_sending'
       where o.id = r.id;
      continue;
    end if;

    select count(*) into v_sent_recent
      from public.email_outbox o
     where o.to_email = r.to_email
       and o.status = 'sent'
       and o.sent_at > v_now - interval '1 hour';

    select count(*) into v_in_batch
      from unnest(v_seen) s
     where s = r.to_email;

    if v_sent_recent + v_in_batch >= v_per_recipient then
      -- Deferred, not dropped. A stale 'sending' row goes back to 'failed' (its last claim already counted
      -- the attempt, so none is spent now) and waits for the next hour like any other row.
      update public.email_outbox o
         set next_attempt_at = date_trunc('hour', v_now) + interval '1 hour',
             status = case when o.status = 'sending' then 'failed' else o.status end,
             locked_at = null
       where o.id = r.id;
      continue;
    end if;

    update public.email_outbox o
       set status = 'sending', locked_at = v_now, attempts = o.attempts + 1
     where o.id = r.id;

    v_seen := v_seen || r.to_email;
    v_claimed := v_claimed + 1;

    email_id := r.id;
    email_template := r.template;
    email_locale := r.locale;
    email_to := r.to_email;
    email_payload := r.payload;
    email_attempts := (r.attempts + 1)::smallint;
    return next;
  end loop;
end;
$$;

-- 5. complete_email: the worker reports the send result. Returns the new status, or 'ignored' when the row
--    is not in 'sending' (already completed, or reclaimed by another run).
--    Backoff after failure n: 1 min, 5 min, 30 min, 2 h, 12 h. The sixth failed attempt is dead, and so is a
--    permanent rejection (p_permanent). Payload is wiped on sent and on dead (it may hold tokens).
create or replace function public.complete_email(
  p_id uuid,
  p_ok boolean,
  p_error text default null,
  p_permanent boolean default false
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.email_outbox%rowtype;
  v_err text := nullif(left(coalesce(p_error, ''), 500), '');
  v_delay interval;
begin
  select * into v_row from public.email_outbox o where o.id = p_id for update;
  if not found or v_row.status <> 'sending' then
    return 'ignored';
  end if;

  if p_ok then
    update public.email_outbox o
       set status = 'sent', sent_at = now(), locked_at = null, last_error = null, payload = '{}'::jsonb
     where o.id = p_id;
    return 'sent';
  end if;

  if p_permanent or v_row.attempts >= 6 then
    update public.email_outbox o
       set status = 'dead', locked_at = null, last_error = v_err, payload = '{}'::jsonb
     where o.id = p_id;
    return 'dead';
  end if;

  v_delay := case v_row.attempts
    when 1 then interval '1 minute'
    when 2 then interval '5 minutes'
    when 3 then interval '30 minutes'
    when 4 then interval '2 hours'
    else interval '12 hours'
  end;

  update public.email_outbox o
     set status = 'failed', locked_at = null, last_error = v_err, next_attempt_at = now() + v_delay
   where o.id = p_id;
  return 'failed';
end;
$$;

-- 6. Retention: sent rows after 30 days, dead rows after 90 days (created_at, dead has no timestamp of its own).
create or replace function public.email_outbox_retention()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_deleted integer;
begin
  delete from public.email_outbox o
   where (o.status = 'sent' and o.sent_at < now() - interval '30 days')
      or (o.status = 'dead' and o.created_at < now() - interval '90 days');
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$$;

-- 7. Tick: called by pg_cron every minute. Reads the worker URL and the shared secret from Vault; without
--    both it does nothing (fail closed). The secret travels only in the request header.
create or replace function public.email_worker_tick()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url text;
  v_secret text;
  v_request bigint;
begin
  select s.decrypted_secret into v_url from vault.decrypted_secrets s where s.name = 'email_worker_url';
  select s.decrypted_secret into v_secret from vault.decrypted_secrets s where s.name = 'email_worker_secret';

  if coalesce(v_url, '') = '' or coalesce(v_secret, '') = '' then
    raise notice 'email worker not configured: Vault secrets email_worker_url and email_worker_secret are missing';
    return null;
  end if;

  select net.http_post(
    url := v_url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-email-worker-secret', v_secret),
    body := '{}'::jsonb,
    timeout_milliseconds := 15000
  ) into v_request;
  return v_request;
end;
$$;

-- 8. Grants on functions: nothing for public, anon or authenticated.
revoke all on function public.enqueue_email(text, uuid, text, jsonb, text) from public, anon, authenticated;
revoke all on function public.claim_email_batch(int) from public, anon, authenticated;
revoke all on function public.complete_email(uuid, boolean, text, boolean) from public, anon, authenticated;
revoke all on function public.email_outbox_retention() from public, anon, authenticated;
revoke all on function public.email_worker_tick() from public, anon, authenticated;

-- The cron helpers run as postgres (the owner), so service_role does not need them.
revoke all on function public.email_outbox_retention() from service_role;
revoke all on function public.email_worker_tick() from service_role;

grant execute on function public.enqueue_email(text, uuid, text, jsonb, text) to service_role;
grant execute on function public.claim_email_batch(int) to service_role;
grant execute on function public.complete_email(uuid, boolean, text, boolean) to service_role;

-- 9. Cron: the worker every minute, retention daily at 00:20 UTC. cron.schedule upserts by name.
select cron.schedule('email-worker-tick', '* * * * *', $$ select public.email_worker_tick(); $$);
select cron.schedule('email-outbox-retention', '20 0 * * *', $$ select public.email_outbox_retention(); $$);
