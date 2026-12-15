-- S60: create_league_invitation (migration 20261215110000) and its rate-limit store.
-- Covers: grants (service_role only; anon, authenticated and PUBLIC refused), the rate-limit store (RLS on, no
-- policy, no API privilege), the caller checks (owner and admin allowed; viewer, stranger, null refused), the
-- role rule, the address and token checks, already_member (case-insensitive), duplicate_pending (case-insensitive),
-- an expired pending invitation revoked before the new one, the stored hash (accept_league_invitation accepts the
-- raw token), the outbox row (key, template, locale, payload), the rate limit (20 per league per hour, refused calls
-- not counted, counted outcomes, window), and atomicity (a failing enqueue leaves no invitation).
-- Fixed ids: league L = 1111...; league L2 = 2222... (owned by stranger S). Owner O, admin A, viewer V,
-- stranger S, invitee I, joiner J (accepts with the raw token).
-- Every write runs inside a transaction that is rolled back; savepoints isolate the rate-limit and atomic cases.
begin;
create extension if not exists pgtap with schema extensions;
select plan(45);

-- Calls the function as the test role (postgres, which owns it) and returns 'result:invitation_id' rows, joined.
create function pg_temp.call(p_league uuid, p_inviter uuid, p_email text, p_role text, p_token text)
returns text
language plpgsql
as $$
declare
  v text;
begin
  select string_agg(r.result || ':' || coalesce(r.invitation_id::text, '-'), ',' order by r.result) into v
    from public.create_league_invitation(p_league, p_inviter, p_email, p_role::public.league_role, p_token) r;
  return v;
end;
$$;

-- Runs one statement as a database role; returns 'ok' or 'error:<SQLSTATE>'. Always resets the role.
create function pg_temp.try_as(p_role text, p_sql text)
returns text
language plpgsql
as $$
begin
  execute format('set local role %I', p_role);
  execute p_sql;
  execute 'reset role';
  return 'ok';
exception when others then
  execute 'reset role';
  return 'error:' || sqlstate;
end;
$$;

-- Accepts an invitation as an authenticated user with the given JWT e-mail; returns the jsonb text or error:<SQLSTATE>.
create function pg_temp.accept_as(p_uid text, p_email text, p_token text)
returns text
language plpgsql
as $$
declare
  v text;
begin
  perform set_config('request.jwt.claims',
    json_build_object('role', 'authenticated', 'sub', p_uid, 'email', p_email)::text, true);
  execute 'set local role authenticated';
  select public.accept_league_invitation(p_token)::text into v;
  execute 'reset role';
  return v;
exception when others then
  execute 'reset role';
  return 'error:' || sqlstate;
end;
$$;

-- fixtures
insert into auth.users (id, email, email_confirmed_at) values
  ('c1000000-0000-0000-0000-000000000001', 'cli-owner@test.io', now()),
  ('c1000000-0000-0000-0000-000000000002', 'cli-admin@test.io', now()),
  ('c1000000-0000-0000-0000-000000000003', 'cli-viewer@test.io', now()),
  ('c1000000-0000-0000-0000-000000000004', 'cli-stranger@test.io', now()),
  ('c1000000-0000-0000-0000-000000000005', 'cli-invitee@test.io', now()),
  ('c1000000-0000-0000-0000-000000000006', 'cli-joiner@test.io', now());

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('11111111-1111-1111-1111-111111111111', 'CLI L', '2026', 'c1000000-0000-0000-0000-000000000001', now() + interval '30 days', 'c1000000-0000-0000-0000-000000000001', 'c1000000-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('22222222-2222-2222-2222-222222222222', 'CLI M', '2026', 'c1000000-0000-0000-0000-000000000004', now() + interval '30 days', 'c1000000-0000-0000-0000-000000000004', 'c1000000-0000-0000-0000-000000000004', false, 'PLANNED');

insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000002', 'admin'),
  ('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000003', 'viewer');

-- an expired pending invitation for an address that is not a member (it holds the one-pending slot, S59)
insert into public.league_invitations (league_id, email, role, token_hash, invited_by, created_at, expires_at) values
  ('11111111-1111-1111-1111-111111111111', 'cli-expired@test.io', 'viewer',
   encode(extensions.digest(convert_to('Tok_Old_Expired_000001', 'UTF8'), 'sha256'), 'hex'),
   'c1000000-0000-0000-0000-000000000001', now() - interval '8 days', now() - interval '1 day');

-- 1-8: grants and the rate-limit store
select ok((select relrowsecurity from pg_class where oid = 'public.league_invitation_attempts'::regclass),
  'RLS is on for the rate-limit store');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'league_invitation_attempts'), 0,
  'the rate-limit store has no policy');
select is((
  select count(*)::int
  from unnest(array['anon', 'authenticated']) as r(name),
       unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER']) as p(priv)
  where has_table_privilege(r.name, 'public.league_invitation_attempts', p.priv)
), 0, 'anon and authenticated hold no privilege on the rate-limit store');
select ok(not has_function_privilege('anon', 'public.create_league_invitation(uuid,uuid,text,public.league_role,text)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.create_league_invitation(uuid,uuid,text,public.league_role,text)', 'EXECUTE'),
  'create_league_invitation: no EXECUTE for anon or authenticated');
select is((
  select count(*)::int
  from pg_proc p
  cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
  where p.oid = 'public.create_league_invitation(uuid,uuid,text,public.league_role,text)'::regprocedure
    and a.grantee = 0
), 0, 'create_league_invitation: no EXECUTE for PUBLIC');
select ok(has_function_privilege('service_role', 'public.create_league_invitation(uuid,uuid,text,public.league_role,text)', 'EXECUTE'),
  'service_role may execute create_league_invitation');
select is(pg_temp.try_as('authenticated', $$ select * from public.create_league_invitation('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-x@test.io', 'viewer', 'Tok_Auth_Refused_0001') $$),
  'error:42501', 'an authenticated caller (the owner itself) cannot execute it');
select is(pg_temp.try_as('anon', $$ select * from public.create_league_invitation('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-x@test.io', 'viewer', 'Tok_Anon_Refused_00001') $$),
  'error:42501', 'an anon caller cannot execute it');

-- 9-13: owner invites a viewer; the row, the hash and the outbox row
select ok(pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-invitee@test.io', 'viewer', 'Tok_Owner_Invitee_01') like 'created:%',
  'the owner creates a viewer invitation (created, with an invitation id)');
select ok(exists (
  select 1 from public.league_invitations i
   where i.email = 'cli-invitee@test.io' and i.league_id = '11111111-1111-1111-1111-111111111111'
     and i.role = 'viewer' and i.invited_by = 'c1000000-0000-0000-0000-000000000001'
     and i.expires_at = i.created_at + interval '7 days' and i.accepted_at is null and i.revoked_at is null),
  'the row is pending, expires in seven days and records the inviter');
select ok(exists (
  select 1 from public.league_invitations i
   where i.email = 'cli-invitee@test.io'
     and i.token_hash = encode(extensions.digest(convert_to('Tok_Owner_Invitee_01', 'UTF8'), 'sha256'), 'hex')),
  'the token is stored as the sha256 hex of the raw token');
select is((
  select count(*)::int
    from public.email_outbox o
    join public.league_invitations i on o.idempotency_key = 'league_invitation:' || i.id::text
   where i.email = 'cli-invitee@test.io' and o.template = 'league_invitation' and o.status = 'pending'
     and o.to_user_id = 'c1000000-0000-0000-0000-000000000005' and o.locale = 'en' and o.to_email = 'cli-invitee@test.io'
), 1, 'one pending outbox row, key league_invitation:<invitation id>, template, the invitee user and locale en');
select ok(exists (
  select 1 from public.email_outbox o
   where o.to_email = 'cli-invitee@test.io'
     and o.payload->>'token' = 'Tok_Owner_Invitee_01'
     and o.payload->>'leagueName' = 'CLI L' and o.payload->>'role' = 'viewer'),
  'the payload carries the league name, the role and the raw token for the worker');

-- 14-15: admin invites an admin to an address without an account
select ok(pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000002', 'cli-admin-target@test.io', 'admin', 'Tok_Admin_Target_01') like 'created:%',
  'an admin creates an admin invitation');
select ok(exists (
  select 1 from public.email_outbox o
   where o.to_email = 'cli-admin-target@test.io' and o.to_user_id is null and o.locale = 'en'),
  'an address without an account: no user id, locale en');

-- 16-20: caller checks and the role rule
select throws_ok($$ select pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000002', 'cli-owner-try@test.io', 'owner', 'Tok_Owner_Try_000001') $$,
  '42501', 'role_not_grantable', 'an admin cannot grant the owner role');
select throws_ok($$ select pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000003', 'cli-viewer-try@test.io', 'viewer', 'Tok_Viewer_Try_00001') $$,
  '42501', 'not_league_admin', 'a viewer cannot invite');
select throws_ok($$ select pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000004', 'cli-stranger-try@test.io', 'viewer', 'Tok_Stranger_Try_0001') $$,
  '42501', 'not_league_admin', 'a stranger cannot invite');
select throws_ok($$ select pg_temp.call('11111111-1111-1111-1111-111111111111', null, 'cli-null-try@test.io', 'viewer', 'Tok_Null_Try_0000001') $$,
  '42501', 'not_league_admin', 'a call without an inviter is refused');
select throws_ok($$ select pg_temp.call('22222222-2222-2222-2222-222222222222', 'c1000000-0000-0000-0000-000000000001', 'cli-other-try@test.io', 'viewer', 'Tok_Other_Try_0000001') $$,
  '42501', 'not_league_admin', 'the owner of another league cannot invite into this league');

-- 21-23: address and token input
select is(pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'bad address@test.io', 'viewer', 'Tok_Bad_Address_0001'),
  'invalid_email:-', 'an address with a space is a result, not an error');
select is((select count(*)::int from public.league_invitations where email = 'bad address@test.io'), 0,
  'an invalid address leaves no invitation');
select throws_ok($$ select pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-short@test.io', 'viewer', 'short') $$,
  '22023', 'invalid_token_input', 'a token that is not generated by the function is refused');

-- 24-27: already_member and duplicate_pending (case-insensitive)
select is(pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-viewer@test.io', 'viewer', 'Tok_Member_Viewer_01'),
  'already_member:-', 'a current member is not invited again');
select is(pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'CLI-ADMIN@TEST.IO', 'viewer', 'Tok_Member_Admin_01'),
  'already_member:-', 'already_member ignores the case of the address');
select is(pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-invitee@test.io', 'viewer', 'Tok_Dup_Invitee_01'),
  'duplicate_pending:-', 'a live pending invitation for the address is refused');
select is(pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'CLI-INVITEE@TEST.IO', 'viewer', 'Tok_Dup_Invitee_02'),
  'duplicate_pending:-', 'duplicate_pending ignores the case of the address');
select is((select count(*)::int from public.league_invitations where email = 'cli-invitee@test.io' and accepted_at is null and revoked_at is null), 1,
  'still one pending invitation for the invitee');

-- 28-29: an expired pending invitation is revoked, then the new one is created
select ok(pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-expired@test.io', 'viewer', 'Tok_Renewed_Expired_01') like 'created:%',
  'an expired pending invitation does not block a new one');
select is((select count(*)::int from public.league_invitations where email = 'cli-expired@test.io' and revoked_at is not null and accepted_at is null), 1,
  'the expired invitation was revoked');

-- 30-31: the joiner accepts the raw token, so the stored hash is the one accept_league_invitation computes
select ok(pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-joiner@test.io', 'viewer', 'Tok_Owner_Joiner_0001') like 'created:%',
  'an invitation for the joiner is created');
select ok(pg_temp.accept_as('c1000000-0000-0000-0000-000000000006', 'cli-joiner@test.io', 'Tok_Owner_Joiner_0001') like '%"result": "accepted"%',
  'the raw token is accepted by accept_league_invitation (same hash)');

-- 32-33: the rate limit. Savepoint 1: 20 counted attempts in the last hour refuse the 21st, and refused calls are not counted.
savepoint s_rate;
delete from public.league_invitation_attempts where league_id = '11111111-1111-1111-1111-111111111111';
insert into public.league_invitation_attempts (league_id, attempted_at)
  select '11111111-1111-1111-1111-111111111111', now() from generate_series(1, 20);
select throws_ok($$ select pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-limited@test.io', 'viewer', 'Tok_Limited_Invitee_1') $$,
  '42501', 'rate_limited', 'the 21st attempt in the hour is refused');
select is((select count(*)::int from public.league_invitation_attempts where league_id = '11111111-1111-1111-1111-111111111111'), 20,
  'a refused call is not counted (still 20 attempts)');
rollback to savepoint s_rate;
release savepoint s_rate;

-- 34: attempts older than an hour do not count
savepoint s_window;
delete from public.league_invitation_attempts where league_id = '11111111-1111-1111-1111-111111111111';
insert into public.league_invitation_attempts (league_id, attempted_at)
  select '11111111-1111-1111-1111-111111111111', now() - interval '2 hours' from generate_series(1, 20);
select ok(pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-after-window@test.io', 'viewer', 'Tok_After_Window_001') like 'created:%',
  'attempts older than one hour do not count against the limit');
rollback to savepoint s_window;
release savepoint s_window;

-- 35: outcomes that are returned (not raised) are counted: two domain refusals leave two attempt rows
savepoint s_count;
delete from public.league_invitation_attempts where league_id = '11111111-1111-1111-1111-111111111111';
select pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'bad address@test.io', 'viewer', 'Tok_Count_Bad_000001');
select pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-viewer@test.io', 'viewer', 'Tok_Count_Member_01');
select is((select count(*)::int from public.league_invitation_attempts where league_id = '11111111-1111-1111-1111-111111111111'), 2,
  'the two returned outcomes (invalid_email, already_member) each count as an attempt');
rollback to savepoint s_count;
release savepoint s_count;

-- 36-38: atomicity. An outbox insert that fails undoes the invitation row (and the attempt row)
savepoint s_atomic;
create function public.cli_fail_outbox() returns trigger
language plpgsql
as $$
begin
  if new.to_email = 'cli-atomic@test.io' then
    raise exception 'forced outbox failure' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
create trigger cli_fail_outbox before insert on public.email_outbox
  for each row execute function public.cli_fail_outbox();
select throws_ok($$ select pg_temp.call('11111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'cli-atomic@test.io', 'viewer', 'Tok_Atomic_Invitee_1') $$,
  'P0001', 'forced outbox failure', 'a failing enqueue raises');
select is((select count(*)::int from public.league_invitations where email = 'cli-atomic@test.io'), 0,
  'a failed enqueue leaves no invitation row');
select is((select count(*)::int from public.email_outbox where to_email = 'cli-atomic@test.io'), 0,
  'a failed enqueue leaves no outbox row');
rollback to savepoint s_atomic;
release savepoint s_atomic;

-- 39-41: the fixtures' own state after the write tests
select is((select count(*)::int from public.league_invitations where league_id = '11111111-1111-1111-1111-111111111111' and accepted_at is not null), 1,
  'the joiner accepted exactly one invitation in league L');
select is((select role::text from public.league_members where league_id = '11111111-1111-1111-1111-111111111111' and user_id = 'c1000000-0000-0000-0000-000000000006'),
  'viewer', 'the joiner is a viewer after accepting');
select is((select count(*)::int from public.league_invitations where league_id = '22222222-2222-2222-2222-222222222222'), 0,
  'no invitation was created in league M');

-- 42-43: the outbox row of the joiner's invitation exists once
select is((select count(*)::int from public.email_outbox where to_email = 'cli-joiner@test.io' and template = 'league_invitation'), 1,
  'one outbox row for the joiner invitation');
select is((select count(*)::int from public.email_outbox where to_email = 'cli-limited@test.io'), 0,
  'the rate-limited address has no outbox row');

-- 44: S126, a league name with a newline cannot exist, so the invitation e-mail never carries one
select throws_ok($$ update public.leagues set name = 'CLI' || chr(10) || 'L' where id = '11111111-1111-1111-1111-111111111111' $$,
  '23514', null, 'a league name with a newline is refused (S126), so the invitation payload never carries one');

-- the rollback at the end leaves no state behind
select * from finish();
rollback;
