-- referee assignment notifications (S106): one outbox row per assignment event (assign, unassign, decline, withdraw,
-- switching the role off, expiry), the recipient and the locale, the idempotency key, no mail for accept or for a QR
-- claim, nothing left after a rollback, the internal helper's grants and error, and my_referee_assignments (the
-- caller's pending and confirmed unfinished matches, private leagues included). Migration
-- 20261222130000_referee_assignment_notifications.sql. Actors are switched with pg_temp.as_user (role authenticated,
-- request.jwt.claims sub) and back with pg_temp.as_postgres.
-- Users: O league owner, A admin, R referee, R2 referee, R3 referee (QR claim), P referee with a Polish profile,
--        S stranger. Fixed ids: league a6100000..., teams a6200000..., matches a6300000..., users a6000000....
begin;
create extension if not exists pgtap with schema extensions;
select plan(43);

create function pg_temp.as_user(p_uid uuid)
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;

create function pg_temp.as_anon()
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  execute 'set local role anon';
end;
$$;

create function pg_temp.as_postgres()
returns void
language plpgsql
as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end;
$$;

insert into auth.users (id, email) values
  ('a6000000-0000-0000-0000-000000000001', 'owner@notify.test.io'),
  ('a6000000-0000-0000-0000-000000000002', 'admin@notify.test.io'),
  ('a6000000-0000-0000-0000-000000000003', 'referee@notify.test.io'),
  ('a6000000-0000-0000-0000-000000000004', 'referee2@notify.test.io'),
  ('a6000000-0000-0000-0000-000000000005', 'referee3@notify.test.io'),
  ('a6000000-0000-0000-0000-000000000006', 'plreferee@notify.test.io'),
  ('a6000000-0000-0000-0000-000000000007', 'stranger@notify.test.io');

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public) values
  ('a6100000-0000-0000-0000-000000000001', 'Notify Cup', '2027', 'a6000000-0000-0000-0000-000000000001', now() + interval '30 days', 'a6000000-0000-0000-0000-000000000001', 'a6000000-0000-0000-0000-000000000001', false);

insert into public.league_members (league_id, user_id, role) values
  ('a6100000-0000-0000-0000-000000000001', 'a6000000-0000-0000-0000-000000000002', 'admin');

insert into public.teams (id, league_id, name) values
  ('a6200000-0000-0000-0000-000000000001', 'a6100000-0000-0000-0000-000000000001', 'Alpha'),
  ('a6200000-0000-0000-0000-000000000002', 'a6100000-0000-0000-0000-000000000001', 'Bravo');

-- future matches M1 to M5, M9 to M12; M6 and M7 started an hour ago (expiry); M8 is finished below
insert into public.matches (id, league_id, home_team_id, away_team_id, scheduled_at) values
  ('a6300000-0000-0000-0000-000000000001', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '2 days'),
  ('a6300000-0000-0000-0000-000000000002', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '3 days'),
  ('a6300000-0000-0000-0000-000000000003', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '4 days'),
  ('a6300000-0000-0000-0000-000000000004', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '5 days'),
  ('a6300000-0000-0000-0000-000000000005', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '6 days'),
  ('a6300000-0000-0000-0000-000000000006', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() - interval '1 hour'),
  ('a6300000-0000-0000-0000-000000000007', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() - interval '1 hour'),
  ('a6300000-0000-0000-0000-000000000008', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '7 days'),
  ('a6300000-0000-0000-0000-000000000009', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '8 days'),
  ('a6300000-0000-0000-0000-00000000000a', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '9 days'),
  ('a6300000-0000-0000-0000-00000000000b', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '10 days'),
  ('a6300000-0000-0000-0000-00000000000c', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '11 days'),
  ('a6300000-0000-0000-0000-00000000000d', 'a6100000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000001', 'a6200000-0000-0000-0000-000000000002', now() + interval '12 days');

-- M8: R is confirmed on it, then the match is finished (the owner's direct entry, as postgres, as in the S63 tests)
insert into public.match_referees (match_id, referee_user_id, assigned_by, source, status) values
  ('a6300000-0000-0000-0000-000000000008', 'a6000000-0000-0000-0000-000000000003', 'a6000000-0000-0000-0000-000000000001', 'owner', 'confirmed');
update public.matches
set status = 'FINISHED', home_score = 3, away_score = 0,
    set_scores = '{"sets":[{"home":25,"away":20},{"home":25,"away":22},{"home":25,"away":18}]}'::jsonb
where id = 'a6300000-0000-0000-0000-000000000008';

-- the referee role is granted by the owner (source granted, S137) in the fixtures for R, R2, R3 and P; the Polish profile is P's preferred locale
insert into public.user_capabilities (user_id, capability, source) values
  ('a6000000-0000-0000-0000-000000000003', 'referee', 'granted'),
  ('a6000000-0000-0000-0000-000000000004', 'referee', 'granted'),
  ('a6000000-0000-0000-0000-000000000005', 'referee', 'granted'),
  ('a6000000-0000-0000-0000-000000000006', 'referee', 'granted');
update public.profiles set preferred_locale = 'pl' where id = 'a6000000-0000-0000-0000-000000000006';

-- M6 and M7: started pending assignments that the expiry job must expire (M6 by the admin, M7 with no assigned_by)
insert into public.match_referees (match_id, referee_user_id, assigned_by, source, status) values
  ('a6300000-0000-0000-0000-000000000006', 'a6000000-0000-0000-0000-000000000003', 'a6000000-0000-0000-0000-000000000002', 'owner', 'pending'),
  ('a6300000-0000-0000-0000-000000000007', 'a6000000-0000-0000-0000-000000000005', null, 'owner', 'pending');

-- 1-4: grants
select ok(not has_function_privilege('authenticated', 'public.referee_assignment_enqueue(uuid,uuid,text,timestamptz)', 'execute')
  and not has_function_privilege('anon', 'public.referee_assignment_enqueue(uuid,uuid,text,timestamptz)', 'execute'),
  'the helper is not executable by authenticated or anon');
select ok(not has_function_privilege('anon', 'public.my_referee_assignments()', 'execute'),
  'anon cannot execute my_referee_assignments');
select ok(has_function_privilege('authenticated', 'public.my_referee_assignments()', 'execute'),
  'authenticated executes my_referee_assignments');
select ok(has_function_privilege('authenticated', 'public.assign_match_referee(uuid,uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.respond_match_referee(uuid,boolean)', 'execute')
  and has_function_privilege('authenticated', 'public.unassign_match_referee(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.set_referee_capability(boolean)', 'execute'),
  'the assignment RPCs keep their authenticated grants');

-- 5-11: assign (M1 to R by the owner, requested mail to the referee)
select pg_temp.as_user('a6000000-0000-0000-0000-000000000001');
select is(public.assign_match_referee('a6300000-0000-0000-0000-000000000001', 'a6000000-0000-0000-0000-000000000003') ->> 'status',
  'pending', 'assign returns the pending row');
select pg_temp.as_postgres();
select is((select count(*)::int from public.email_outbox where template = 'referee_assignment_requested'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000001:%'), 1,
  'assign queues exactly one referee_assignment_requested mail');
select is((select to_user_id from public.email_outbox where template = 'referee_assignment_requested'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000001:%'),
  'a6000000-0000-0000-0000-000000000003'::uuid, 'the requested mail goes to the referee');
select is((select idempotency_key from public.email_outbox where template = 'referee_assignment_requested'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000001:%'),
  'referee_assignment:a6300000-0000-0000-0000-000000000001:a6000000-0000-0000-0000-000000000003:pending:'
  || (select floor(extract(epoch from status_changed_at))::bigint::text from public.match_referees
      where match_id = 'a6300000-0000-0000-0000-000000000001'),
  'the idempotency key is match, referee, status and status_changed_at epoch');
select is((select payload->>'leagueName' from public.email_outbox where template = 'referee_assignment_requested'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000001:%'), 'Notify Cup',
  'the payload carries the league name');
select ok((select (payload->>'season') || '|' || (payload->>'teamA') || '|' || (payload->>'teamB') from public.email_outbox
  where template = 'referee_assignment_requested' and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000001:%')
  = '2027|Alpha|Bravo', 'the payload carries the season and the team names');
select ok((select payload->>'scheduledAt' from public.email_outbox where template = 'referee_assignment_requested'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000001:%') ~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}Z$',
  'scheduledAt is sent in UTC, minute precision');
select is((select locale from public.email_outbox where template = 'referee_assignment_requested'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000001:%'), 'en',
  'a referee without a profile locale gets en');

-- 12: the Polish referee gets the pl locale
select pg_temp.as_user('a6000000-0000-0000-0000-000000000001');
select public.assign_match_referee('a6300000-0000-0000-0000-000000000005', 'a6000000-0000-0000-0000-000000000006');
select pg_temp.as_postgres();
select is((select locale from public.email_outbox where template = 'referee_assignment_requested'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000005:%'), 'pl',
  'the requested mail is in the recipient locale (pl)');

-- 13-16: accept queues nothing; withdrawal of a confirmed row queues one declined mail to the admin who assigned
select pg_temp.as_user('a6000000-0000-0000-0000-000000000002');
select public.assign_match_referee('a6300000-0000-0000-0000-000000000002', 'a6000000-0000-0000-0000-000000000003');
select pg_temp.as_user('a6000000-0000-0000-0000-000000000003');
select is(public.respond_match_referee('a6300000-0000-0000-0000-000000000002', true) ->> 'status', 'confirmed',
  'the referee accepts');
select pg_temp.as_postgres();
select is((select count(*)::int from public.email_outbox where idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000002:%'),
  1, 'accept queues no mail (only the requested mail exists)');
select pg_temp.as_user('a6000000-0000-0000-0000-000000000003');
select is(public.respond_match_referee('a6300000-0000-0000-0000-000000000002', false) ->> 'status', 'declined',
  'the referee withdraws the confirmed row');
select pg_temp.as_postgres();
select is((select to_user_id from public.email_outbox where template = 'referee_assignment_declined'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000002:%'),
  'a6000000-0000-0000-0000-000000000002'::uuid, 'the withdrawal mail goes to the admin who assigned');
select is((select payload->>'outcome' from public.email_outbox where template = 'referee_assignment_declined'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000002:%'), 'declined',
  'the declined mail carries the outcome declined');

-- 17-18: unassign queues one cancelled mail to the referee
select pg_temp.as_user('a6000000-0000-0000-0000-000000000001');
select public.assign_match_referee('a6300000-0000-0000-0000-000000000003', 'a6000000-0000-0000-0000-000000000004');
select public.unassign_match_referee('a6300000-0000-0000-0000-000000000003');
select pg_temp.as_postgres();
select is((select count(*)::int from public.email_outbox where template = 'referee_assignment_cancelled'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000003:%'), 1,
  'unassign queues exactly one referee_assignment_cancelled mail');
select is((select to_user_id from public.email_outbox where template = 'referee_assignment_cancelled'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000003:%'),
  'a6000000-0000-0000-0000-000000000004'::uuid, 'the cancelled mail goes to the referee');

-- 19-20: switching the role off declines the pending and the confirmed not-started rows, one mail each to the owner
select pg_temp.as_user('a6000000-0000-0000-0000-000000000001');
select public.assign_match_referee('a6300000-0000-0000-0000-000000000004', 'a6000000-0000-0000-0000-000000000004');
select public.assign_match_referee('a6300000-0000-0000-0000-00000000000a', 'a6000000-0000-0000-0000-000000000004');
select pg_temp.as_user('a6000000-0000-0000-0000-000000000004');
select public.respond_match_referee('a6300000-0000-0000-0000-00000000000a', true);
select public.set_referee_capability(false);
select pg_temp.as_postgres();
select is((select count(*)::int from public.email_outbox where template = 'referee_assignment_declined'
  and idempotency_key like any (array[
    'referee_assignment:a6300000-0000-0000-0000-000000000004:%',
    'referee_assignment:a6300000-0000-0000-0000-00000000000a:%'])
  and to_user_id = 'a6000000-0000-0000-0000-000000000001'), 2,
  'switching the role off queues one declined mail per open assignment, to the owner');
select is((select count(distinct to_user_id)::int from public.email_outbox where template = 'referee_assignment_declined'
  and idempotency_key like any (array[
    'referee_assignment:a6300000-0000-0000-0000-000000000004:%',
    'referee_assignment:a6300000-0000-0000-0000-00000000000a:%'])), 1,
  'both mails go to the same recipient');

-- 21-23: expiry queues declined mails with outcome expired; no assigned_by falls back to the league owner
select public.expire_pending_match_referees();
select is((select status::text from public.match_referees where match_id = 'a6300000-0000-0000-0000-000000000006'
  and referee_user_id = 'a6000000-0000-0000-0000-000000000003'), 'expired', 'the pending row past its start expires');
select is((select to_user_id from public.email_outbox where template = 'referee_assignment_declined'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000006:%'),
  'a6000000-0000-0000-0000-000000000002'::uuid, 'the expiry mail goes to the admin who assigned');
select is((select payload->>'outcome' from public.email_outbox where template = 'referee_assignment_declined'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000006:%'), 'expired',
  'the expiry mail carries the outcome expired');
select is((select to_user_id from public.email_outbox where template = 'referee_assignment_declined'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000007:%'),
  'a6000000-0000-0000-0000-000000000001'::uuid, 'an expiry with no assigned_by goes to the league owner');

-- 24-25: a QR claim queues nothing
select pg_temp.as_user('a6000000-0000-0000-0000-000000000001');
select set_config('test.notify_invite', public.create_referee_invite('a6300000-0000-0000-0000-00000000000b') ->> 'token', true);
select pg_temp.as_user('a6000000-0000-0000-0000-000000000005');
select is(public.claim_match_referee('a6300000-0000-0000-0000-00000000000b', current_setting('test.notify_invite')) ->> 'match_id',
  'a6300000-0000-0000-0000-00000000000b', 'the referee claims the match with the QR token');
select pg_temp.as_postgres();
select is((select count(*)::int from public.email_outbox where idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-00000000000b:%'),
  0, 'a QR claim queues no mail');

-- 26-27: a rolled-back assignment leaves no mail and no row
select pg_temp.as_user('a6000000-0000-0000-0000-000000000001');
savepoint notify_rollback;
select public.assign_match_referee('a6300000-0000-0000-0000-00000000000c', 'a6000000-0000-0000-0000-000000000005');
select pg_temp.as_postgres();
select is((select count(*)::int from public.email_outbox where idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-00000000000c:%'),
  1, 'inside the transaction the requested mail is queued');
rollback to savepoint notify_rollback;
select pg_temp.as_postgres();
select is((select count(*)::int from public.email_outbox where idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-00000000000c:%'),
  0, 'after the rollback no mail is left');

-- 28: an unknown status is refused by the helper
select throws_ok($$ select public.referee_assignment_enqueue('a6300000-0000-0000-0000-00000000000c',
  'a6000000-0000-0000-0000-000000000005', 'bogus', now()) $$, 'P0001', 'referee_assignment_status_unknown',
  'the helper refuses an unknown status');

-- 29-33: my_referee_assignments for R: M1 confirmed, M12 pending; M2 declined, M6 expired and M8 finished are left out
select pg_temp.as_user('a6000000-0000-0000-0000-000000000001');
select public.assign_match_referee('a6300000-0000-0000-0000-00000000000d', 'a6000000-0000-0000-0000-000000000003');
select pg_temp.as_user('a6000000-0000-0000-0000-000000000003');
select public.respond_match_referee('a6300000-0000-0000-0000-000000000001', true);
select is((select count(*)::int from public.my_referee_assignments()), 2,
  'the referee sees the pending and confirmed unfinished matches only');
select is((select string_agg(match_id::text, ',' order by scheduled_at) from public.my_referee_assignments()),
  'a6300000-0000-0000-0000-000000000001,a6300000-0000-0000-0000-00000000000d',
  'the list is ordered by the start and holds M1 and M12');
select is((select league_name from public.my_referee_assignments() where match_id = 'a6300000-0000-0000-0000-000000000001'),
  'Notify Cup', 'a private league name is visible to its referee');
select is((select status from public.my_referee_assignments() where match_id = 'a6300000-0000-0000-0000-00000000000d'),
  'pending', 'the list carries the status');
select is((select home_team_name || ' - ' || away_team_name from public.my_referee_assignments()
  where match_id = 'a6300000-0000-0000-0000-000000000001'), 'Alpha - Bravo', 'the list carries the team names');

-- 34-35: a stranger sees nothing and anon is refused
select pg_temp.as_user('a6000000-0000-0000-0000-000000000007');
select is((select count(*)::int from public.my_referee_assignments()), 0, 'a stranger sees no assignments');
select pg_temp.as_anon();
select throws_ok($$ select * from public.my_referee_assignments() $$, '42501', null, 'anon is refused');
select pg_temp.as_postgres();

-- 36-40: the matches of the fixtures keep their rules: referees cannot change match_referees directly
select pg_temp.as_user('a6000000-0000-0000-0000-000000000003');
select throws_ok($$ delete from public.match_referees where match_id = 'a6300000-0000-0000-0000-000000000001' $$, '42501', null,
  'a referee cannot delete an assignment');
select throws_ok($$ update public.match_referees set status = 'confirmed' where match_id = 'a6300000-0000-0000-0000-000000000006' $$, '42501', null,
  'a referee cannot write the status directly');
select pg_temp.as_postgres();
select is((select count(*)::int from public.email_outbox where to_user_id = 'a6000000-0000-0000-0000-000000000003'
  and template = 'referee_assignment_requested'), 3, 'the referee holds three requested mails (M1, M2 and M12; the fixtures are direct inserts)');
select ok(exists (select 1 from public.email_outbox where to_user_id = 'a6000000-0000-0000-0000-000000000003'
  and template = 'referee_assignment_requested' and to_email = 'referee@notify.test.io'),
  'the referee mail is addressed to the user account address');
select is((select count(*)::int from public.email_outbox where template like 'referee_assignment_%'
  and idempotency_key like 'referee_assignment:a6300000-0000-0000-0000-000000000008:%'), 0,
  'a finished match queues nothing');

select * from finish();
rollback;
