-- email outbox (S104): grants and RLS, enqueue_email, claim_email_batch, complete_email (backoff, dead,
-- ignored), stale reclaim, per-recipient and global caps (defer, never drop), payload wipe, retention,
-- the cron jobs and the Vault-gated tick. Everything runs in one transaction and is rolled back.
--
-- Limit: `for update skip locked` cannot be shown inside one pgTAP session (a second session is needed).
-- What is tested here is the state machine that makes overlap impossible: a claim flips the row to
-- 'sending' in the same transaction, so a later claim never returns it. A two-session check was run by hand
-- against the local stack (see the S104 Backtrack in specification/2026-12-06_1350a-email-outbox-queue.md).
begin;
create extension if not exists pgtap with schema extensions;
select plan(84);

-- fixtures: two users (A asks for Polish, B has no preference)
insert into auth.users (id, email) values
  ('e1000000-0000-0000-0000-000000000001', 'eo-a@test.io'),
  ('e1000000-0000-0000-0000-000000000002', 'eo-b@test.io');
update public.profiles set preferred_locale = 'pl' where id = 'e1000000-0000-0000-0000-000000000001';

-- Parks every pending or failed row except one key, so that only that row is due for the next claim.
create or replace function pg_temp.only_due(keep text) returns void language sql as $$
  update public.email_outbox set next_attempt_at = 'infinity'::timestamptz
  where idempotency_key <> keep and status in ('pending', 'failed');
$$;

-- 1-8: schema and grants
select ok((select relrowsecurity from pg_class where oid = 'public.email_outbox'::regclass),
  'email_outbox: row level security is on');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'email_outbox'), 0,
  'email_outbox: no policy (no client access by design)');
select is((
  select count(*)::int
  from unnest(array['anon', 'authenticated']) as r(name),
       unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER']) as p(priv)
  where has_table_privilege(r.name, 'public.email_outbox', p.priv)
), 0, 'email_outbox: anon and authenticated hold no table privilege (not even TRUNCATE)');
select is((
  select count(*)::int
  from pg_proc p
  cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
  where p.oid in (
    'public.enqueue_email(text,uuid,text,jsonb,text)'::regprocedure,
    'public.claim_email_batch(integer)'::regprocedure,
    'public.complete_email(uuid,boolean,text,boolean)'::regprocedure,
    'public.email_outbox_retention()'::regprocedure,
    'public.email_worker_tick()'::regprocedure)
    and (a.grantee = 0 or a.grantee = 'anon'::regrole::oid or a.grantee = 'authenticated'::regrole::oid)
), 0, 'the five functions: no EXECUTE for PUBLIC, anon or authenticated');
select ok(
  has_function_privilege('service_role', 'public.enqueue_email(text,uuid,text,jsonb,text)', 'EXECUTE')
  and has_function_privilege('service_role', 'public.claim_email_batch(integer)', 'EXECUTE')
  and has_function_privilege('service_role', 'public.complete_email(uuid,boolean,text,boolean)', 'EXECUTE'),
  'service_role may execute enqueue_email, claim_email_batch and complete_email');
select ok(
  not has_function_privilege('service_role', 'public.email_outbox_retention()', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.email_worker_tick()', 'EXECUTE'),
  'service_role may not execute the cron helpers (revoked; cron runs as postgres)');
select ok(
  has_function_privilege('postgres', 'public.email_outbox_retention()', 'EXECUTE')
  and has_function_privilege('postgres', 'public.email_worker_tick()', 'EXECUTE'),
  'postgres (the cron owner) may execute the cron helpers');
select is((
  select count(*)::int from pg_proc p
  where p.oid in (
    'public.enqueue_email(text,uuid,text,jsonb,text)'::regprocedure,
    'public.claim_email_batch(integer)'::regprocedure,
    'public.complete_email(uuid,boolean,text,boolean)'::regprocedure,
    'public.email_outbox_retention()'::regprocedure,
    'public.email_worker_tick()'::regprocedure)
    and p.prosecdef and p.proconfig @> array['search_path=""']
), 5, 'the five functions are security definer with an empty search_path');
select ok(exists (
  select 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'profiles' and column_name = 'preferred_locale'),
  'profiles.preferred_locale exists');
select is((select count(*)::int from cron.job
  where (jobname = 'email-worker-tick' and schedule = '* * * * *')
     or (jobname = 'email-outbox-retention' and schedule = '20 0 * * *')), 2,
  'cron: the worker ticks every minute and retention runs daily');

-- 9-12: roles cannot call or read
set local role anon;
select throws_ok(
  $$select public.enqueue_email('league_invitation', null, 'x@test.io', '{}'::jsonb, 'anon-try')$$,
  '42501', null, 'anon cannot execute enqueue_email');
select throws_ok($$select * from public.claim_email_batch(1)$$, '42501', null, 'anon cannot execute claim_email_batch');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"e1000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select count(*) from public.email_outbox$$, '42501', null, 'authenticated cannot read email_outbox');
select throws_ok($$select public.complete_email(gen_random_uuid(), true, null, false)$$, '42501', null, 'authenticated cannot execute complete_email');
reset role;

-- 13-25: enqueue_email (as the service role, which is how the business RPCs call it)
set local role service_role;
select isnt(public.enqueue_email('league_invitation', 'e1000000-0000-0000-0000-000000000001', null,
  '{"leagueName":"Cup","role":"viewer","token":"tok-aaaaaaaaaaaaaaaaaa"}'::jsonb, 'k-a-1'), null::uuid,
  'service_role: enqueue_email returns the id of a new row');
reset role;
select is((select locale from public.email_outbox where idempotency_key = 'k-a-1'), 'pl',
  'locale comes from profiles.preferred_locale');
select is((select to_email from public.email_outbox where idempotency_key = 'k-a-1'), 'eo-a@test.io',
  'the recipient address is resolved from auth.users');
select isnt(public.enqueue_email('league_invitation', 'e1000000-0000-0000-0000-000000000002', null,
  '{"leagueName":"Cup","role":"viewer","token":"tok-bbbbbbbbbbbbbbbbbb"}'::jsonb, 'k-b-1'), null::uuid,
  'a second recipient is queued');
select is((select locale from public.email_outbox where idempotency_key = 'k-b-1'), 'en',
  'no preference means en');
select is(public.enqueue_email('league_invitation', 'e1000000-0000-0000-0000-000000000001', null,
  '{"leagueName":"Cup","role":"viewer","token":"tok-aaaaaaaaaaaaaaaaaa"}'::jsonb, 'k-a-1'), null::uuid,
  'the same idempotency key again returns null');
select is((select count(*)::int from public.email_outbox where idempotency_key = 'k-a-1'), 1,
  'a duplicate key gives exactly one row');
select isnt(public.enqueue_email('league_invitation', 'e1000000-0000-0000-0000-000000000001', 'other@test.io',
  '{"leagueName":"Cup","role":"viewer","token":"tok-cccccccccccccccccc"}'::jsonb, 'k-a-2'), null::uuid,
  'an explicit address is queued');
select is((select to_email from public.email_outbox where idempotency_key = 'k-a-2'), 'other@test.io',
  'an explicit address wins over the user address');
select throws_ok(
  $$select public.enqueue_email('league_invitation', null, null, '{}'::jsonb, 'k-no-recipient')$$,
  '22023', null, 'enqueue_email without any recipient is refused');
select throws_ok(
  $$select public.enqueue_email('league_invitation', null, 'x@test.io', '{}'::jsonb, '  ')$$,
  '22023', null, 'a blank idempotency key is refused');
select throws_ok(
  $$select public.enqueue_email('league_invitation', null, 'x@test.io', '[]'::jsonb, 'k-array')$$,
  '22023', null, 'a payload that is not an object is refused');
select throws_ok(
  $$select public.enqueue_email('not_a_template', null, 'x@test.io', '{}'::jsonb, 'k-template')$$,
  '23514', null, 'an unknown template is refused by the check constraint');
select throws_ok(
  $$select public.enqueue_email('league_invitation', null, 'x@test.io', jsonb_build_object('x', repeat('a', 9000)), 'k-big')$$,
  '23514', null, 'a payload over 8 KB is refused');
-- address validation (S104): the address reaches RCPT TO and the To header, so CR/LF, '>', spaces, a missing
-- '@' and more than 254 characters are refused (22023); a normal and a +tag address are accepted
select throws_ok(
  $$select public.enqueue_email('league_invitation', null, E'victim@test.io\r\nBcc: spy@test.io', '{}'::jsonb, 'k-addr-crlf')$$,
  '22023', null, 'enqueue_email refuses an address with CRLF');
select throws_ok(
  $$select public.enqueue_email('league_invitation', null, 'victim@test.io>,<spy@test.io', '{}'::jsonb, 'k-addr-gt')$$,
  '22023', null, 'enqueue_email refuses an address with ">"');
select throws_ok(
  $$select public.enqueue_email('league_invitation', null, 'victim @test.io', '{}'::jsonb, 'k-addr-space')$$,
  '22023', null, 'enqueue_email refuses an address with a space');
select throws_ok(
  $$select public.enqueue_email('league_invitation', null, 'victim.test.io', '{}'::jsonb, 'k-addr-no-at')$$,
  '22023', null, 'enqueue_email refuses an address without "@"');
select throws_ok(
  $$select public.enqueue_email('league_invitation', null, repeat('a', 250) || '@test.io', '{}'::jsonb, 'k-addr-long')$$,
  '22023', null, 'enqueue_email refuses an address over 254 characters');
select isnt(public.enqueue_email('league_invitation', null, 'plain@test.io', '{}'::jsonb, 'k-addr-ok'), null::uuid,
  'enqueue_email accepts a normal address');
select isnt(public.enqueue_email('league_invitation', null, 'plain+league@test.io', '{}'::jsonb, 'k-addr-tag'), null::uuid,
  'enqueue_email accepts a +tag address');
-- these two rows are only for the address checks: park them so the claim counts below stay exact
update public.email_outbox set next_attempt_at = 'infinity'::timestamptz
  where idempotency_key in ('k-addr-ok', 'k-addr-tag');

select throws_ok(
  $$update public.profiles set preferred_locale = 'de' where id = 'e1000000-0000-0000-0000-000000000002'$$,
  '23514', null, 'profiles.preferred_locale accepts only en and pl');

-- 26: a rolled back enqueue leaves no row
savepoint s_rollback;
do $$ begin perform public.enqueue_email('league_invitation', null, 'rolled@test.io', '{}'::jsonb, 'k-rolled-back'); end $$;
rollback to savepoint s_rollback;
select is((select count(*)::int from public.email_outbox where idempotency_key = 'k-rolled-back'), 0,
  'an enqueue inside a rolled back transaction leaves no row');

-- 27-32: claim returns disjoint batches; claimed rows are sending with one attempt
create temp table claimed_1 on commit drop as select * from public.claim_email_batch(30);
select is((select count(*)::int from claimed_1), 3, 'the first claim returns the three due rows');
select is((select count(*)::int from public.claim_email_batch(30)), 0,
  'a second claim returns none of them (they are sending)');
select is((select count(*)::int from public.email_outbox where status = 'sending'
  and idempotency_key in ('k-a-1', 'k-b-1', 'k-a-2')), 3, 'claimed rows are sending');
select is((select bool_and(attempts = 1) from public.email_outbox where idempotency_key in ('k-a-1', 'k-b-1', 'k-a-2')),
  true, 'a claim counts one attempt');
select is((select count(*)::int from claimed_1 where email_locale = 'pl'), 2,
  'the claim carries the locale of the row (both rows of user A are pl)');
select is((select count(*)::int from claimed_1 where email_to = 'eo-a@test.io' and email_template = 'league_invitation'), 1,
  'the claim carries the recipient and the template');

-- 33-35: sent wipes the payload
select is(public.complete_email((select email_id from claimed_1 where email_to = 'eo-a@test.io'), true, null, false),
  'sent', 'complete_email(ok) returns sent');
select is((select jsonb_build_object('status', status, 'payload', payload, 'sent', sent_at is not null, 'err', last_error)
  from public.email_outbox where idempotency_key = 'k-a-1'),
  '{"status":"sent","payload":{},"sent":true,"err":null}'::jsonb, 'a sent row has its payload wiped');
select is(public.complete_email((select email_id from claimed_1 where email_to = 'eo-a@test.io'), true, null, false),
  'ignored', 'completing a row that is not sending is ignored');

-- 36-38: a transient failure goes to failed with the first backoff, payload kept
select is(public.complete_email((select email_id from claimed_1 where email_to = 'eo-b@test.io'), false,
  'smtp_connection_closed', false), 'failed', 'a transient failure returns failed');
select is((select next_attempt_at - now() from public.email_outbox where idempotency_key = 'k-b-1'), interval '1 minute',
  'the first retry waits one minute');
select is((select payload from public.email_outbox where idempotency_key = 'k-b-1'),
  '{"leagueName":"Cup","role":"viewer","token":"tok-bbbbbbbbbbbbbbbbbb"}'::jsonb,
  'a failed row keeps its payload for the retry');

-- 39-40: the backoff ladder 5 min, 30 min, 2 h, 12 h, then dead at the sixth failed attempt
create temp table ladder (step int, st text, due interval, attempts smallint) on commit drop;
do $$
declare
  i int;
  r record;
  st text;
begin
  for i in 2..6 loop
    perform pg_temp.only_due('k-b-1');
    update public.email_outbox set next_attempt_at = now() - interval '1 second' where idempotency_key = 'k-b-1';
    select * into r from public.claim_email_batch(30) where email_to = 'eo-b@test.io';
    st := public.complete_email(r.email_id, false, 'smtp_connection_closed', false);
    insert into ladder
      select i, st,
        case when st = 'failed' then (select next_attempt_at - now() from public.email_outbox where idempotency_key = 'k-b-1') end,
        r.email_attempts;
  end loop;
end $$;
select is((select string_agg(st || ':' || coalesce(extract(epoch from due)::int::text, '-'), ' ' order by step) from ladder),
  'failed:300 failed:1800 failed:7200 failed:43200 dead:-',
  'backoff is 5 min, 30 min, 2 h, 12 h, then dead at the sixth failed attempt');
select is((select status || ':' || attempts::text || ':' || coalesce(last_error, '')
  from public.email_outbox where idempotency_key = 'k-b-1'),
  'dead:6:smtp_connection_closed', 'the dead row keeps its attempt count and the error code');
select is((select payload from public.email_outbox where idempotency_key = 'k-b-1'), '{}'::jsonb,
  'a dead row has its payload wiped');

-- 43-45: a permanent rejection is dead at once
do $$ begin perform pg_temp.only_due('k-a-2'); end $$;
select is(public.complete_email((select email_id from claimed_1 where email_to = 'other@test.io'), false,
  'smtp_rcpt_rejected', true), 'dead', 'a permanent rejection is dead at once');
select is((select status || ':' || coalesce(last_error, '') from public.email_outbox where idempotency_key = 'k-a-2'),
  'dead:smtp_rcpt_rejected', 'the permanently rejected row records the code');
select is((select payload from public.email_outbox where idempotency_key = 'k-a-2'), '{}'::jsonb,
  'a permanently rejected row has its payload wiped');

-- 46-49: stale sending rows are reclaimed after 10 minutes; a stale row out of attempts is dead
do $$ begin perform pg_temp.only_due('k-stale'); end $$;
do $$ begin perform public.enqueue_email('league_invitation', 'e1000000-0000-0000-0000-000000000002', null,
  '{"leagueName":"Cup","role":"viewer","token":"tok-stale-aaaaaaaaaaaa"}'::jsonb, 'k-stale'); end $$;
select is((select count(*)::int from public.claim_email_batch(30)), 1, 'stale: the new row is claimed');
select is((select count(*)::int from public.claim_email_batch(30)), 0, 'stale: a fresh sending row is not reclaimed');
update public.email_outbox set locked_at = now() - interval '11 minutes' where idempotency_key = 'k-stale';
select is((select email_attempts from public.claim_email_batch(30) where email_to = 'eo-b@test.io'), 2::smallint,
  'stale: a sending row older than 10 minutes is reclaimed with the next attempt');
update public.email_outbox set attempts = 6, locked_at = now() - interval '11 minutes' where idempotency_key = 'k-stale';
select is((select count(*)::int from public.claim_email_batch(30)), 0,
  'stale: a sending row with no attempts left is not claimed again');
select is((select status || ':' || coalesce(last_error, '') from public.email_outbox where idempotency_key = 'k-stale'),
  'dead:stale_sending', 'stale: that row is dead with the stale_sending code');

-- stale sending row of a recipient at the cap: deferred to the next hour, back to failed, no attempt spent
insert into public.email_outbox (idempotency_key, template, locale, to_email, status, sent_at)
  select 'stale-cap-sent-' || g, 'league_invitation', 'en', 'stalecap@test.io', 'sent', now() - interval '5 minutes'
  from generate_series(1, 10) g;
insert into public.email_outbox (idempotency_key, template, locale, to_email, status, attempts, locked_at)
  values ('k-stale-cap', 'league_invitation', 'en', 'stalecap@test.io', 'sending', 1, now() - interval '11 minutes');
select is((select count(*)::int from public.claim_email_batch(30) where email_to = 'stalecap@test.io'), 0,
  'stale cap: a stale sending row of a recipient at the cap is not claimed');
select is((select status from public.email_outbox where idempotency_key = 'k-stale-cap'), 'failed',
  'stale cap: the deferred row goes back to failed (it is no longer sending)');
select is((select attempts from public.email_outbox where idempotency_key = 'k-stale-cap'), 1::smallint,
  'stale cap: no attempt is spent on the deferral');
select is((select locked_at from public.email_outbox where idempotency_key = 'k-stale-cap'), null::timestamptz,
  'stale cap: the lock is released');
select is((select next_attempt_at from public.email_outbox where idempotency_key = 'k-stale-cap'),
  date_trunc('hour', now()) + interval '1 hour', 'stale cap: next_attempt_at moves to the next full hour');

-- 50-53: per-recipient cap, 10 sent in the last hour; the rest is deferred, not dropped
insert into public.email_outbox (idempotency_key, template, locale, to_email, status, sent_at)
  select 'cap-sent-' || g, 'league_invitation', 'en', 'cap@test.io', 'sent', now() - interval '10 minutes'
  from generate_series(1, 10) g;
do $$ begin perform pg_temp.only_due('k-cap-1'); end $$;
do $$ begin perform public.enqueue_email('league_invitation', null, 'cap@test.io', '{}'::jsonb, 'k-cap-1'); end $$;
select is((select count(*)::int from public.claim_email_batch(30) where email_to = 'cap@test.io'), 0,
  'cap: a recipient with 10 sent rows in the last hour gets nothing claimed');
select is((select next_attempt_at from public.email_outbox where idempotency_key = 'k-cap-1'),
  date_trunc('hour', now()) + interval '1 hour', 'cap: the row moves to the next full hour');
select is((select status from public.email_outbox where idempotency_key = 'k-cap-1'), 'pending',
  'cap: a deferred row stays pending');

insert into public.email_outbox (idempotency_key, template, locale, to_email, status, sent_at)
  select 'old-sent-' || g, 'league_invitation', 'en', 'old@test.io', 'sent', now() - interval '2 hours'
  from generate_series(1, 10) g;
do $$ begin perform pg_temp.only_due('k-old-1'); end $$;
do $$ begin perform public.enqueue_email('league_invitation', null, 'old@test.io', '{}'::jsonb, 'k-old-1'); end $$;
select is((select count(*)::int from public.claim_email_batch(30) where email_to = 'old@test.io'), 1,
  'cap: sent rows older than an hour do not count');

-- 54-55: within one batch the cap also holds (12 due rows, 10 claimed, 2 deferred)
do $$
declare i int;
begin
  perform pg_temp.only_due('none');
  for i in 1..12 loop
    perform public.enqueue_email('league_invitation', null, 'batch@test.io', '{}'::jsonb,
      'k-batch-' || lpad(i::text, 2, '0'));
  end loop;
end $$;
select is((select count(*)::int from public.claim_email_batch(30) where email_to = 'batch@test.io'), 10,
  'cap: at most 10 rows for one recipient in one batch');
select is((select count(*)::int from public.email_outbox where to_email = 'batch@test.io' and status = 'pending'
  and next_attempt_at = date_trunc('hour', now()) + interval '1 hour'), 2,
  'cap: the two extra rows are deferred to the next hour, not dropped');

-- 56-57: the global cap per run is 30; the rest stays due for the next run
do $$
declare i int;
begin
  perform pg_temp.only_due('none');
  for i in 1..35 loop
    perform public.enqueue_email('league_invitation', null, 'glob' || i || '@test.io', '{}'::jsonb,
      'k-glob-' || lpad(i::text, 2, '0'));
  end loop;
end $$;
select is((select count(*)::int from public.claim_email_batch(100)), 30, 'global cap: one run claims at most 30 rows');
select is((select count(*)::int from public.email_outbox where idempotency_key like 'k-glob-%'
  and status = 'pending' and next_attempt_at <= now()), 5, 'global cap: the other five stay due, nothing is dropped');

-- 58-60: retention deletes sent rows older than 30 days and dead rows older than 90 days
insert into public.email_outbox (idempotency_key, template, locale, to_email, status, sent_at, created_at) values
  ('r-sent-old', 'league_invitation', 'en', 'ret@test.io', 'sent', now() - interval '31 days', now() - interval '31 days'),
  ('r-sent-new', 'league_invitation', 'en', 'ret@test.io', 'sent', now() - interval '29 days', now() - interval '29 days'),
  ('r-dead-old', 'league_invitation', 'en', 'ret@test.io', 'dead', null, now() - interval '91 days'),
  ('r-dead-new', 'league_invitation', 'en', 'ret@test.io', 'dead', null, now() - interval '10 days');
select is(public.email_outbox_retention(), 2, 'retention deletes exactly the two old rows');
select is((select count(*)::int from public.email_outbox where idempotency_key in ('r-sent-old', 'r-dead-old')), 0,
  'retention: the old sent and dead rows are gone');
select is((select count(*)::int from public.email_outbox where idempotency_key in ('r-sent-new', 'r-dead-new')), 2,
  'retention: the newer sent and dead rows stay');

-- 61-63: the tick needs both Vault secrets (local seed provides them); without them it does nothing
select isnt(public.email_worker_tick(), null::bigint, 'tick: with the Vault secrets it queues a request');
delete from vault.secrets where name in ('email_worker_url', 'email_worker_secret');
select is(public.email_worker_tick(), null::bigint, 'tick: without the Vault secrets it does nothing (fail closed)');
select is((select count(*)::int from vault.decrypted_secrets where name in ('email_worker_url', 'email_worker_secret')), 0,
  'tick: the test removed the secrets (rolled back at the end)');

-- 64-68: the profile column default and the tables' structure
select is((select preferred_locale from public.profiles where id = 'e1000000-0000-0000-0000-000000000002'), null::text,
  'profiles.preferred_locale is null (app default) when not set');
select is((select column_default from information_schema.columns where table_schema = 'public'
  and table_name = 'email_outbox' and column_name = 'status'), '''pending''::text', 'email_outbox.status defaults to pending');
select is((select count(*)::int from information_schema.columns where table_schema = 'public'
  and table_name = 'email_outbox' and column_name in ('payload', 'to_email', 'idempotency_key', 'last_error')), 4,
  'email_outbox has the payload, recipient, key and error columns');
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and tablename = 'email_outbox'
  and indexdef like '%(status, next_attempt_at)%'), 'email_outbox has the (status, next_attempt_at) index');
select is((select count(*)::int from pg_constraint where conrelid = 'public.email_outbox'::regclass
  and contype = 'u' and pg_get_constraintdef(oid) like '%idempotency_key%'), 1,
  'email_outbox.idempotency_key is unique');

select * from finish();
rollback;
