-- S142: league invitations in the app (migration 20261228130000).
-- Covers: the declined_at column, the one-outcome check and the pending index (declined is not pending), the
-- revoke policy and column grants, the owner's pending filter, my_league_invitations (pending, not expired,
-- confirmed e-mail only, no token hash, columns), respond_league_invitation (accept creates the membership as the
-- token path, decline sets declined_at and leaves no membership, a second answer is refused, unknown id, e-mail
-- mismatch, revoked, expired, already accepted, decision_required), the token path refusing a declined invitation,
-- re-invite after a decline (create_league_invitation), grants and the catalogue (security definer, search_path).
-- Fixed ids: league L = 3333...; league M = 4444... (owned by stranger S). Owner O, invitee I, unconfirmed U,
-- stranger S, case user C (JWT e-mail in upper case). Invitations have fixed ids (b1b1...).
-- Every write is rolled back or lives in a savepoint; the fixtures are inserted as the superuser.
begin;
create extension if not exists pgtap with schema extensions;
select plan(64);

-- hash of a raw token, as the database stores it
create function pg_temp.h(p_token text)
returns text
language sql
as $$
  select encode(extensions.digest(convert_to(p_token, 'UTF8'), 'sha256'), 'hex');
$$;

-- act as a database role with the given JWT claims (transaction-local; the caller resets the role)
create function pg_temp.become(p_role text, p_uid text, p_email text)
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('role', p_role, 'sub', p_uid, 'email', p_email)::text, true);
  execute format('set local role %I', p_role);
end;
$$;

-- one scalar select as a role; returns ok:<value> or error:<SQLSTATE>:<message>. Successful writes persist.
create function pg_temp.probe(p_role text, p_uid text, p_email text, p_sql text)
returns text
language plpgsql
as $$
declare
  v text;
begin
  perform pg_temp.become(p_role, p_uid, p_email);
  execute 'select (' || p_sql || ')::text' into v;
  execute 'reset role';
  return 'ok:' || coalesce(v, 'null');
exception when others then
  execute 'reset role';
  return 'error:' || sqlstate || ':' || sqlerrm;
end;
$$;

-- fixtures ------------------------------------------------------------------------------------------------------
insert into auth.users (id, email, email_confirmed_at) values
  ('a1a10000-0000-0000-0000-000000000001', 'rin-owner@test.io', now()),
  ('a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io', now()),
  ('a1a10000-0000-0000-0000-000000000003', 'rin-unconf@test.io', null),
  ('a1a10000-0000-0000-0000-000000000004', 'rin-stranger@test.io', now()),
  ('a1a10000-0000-0000-0000-000000000005', 'rin-case@test.io', now());

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('33333333-3333-3333-3333-333333333333', 'Rin League', 'Autumn 2026', 'a1a10000-0000-0000-0000-000000000001', now() + interval '30 days', 'a1a10000-0000-0000-0000-000000000001', 'a1a10000-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('44444444-4444-4444-4444-444444444444', 'Rin Other', 'Spring 2027', 'a1a10000-0000-0000-0000-000000000004', now() + interval '30 days', 'a1a10000-0000-0000-0000-000000000004', 'a1a10000-0000-0000-0000-000000000004', false, 'PLANNED'),
  ('55555555-5555-5555-5555-555555555555', 'Rin Expired', 'Winter 2026', 'a1a10000-0000-0000-0000-000000000004', now() + interval '30 days', 'a1a10000-0000-0000-0000-000000000004', 'a1a10000-0000-0000-0000-000000000004', false, 'PLANNED');

-- league L (rows of the invitee I): P pending, D declined, A accepted, R revoked; league N: X expired pending.
-- league L (others): U pending for the unconfirmed account, C pending admin invitation for the case user.
-- league M: O1 pending for the invitee.
insert into public.league_invitations (id, league_id, email, role, token_hash, invited_by, created_at, expires_at, accepted_at, revoked_at, declined_at) values
  ('b1b10000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', 'rin-invitee@test.io', 'viewer', pg_temp.h('rin-pending'), 'a1a10000-0000-0000-0000-000000000001', now(), now() + interval '7 days', null, null, null),
  ('b1b10000-0000-0000-0000-000000000002', '33333333-3333-3333-3333-333333333333', 'rin-invitee@test.io', 'viewer', pg_temp.h('rin-declined'), 'a1a10000-0000-0000-0000-000000000001', now(), now() + interval '7 days', null, null, now()),
  ('b1b10000-0000-0000-0000-000000000003', '55555555-5555-5555-5555-555555555555', 'rin-invitee@test.io', 'viewer', pg_temp.h('rin-expired'), 'a1a10000-0000-0000-0000-000000000001', now() - interval '2 days', now() - interval '1 hour', null, null, null),
  ('b1b10000-0000-0000-0000-000000000004', '33333333-3333-3333-3333-333333333333', 'rin-invitee@test.io', 'viewer', pg_temp.h('rin-accepted'), 'a1a10000-0000-0000-0000-000000000001', now(), now() + interval '7 days', now(), null, null),
  ('b1b10000-0000-0000-0000-000000000005', '33333333-3333-3333-3333-333333333333', 'rin-invitee@test.io', 'viewer', pg_temp.h('rin-revoked'), 'a1a10000-0000-0000-0000-000000000001', now(), now() + interval '7 days', null, now(), null),
  ('b1b10000-0000-0000-0000-000000000006', '33333333-3333-3333-3333-333333333333', 'rin-unconf@test.io', 'viewer', pg_temp.h('rin-unconf-inv'), 'a1a10000-0000-0000-0000-000000000001', now(), now() + interval '7 days', null, null, null),
  ('b1b10000-0000-0000-0000-000000000007', '33333333-3333-3333-3333-333333333333', 'rin-case@test.io', 'admin', pg_temp.h('rin-case-inv'), 'a1a10000-0000-0000-0000-000000000001', now(), now() + interval '7 days', null, null, null),
  ('b1b10000-0000-0000-0000-000000000008', '44444444-4444-4444-4444-444444444444', 'rin-invitee@test.io', 'viewer', pg_temp.h('rin-other'), 'a1a10000-0000-0000-0000-000000000004', now(), now() + interval '7 days', null, null, null);

-- 1-4: schema of declined_at and the widened rules
select is((select is_nullable from information_schema.columns
            where table_schema = 'public' and table_name = 'league_invitations' and column_name = 'declined_at'),
  'YES', 'declined_at exists and is nullable');
select ok((select indexdef from pg_indexes where schemaname = 'public' and indexname = 'league_invitations_pending_email_idx')
  like '%declined_at IS NULL%', 'the pending index excludes declined invitations');
select ok((select pg_get_constraintdef(oid) from pg_constraint where conname = 'league_invitations_one_outcome_check')
  like '%declined_at%', 'the one-outcome check covers declined_at');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'league_invitations'), 2,
  'still two policies: select and revoke');

-- 5-6: column privileges for declined_at
select ok(has_column_privilege('authenticated', 'public.league_invitations', 'declined_at', 'select'),
  'authenticated can read declined_at (the owner pending filter needs it)');
select ok(not has_column_privilege('authenticated', 'public.league_invitations', 'declined_at', 'update'),
  'authenticated cannot write declined_at directly');

-- 7: the revoke policy refuses a declined invitation (it is not pending)
select ok((select qual from pg_policies where tablename = 'league_invitations' and policyname = 'league_invitations_revoke')
  like '%declined_at IS NULL%', 'the revoke policy requires declined_at to be null');

-- 8-11: constraints (as the superuser, in savepoints)
savepoint s_constraints;
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at, accepted_at, declined_at)
  values ('33333333-3333-3333-3333-333333333333', 'rin-new@test.io', 'viewer', pg_temp.h('n1'), now() + interval '1 day', now(), now()) $$,
  '23514', null, 'an invitation cannot be both accepted and declined');
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at, revoked_at, declined_at)
  values ('33333333-3333-3333-3333-333333333333', 'rin-new@test.io', 'viewer', pg_temp.h('n2'), now() + interval '1 day', now(), now()) $$,
  '23514', null, 'an invitation cannot be both revoked and declined');
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at)
  values ('33333333-3333-3333-3333-333333333333', 'rin-invitee@test.io', 'viewer', pg_temp.h('n3'), now() + interval '1 day') $$,
  '23505', null, 'one pending invitation per league and address (the declined rows do not count)');
-- a declined invitation does not hold the pending slot of its address
insert into public.league_invitations (league_id, email, role, token_hash, expires_at, declined_at)
  values ('33333333-3333-3333-3333-333333333333', 'rin-stranger@test.io', 'viewer', pg_temp.h('n4'), now() + interval '1 day', now());
select lives_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at)
  values ('33333333-3333-3333-3333-333333333333', 'rin-stranger@test.io', 'viewer', pg_temp.h('n5'), now() + interval '1 day') $$,
  'a new pending invitation is allowed after a declined one for the same address');
rollback to savepoint s_constraints;

-- 12-13: the pending filter of the owner's list (S61 plus declined_at) and the owner sees the declined row
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000001', 'rin-owner@test.io',
  $$select count(*)::int from public.league_invitations where league_id = '33333333-3333-3333-3333-333333333333' and accepted_at is null and revoked_at is null and declined_at is null$$),
  'ok:3', 'owner pending filter in league L: the pending, unconfirmed and case invitations (3)');
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000001', 'rin-owner@test.io',
  $$select count(*)::int from public.league_invitations where id = 'b1b10000-0000-0000-0000-000000000002' and declined_at is not null$$),
  'ok:1', 'the owner reads the declined row (RLS select unchanged)');

-- 14: an owner cannot revoke a declined invitation
savepoint s_revoke_declined;
select pg_temp.become('authenticated', 'a1a10000-0000-0000-0000-000000000001', 'rin-owner@test.io');
update public.league_invitations set revoked_at = now() where id = 'b1b10000-0000-0000-0000-000000000002';
reset role;
select ok((select revoked_at is null from public.league_invitations where id = 'b1b10000-0000-0000-0000-000000000002'),
  'a declined invitation cannot be revoked by the owner (the update affects no row)');
rollback to savepoint s_revoke_declined;

-- 15-22: my_league_invitations
select is(pg_temp.probe('anon', null, null, 'select count(*)::int from public.my_league_invitations()'),
  'error:42501:permission denied for function my_league_invitations', 'anon cannot call my_league_invitations');
select is(pg_temp.probe('authenticated', null, null, 'select count(*)::int from public.my_league_invitations()'),
  'error:42501:not_authenticated', 'a call without a user is refused (not_authenticated)');
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  'select count(*)::int from public.my_league_invitations()'),
  'ok:2', 'the invitee sees exactly the two pending, not expired invitations (league L and league M)');
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  $$select league_name || '|' || season || '|' || role::text || '|' || invited_by_name from public.my_league_invitations() where id = 'b1b10000-0000-0000-0000-000000000001'$$),
  'ok:Rin League|Autumn 2026|viewer|rin-owner', 'the row carries league name, season, role and the inviter name');
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  $$select count(*)::int from public.my_league_invitations() where id in ('b1b10000-0000-0000-0000-000000000002', 'b1b10000-0000-0000-0000-000000000003', 'b1b10000-0000-0000-0000-000000000004', 'b1b10000-0000-0000-0000-000000000005')$$),
  'ok:0', 'declined, expired, accepted and revoked invitations are not listed');
select ok(pg_get_function_result('public.my_league_invitations()'::regprocedure) not like '%token%',
  'my_league_invitations returns no token column');
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000003', 'rin-unconf@test.io',
  'select count(*)::int from public.my_league_invitations()'),
  'ok:0', 'an unconfirmed account sees no invitation, even for its own address');
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000005', 'RIN-CASE@test.io',
  $$select count(*)::int from public.my_league_invitations() where id = 'b1b10000-0000-0000-0000-000000000007'$$),
  'ok:1', 'the e-mail match ignores case in the JWT (the case user sees its invitation)');
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000004', 'rin-invitee@test.io',
  'select count(*)::int from public.my_league_invitations()'),
  'ok:0', 'a JWT e-mail that is not the account e-mail sees nothing');

-- 23-24: the stranger sees nothing and cannot answer another invitation
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000004', 'rin-stranger@test.io',
  'select count(*)::int from public.my_league_invitations()'),
  'ok:0', 'a stranger with no invitation sees none');
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000004', 'rin-stranger@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000001'::uuid, true)::text$$) like 'ok:%"error": "email_mismatch"%',
  'a stranger cannot accept another person''s invitation by id (email_mismatch)');

-- 25: respond_league_invitation, anon and no user
select is(pg_temp.probe('anon', null, null,
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000001'::uuid, true)::text$$),
  'error:42501:permission denied for function respond_league_invitation', 'anon cannot call respond_league_invitation');
select is(pg_temp.probe('authenticated', null, null,
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000001'::uuid, true)::text$$),
  'error:42501:not_authenticated', 'respond without a user is refused (not_authenticated)');
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000001'::uuid, null)::text$$),
  'error:22023:decision_required', 'a missing decision is refused (decision_required)');
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  $$public.respond_league_invitation('99999999-9999-9999-9999-999999999999'::uuid, true)::text$$) like 'ok:%"error": "not_found"%',
  'an unknown invitation id is refused (not_found)');

-- respond by id needs a confirmed account e-mail (the token path does not; see the S142 Backtrack)
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000003', 'rin-unconf@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000006'::uuid, true)::text$$) like 'ok:%"error": "email_not_confirmed"%',
  'an unconfirmed account cannot answer by id (email_not_confirmed)');
select ok((select accepted_at is null and declined_at is null from public.league_invitations where id = 'b1b10000-0000-0000-0000-000000000006'),
  'the refused answer of the unconfirmed account changes nothing');

-- 26-29: decline by the invitee: declined_at set, pending list of the owner loses it, no membership
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000001'::uuid, false)::text$$) like 'ok:%"result": "declined"%',
  'the invitee declines a pending invitation (declined)');
select ok((select declined_at is not null and accepted_at is null and revoked_at is null
             from public.league_invitations where id = 'b1b10000-0000-0000-0000-000000000001'),
  'decline sets declined_at only');
select is((select count(*)::int from public.league_members
            where league_id = '33333333-3333-3333-3333-333333333333' and user_id = 'a1a10000-0000-0000-0000-000000000002'), 0,
  'a decline creates no membership');
select is(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000001', 'rin-owner@test.io',
  $$select count(*)::int from public.league_invitations where league_id = '33333333-3333-3333-3333-333333333333' and accepted_at is null and revoked_at is null and declined_at is null$$),
  'ok:2', 'the declined invitation leaves the owner pending list');

-- 30-31: a second answer is refused
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000001'::uuid, true)::text$$) like 'ok:%"error": "declined"%',
  'accepting after a decline is refused (declined)');
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000001'::uuid, false)::text$$) like 'ok:%"error": "declined"%',
  'declining twice is refused (declined)');

-- 32: the token path refuses a declined invitation
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  'public.accept_league_invitation(''rin-declined'')::text') like 'ok:%"error": "declined"%',
  'the token path refuses a declined invitation (declined)');

-- 33-36: respond refusals in the same order as the token path
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000005'::uuid, true)::text$$) like 'ok:%"error": "revoked"%',
  'a revoked invitation is refused by id (revoked)');
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000003'::uuid, true)::text$$) like 'ok:%"error": "expired"%',
  'an expired invitation is refused by id (expired)');
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000004'::uuid, false)::text$$) like 'ok:%"error": "already_accepted"%',
  'an invitation accepted earlier is refused by id (already_accepted)');
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  'public.accept_league_invitation(''rin-revoked'')::text') like 'ok:%"error": "revoked"%',
  'the token path still refuses a revoked invitation (revoked)');

-- 37-38: the token path still accepts a pending invitation and creates the membership
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000002', 'rin-invitee@test.io',
  'public.accept_league_invitation(''rin-other'')::text') like 'ok:%"result": "accepted"%',
  'the token path still accepts a pending invitation (accepted)');
select is((select role::text from public.league_members
            where league_id = '44444444-4444-4444-4444-444444444444' and user_id = 'a1a10000-0000-0000-0000-000000000002'),
  'viewer', 'the token acceptance created the viewer membership');

-- 39-44: accept by id creates the membership as the token path does; a second answer is refused
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000005', 'RIN-CASE@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000007'::uuid, true)::text$$) like 'ok:%"role": "admin"%',
  'accept by id returns the same shape as the token path (accepted, league_id, role)');
select is((select role::text from public.league_members
            where league_id = '33333333-3333-3333-3333-333333333333' and user_id = 'a1a10000-0000-0000-0000-000000000005'),
  'admin', 'accept by id creates the membership with the invited role (admin)');
select ok((select accepted_at is not null and declined_at is null from public.league_invitations where id = 'b1b10000-0000-0000-0000-000000000007'),
  'accept by id sets accepted_at only');
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000005', 'RIN-CASE@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000007'::uuid, true)::text$$) like 'ok:%"error": "already_accepted"%',
  'a second accept by id is refused (already_accepted)');
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000005', 'RIN-CASE@test.io',
  'public.accept_league_invitation(''rin-case-inv'')::text') like 'ok:%"error": "already_accepted"%',
  'the token path refuses the same invitation after an accept by id (already_accepted)');
select ok(pg_temp.probe('authenticated', 'a1a10000-0000-0000-0000-000000000005', 'RIN-CASE@test.io',
  $$public.respond_league_invitation('b1b10000-0000-0000-0000-000000000007'::uuid, false)::text$$) like 'ok:%"error": "already_accepted"%',
  'a decline after an accept is refused (already_accepted)');

-- 45-48: re-invite after a decline (create_league_invitation, service role path, run as the owner of the function)
savepoint s_reinvite;
select is((select string_agg(r.result, ',') from public.create_league_invitation(
  '33333333-3333-3333-3333-333333333333', 'a1a10000-0000-0000-0000-000000000001', 'rin-invitee@test.io', 'viewer', 'rin-reinvite-0001') r),
  'created', 'the owner can invite an address whose invitation was declined (created)');
select is((select string_agg(r.result, ',') from public.create_league_invitation(
  '33333333-3333-3333-3333-333333333333', 'a1a10000-0000-0000-0000-000000000001', 'rin-invitee@test.io', 'viewer', 'rin-reinvite-0002') r),
  'duplicate_pending', 'a second invitation for the same address is refused while the new one is pending (duplicate_pending)');
select ok((select declined_at is not null and revoked_at is null from public.league_invitations where id = 'b1b10000-0000-0000-0000-000000000002'),
  're-invite leaves the declined row as it is (not revoked)');
select is((select string_agg(r.result, ',') from public.create_league_invitation(
  '55555555-5555-5555-5555-555555555555', 'a1a10000-0000-0000-0000-000000000004', 'rin-invitee@test.io', 'viewer', 'rin-reinvite-0003') r),
  'created', 'an expired pending row does not block a new invitation for the same address (created)');
select ok((select revoked_at is not null from public.league_invitations where id = 'b1b10000-0000-0000-0000-000000000003'),
  'the expired pending row is revoked first (S60 step kept)');
rollback to savepoint s_reinvite;

-- 49-53: grants: the internal function has no API execute, the three RPCs are for authenticated only
select ok(not has_function_privilege('anon', 'public.league_invitation_answer(uuid, boolean, uuid, text)', 'execute')
  and not has_function_privilege('authenticated', 'public.league_invitation_answer(uuid, boolean, uuid, text)', 'execute'),
  'league_invitation_answer has no API execute (anon and authenticated)');
select ok(not has_function_privilege('anon', 'public.respond_league_invitation(uuid, boolean)', 'execute')
  and has_function_privilege('authenticated', 'public.respond_league_invitation(uuid, boolean)', 'execute'),
  'respond_league_invitation: execute for authenticated only');
select ok(not has_function_privilege('anon', 'public.my_league_invitations()', 'execute')
  and has_function_privilege('authenticated', 'public.my_league_invitations()', 'execute'),
  'my_league_invitations: execute for authenticated only');
select ok(not has_function_privilege('anon', 'public.accept_league_invitation(text)', 'execute')
  and has_function_privilege('authenticated', 'public.accept_league_invitation(text)', 'execute'),
  'accept_league_invitation keeps its grants (authenticated only)');
select ok(not has_function_privilege('authenticated', 'public.create_league_invitation(uuid, uuid, text, public.league_role, text)', 'execute'),
  'create_league_invitation stays service-role only');

-- 54-57: catalogue: security definer, pinned search_path, return shapes unchanged
select is((select count(*)::int from pg_proc p
            where p.pronamespace = 'public'::regnamespace
              and p.proname in ('league_invitation_answer', 'respond_league_invitation', 'my_league_invitations', 'accept_league_invitation')
              and p.prosecdef
              and coalesce(p.proconfig::text, '') like '%search_path=%'), 4,
  'the four S142 and S59 functions are security definer with a pinned search_path');
select is(pg_get_function_result('public.accept_league_invitation(text)'::regprocedure), 'jsonb',
  'accept_league_invitation still returns jsonb');
select is(pg_get_function_result('public.respond_league_invitation(uuid, boolean)'::regprocedure), 'jsonb',
  'respond_league_invitation returns jsonb');
select ok(pg_get_function_result('public.my_league_invitations()'::regprocedure) like '%invited_by_name%'
  and pg_get_function_result('public.my_league_invitations()'::regprocedure) like '%expires_at%',
  'my_league_invitations returns the listed columns');

-- the rollback at the end leaves no state behind
select * from finish();
rollback;
