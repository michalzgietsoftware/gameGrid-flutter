-- email outbox payload retention (S125): purge_email_outbox_payloads grants and catalogue, API roles refused,
-- the cron job, the two argument refusals, old rows of every status (payload wiped, pending and failed become
-- dead with retention_expired, sent, dead and sending keep their status), young rows untouched, the second run
-- touches nothing, and the worker claim never returns a purged row. Everything runs in one transaction and is
-- rolled back.
begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

-- 1-4: catalogue and grants (the cron owner only)
select ok(
  (select p.prosecdef and p.proconfig @> array['search_path=""'] from pg_proc p
    where p.oid = 'public.purge_email_outbox_payloads(interval)'::regprocedure),
  'the purge is security definer with an empty search_path');
select is((
  select count(*)::int
  from pg_proc p
  cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
  where p.oid = 'public.purge_email_outbox_payloads(interval)'::regprocedure
    and (a.grantee = 0 or a.grantee in ('anon'::regrole::oid, 'authenticated'::regrole::oid, 'service_role'::regrole::oid))
), 0, 'the purge: no EXECUTE for PUBLIC, anon, authenticated or service_role');
select ok(has_function_privilege('postgres', 'public.purge_email_outbox_payloads(interval)', 'EXECUTE'),
  'postgres (the cron owner) may execute the purge');
select is((select count(*)::int from cron.job
  where jobname = 'email-outbox-payload-purge' and schedule = '35 0 * * *' and command like '%purge_email_outbox_payloads%'), 1,
  'cron: the purge runs daily at 00:35 UTC');

-- 5-7: API roles cannot call it
set local role anon;
select throws_ok($$select public.purge_email_outbox_payloads()$$, '42501', null, 'anon cannot execute the purge');
reset role;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"e2000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.purge_email_outbox_payloads()$$, '42501', null, 'authenticated cannot execute the purge');
reset role;
set local role service_role;
select throws_ok($$select public.purge_email_outbox_payloads()$$, '42501', null, 'service_role cannot execute the purge');
reset role;

-- fixtures (as postgres): six old rows (31 days) and five young rows (29 days or 1 day), every status
insert into public.email_outbox (idempotency_key, template, locale, to_email, payload, status, attempts, locked_at, last_error, created_at, sent_at) values
  ('ret-old-pending',  'league_invitation', 'en', 'ret@test.io', '{"leagueName":"Old","role":"viewer","token":"tok-old-pending-aaaaaa"}', 'pending', 0, null, null, now() - interval '31 days', null),
  ('ret-old-failed',   'league_invitation', 'en', 'ret@test.io', '{"leagueName":"Old","role":"viewer","token":"tok-old-failed-bbbbbb"}',  'failed',  2, null, 'smtp_io_error', now() - interval '31 days', null),
  ('ret-old-sent',     'league_invitation', 'en', 'ret@test.io', '{"leagueName":"Old","role":"viewer","token":"tok-old-sent-cccccccc"}',   'sent',    1, null, null, now() - interval '31 days', now() - interval '31 days'),
  ('ret-old-dead',     'league_invitation', 'en', 'ret@test.io', '{"leagueName":"Old","role":"viewer","token":"tok-old-dead-dddddddd"}',   'dead',    6, null, 'smtp_connection_closed', now() - interval '31 days', null),
  ('ret-old-sending',  'league_invitation', 'en', 'ret@test.io', '{"leagueName":"Old","role":"viewer","token":"tok-old-sending-eeeeee"}',  'sending', 1, now() - interval '31 days', null, now() - interval '31 days', null),
  ('ret-old-sent-empty', 'league_invitation', 'en', 'ret@test.io', '{}', 'sent', 1, null, null, now() - interval '31 days', now() - interval '31 days'),
  ('ret-young-pending', 'league_invitation', 'en', 'ret@test.io', '{"leagueName":"Young","role":"viewer","token":"tok-young-pending-ffffff"}', 'pending', 0, null, null, now() - interval '29 days', null),
  ('ret-young-failed',  'league_invitation', 'en', 'ret@test.io', '{"leagueName":"Young","role":"viewer","token":"tok-young-failed-gggggg"}',  'failed',  1, null, 'smtp_io_error', now() - interval '29 days', null),
  ('ret-young-sent',    'league_invitation', 'en', 'ret@test.io', '{"leagueName":"Young","role":"viewer","token":"tok-young-sent-hhhhhhhh"}',   'sent',    1, null, null, now() - interval '29 days', now() - interval '29 days'),
  ('ret-young-dead',    'league_invitation', 'en', 'ret@test.io', '{"leagueName":"Young","role":"viewer","token":"tok-young-dead-iiiiiiii"}',   'dead',    6, null, 'smtp_connection_closed', now() - interval '1 day', null),
  ('ret-young-sending', 'league_invitation', 'en', 'ret@test.io', '{"leagueName":"Young","role":"viewer","token":"tok-young-sending-jjjjjj"}',  'sending', 1, now() - interval '1 day', null, now() - interval '1 day', null);

-- 8-9: bad arguments are refused before anything changes
select throws_ok($$select public.purge_email_outbox_payloads(null)$$, '22023', null, 'a null interval is refused');
select throws_ok($$select public.purge_email_outbox_payloads(interval '0')$$, '22023', null, 'a zero interval is refused');

-- snapshot of the young rows before the purge
create temp table ret_snap on commit drop as
  select idempotency_key, status, payload, last_error
  from public.email_outbox where idempotency_key like 'ret-young-%';
select is((select count(*)::int from ret_snap), 5, 'fixtures: five young rows');

-- the ids of the old due and failed rows, for the claim check below
create temp table ret_ids on commit drop as
  select idempotency_key, id from public.email_outbox where idempotency_key like 'ret-old-%';

-- 10-11: the first run returns the rows it touched (five; the sixth old row was already empty)
select is(public.purge_email_outbox_payloads(), 5, 'the purge touches the five old rows that still hold a payload');
select is((select count(*)::int from public.email_outbox where idempotency_key like 'ret-old-%' and payload <> '{}'::jsonb), 0,
  'every old row has an empty payload afterwards, whatever its status');

-- 12-13: pending and failed old rows become dead with retention_expired
select is((select count(*)::int from public.email_outbox
  where idempotency_key in ('ret-old-pending', 'ret-old-failed') and status = 'dead' and last_error = 'retention_expired'), 2,
  'old pending and failed rows are dead with last_error retention_expired');
select is((select count(*)::int from public.email_outbox where idempotency_key like 'ret-old-%' and status in ('pending', 'failed')), 0,
  'no old row is pending or failed afterwards');

-- 14: the other statuses keep their status
select is((select jsonb_object_agg(idempotency_key, status) from public.email_outbox where idempotency_key like 'ret-old-%'),
  '{"ret-old-dead":"dead","ret-old-failed":"dead","ret-old-pending":"dead","ret-old-sending":"sending","ret-old-sent":"sent","ret-old-sent-empty":"sent"}'::jsonb,
  'old sent, dead and sending rows keep their status');

-- 15: young rows are untouched (status, payload and last_error)
select is((select count(*)::int from (
  select idempotency_key, status, payload, last_error from public.email_outbox where idempotency_key like 'ret-young-%'
  except
  select idempotency_key, status, payload, last_error from ret_snap) d), 0,
  'young rows are not touched by the purge');

-- 16: a second run touches nothing
select is(public.purge_email_outbox_payloads(), 0, 'a second run touches zero rows (idempotent)');

-- 17-19: the worker never claims a purged row; a young pending row is still claimable. One claim run only:
-- a claim flips the rows it returns to sending, so later runs would not return them again.
update public.email_outbox set next_attempt_at = 'infinity'::timestamptz
  where status in ('pending', 'failed') and idempotency_key not in ('ret-young-pending');
create temp table ret_claim on commit drop as
  select c.email_id from public.claim_email_batch(30) c;
select is((select count(*)::int from ret_claim
  where email_id in (select id from ret_ids where idempotency_key in ('ret-old-pending', 'ret-old-failed'))), 0,
  'the worker claim skips the old rows that were moved to dead');
select is((select count(*)::int from ret_claim
  where email_id in (select id from ret_ids where idempotency_key = 'ret-old-dead')), 0,
  'the worker claim skips the old dead row');
select is((select count(*)::int from ret_claim
  where email_id = (select id from public.email_outbox where idempotency_key = 'ret-young-pending')), 1,
  'a young pending row is still claimed');

select * from finish();
rollback;
