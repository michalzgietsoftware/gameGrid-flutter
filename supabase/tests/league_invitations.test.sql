-- S59: league_invitations (migration 20261215100000) and accept_league_invitation.
-- Covers: RLS per role (owner, admin, viewer, outsider, anon) on the table, column grants (token_hash never
-- readable by clients), constraints and the pending index, the revoke path, the accept RPC outcomes
-- (accepted, invalid_token, revoked, already_accepted, expired, email_mismatch, not_authenticated, case-insensitive
-- e-mail, existing member), anon and authenticated grants (no TRUNCATE, REFERENCES, TRIGGER, no insert or delete).
-- Fixed ids: league L = 1111...; owner O, admin A, viewer V, outsider S (owns league M = 2222...), invitee I,
-- case-user C (JWT e-mail in upper case).
-- Every write runs inside a savepoint and is rolled back; the fixtures are inserted as the superuser.
begin;
create extension if not exists pgtap with schema extensions;
select plan(57);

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

-- 1-2: fixtures
insert into auth.users (id, email, email_confirmed_at) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'inv-owner@test.io', now()),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'inv-admin@test.io', now()),
  ('cccccccc-0000-0000-0000-000000000003', 'inv-viewer@test.io', now()),
  ('dddddddd-0000-0000-0000-000000000004', 'inv-stranger@test.io', now()),
  ('eeeeeeee-0000-0000-0000-000000000005', 'inv-invitee@test.io', now()),
  ('ffffffff-0000-0000-0000-000000000006', 'inv-case@test.io', now());

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, is_public, status) values
  ('11111111-1111-1111-1111-111111111111', 'L', '2026', 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '30 days', 'aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', false, 'PLANNED'),
  ('22222222-2222-2222-2222-222222222222', 'M', '2026', 'dddddddd-0000-0000-0000-000000000004', now() + interval '30 days', 'dddddddd-0000-0000-0000-000000000004', 'dddddddd-0000-0000-0000-000000000004', false, 'PLANNED');

insert into public.league_members (league_id, user_id, role) values
  ('11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-000000000002', 'admin'),
  ('11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-000000000003', 'viewer');

-- invitations in league L: one pending (tok-valid), revoked, expired, accepted, a pending admin invite, a pending
-- invite for the admin's own address (tok-member), and one for the case user (tok-case)
insert into public.league_invitations (league_id, email, role, token_hash, invited_by, expires_at, created_at, accepted_at, revoked_at) values
  ('11111111-1111-1111-1111-111111111111', 'inv-invitee@test.io', 'viewer', pg_temp.h('tok-valid'), 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '7 days', now(), null, null),
  ('11111111-1111-1111-1111-111111111111', 'inv-invitee@test.io', 'viewer', pg_temp.h('tok-revoked'), 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '7 days', now(), null, now()),
  ('11111111-1111-1111-1111-111111111111', 'inv-expired@test.io', 'viewer', pg_temp.h('tok-expired'), 'aaaaaaaa-0000-0000-0000-000000000001', now() - interval '1 hour', now() - interval '2 days', null, null),
  ('11111111-1111-1111-1111-111111111111', 'inv-invitee@test.io', 'viewer', pg_temp.h('tok-accepted'), 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '7 days', now(), now(), null),
  ('11111111-1111-1111-1111-111111111111', 'inv-case@test.io', 'admin', pg_temp.h('tok-case'), 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '7 days', now(), null, null),
  ('11111111-1111-1111-1111-111111111111', 'inv-admin@test.io', 'viewer', pg_temp.h('tok-member'), 'aaaaaaaa-0000-0000-0000-000000000001', now() + interval '7 days', now(), null, null);
-- one invitation in league M (owned by the outsider), same address as the invitee
insert into public.league_invitations (league_id, email, role, token_hash, invited_by, expires_at) values
  ('22222222-2222-2222-2222-222222222222', 'inv-invitee@test.io', 'viewer', pg_temp.h('tok-other-league'), 'dddddddd-0000-0000-0000-000000000004', now() + interval '7 days');

-- 3-6: RLS is on; the table has exactly two policies (select, revoke); RLS on the table only
select ok((select relrowsecurity from pg_class where oid = 'public.league_invitations'::regclass), 'RLS is enabled on league_invitations');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'league_invitations'), 2,
  'two policies: select and revoke (no insert, no delete policy)');
select ok(exists (select 1 from pg_policies where tablename = 'league_invitations' and policyname = 'league_invitations_select' and cmd = 'SELECT'),
  'select policy exists');
select ok(exists (select 1 from pg_policies where tablename = 'league_invitations' and policyname = 'league_invitations_revoke' and cmd = 'UPDATE'),
  'update (revoke) policy exists');

-- 7-14: grants. No API role gets TRUNCATE, REFERENCES or TRIGGER; anon gets nothing; authenticated no write but revoked_at
select ok(not (has_table_privilege('anon', 'public.league_invitations', 'select')
  or has_table_privilege('anon', 'public.league_invitations', 'insert')
  or has_table_privilege('anon', 'public.league_invitations', 'update')
  or has_table_privilege('anon', 'public.league_invitations', 'delete')
  or has_table_privilege('anon', 'public.league_invitations', 'truncate')
  or has_table_privilege('anon', 'public.league_invitations', 'references')
  or has_table_privilege('anon', 'public.league_invitations', 'trigger'))::bool,
  'anon holds no privilege on league_invitations');
select ok(not (has_table_privilege('authenticated', 'public.league_invitations', 'insert')
  or has_table_privilege('authenticated', 'public.league_invitations', 'delete')
  or has_table_privilege('authenticated', 'public.league_invitations', 'truncate')
  or has_table_privilege('authenticated', 'public.league_invitations', 'references')
  or has_table_privilege('authenticated', 'public.league_invitations', 'trigger'))::bool,
  'authenticated has no insert, delete, truncate, references or trigger on the table');
select ok(not has_column_privilege('authenticated', 'public.league_invitations', 'token_hash', 'select'),
  'authenticated cannot read token_hash');
select ok(has_column_privilege('authenticated', 'public.league_invitations', 'email', 'select'),
  'authenticated can read the invited e-mail');
select ok(has_column_privilege('authenticated', 'public.league_invitations', 'revoked_at', 'update'),
  'authenticated can update revoked_at');
select ok(not has_column_privilege('authenticated', 'public.league_invitations', 'accepted_at', 'update')
  and not has_column_privilege('authenticated', 'public.league_invitations', 'token_hash', 'update')
  and not has_column_privilege('authenticated', 'public.league_invitations', 'role', 'update'),
  'authenticated cannot update accepted_at, token_hash or role');
select ok(not has_function_privilege('anon', 'public.accept_league_invitation(text)', 'execute')
  and has_function_privilege('authenticated', 'public.accept_league_invitation(text)', 'execute'),
  'accept_league_invitation: execute for authenticated only');

-- 15-22: constraints (as the superuser)
savepoint s_constraints;
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at)
  values ('11111111-1111-1111-1111-111111111111', 'new@test.io', 'viewer', 'ABC', now() + interval '1 day') $$,
  '23514', null, 'token_hash must be 64 lower-case hex characters');
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at)
  values ('11111111-1111-1111-1111-111111111111', 'new@test.io', 'owner', pg_temp.h('x1'), now() + interval '1 day') $$,
  '23514', null, 'an invitation cannot grant the owner role');
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at)
  values ('11111111-1111-1111-1111-111111111111', 'Upper@test.io', 'viewer', pg_temp.h('x2'), now() + interval '1 day') $$,
  '23514', null, 'e-mail must be lower-case and trimmed');
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at)
  values ('11111111-1111-1111-1111-111111111111', 'bad address@test.io', 'viewer', pg_temp.h('x3'), now() + interval '1 day') $$,
  '23514', null, 'e-mail must match the address rule (no space)');
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at, created_at)
  values ('11111111-1111-1111-1111-111111111111', 'new@test.io', 'viewer', pg_temp.h('x4'), now() - interval '1 day', now()) $$,
  '23514', null, 'expires_at must be after created_at');
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at, accepted_at, revoked_at)
  values ('11111111-1111-1111-1111-111111111111', 'new@test.io', 'viewer', pg_temp.h('x5'), now() + interval '1 day', now(), now()) $$,
  '23514', null, 'an invitation cannot be both accepted and revoked');
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at)
  values ('11111111-1111-1111-1111-111111111111', 'new@test.io', 'viewer', pg_temp.h('tok-valid'), now() + interval '1 day') $$,
  '23505', null, 'token_hash is unique');
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at)
  values ('11111111-1111-1111-1111-111111111111', 'inv-invitee@test.io', 'viewer', pg_temp.h('x6'), now() + interval '1 day') $$,
  '23505', null, 'one pending invitation per league and address');
rollback to savepoint s_constraints;

-- 23: a revoked invitation and a pending one for the same address may coexist (the index covers pending rows only)
select is((select count(*)::int from public.league_invitations
  where league_id = '11111111-1111-1111-1111-111111111111' and email = 'inv-invitee@test.io'), 3,
  'revoked, accepted and pending invitations for one address coexist');

-- 24-33: RLS matrix on the table (rows of league L), as each actor
select is(pg_temp.probe('anon', null, null, 'select count(*)::int from public.league_invitations'),
  'error:42501:permission denied for table league_invitations', 'anon cannot read league_invitations');
select is(pg_temp.probe('authenticated', 'dddddddd-0000-0000-0000-000000000004', 'inv-stranger@test.io',
  'select count(*)::int from public.league_invitations where league_id = ''11111111-1111-1111-1111-111111111111'''),
  'ok:0', 'outsider sees no invitation of league L');
select is(pg_temp.probe('authenticated', 'cccccccc-0000-0000-0000-000000000003', 'inv-viewer@test.io',
  'select count(*)::int from public.league_invitations where league_id = ''11111111-1111-1111-1111-111111111111'''),
  'ok:0', 'viewer sees no invitation of league L');
select is(pg_temp.probe('authenticated', 'bbbbbbbb-0000-0000-0000-000000000002', 'inv-admin@test.io',
  'select count(*)::int from public.league_invitations where league_id = ''11111111-1111-1111-1111-111111111111'''),
  'ok:6', 'admin sees all six invitations of league L');
select is(pg_temp.probe('authenticated', 'aaaaaaaa-0000-0000-0000-000000000001', 'inv-owner@test.io',
  'select count(*)::int from public.league_invitations where league_id = ''11111111-1111-1111-1111-111111111111'''),
  'ok:6', 'owner sees all six invitations of league L');
select is(pg_temp.probe('authenticated', 'aaaaaaaa-0000-0000-0000-000000000001', 'inv-owner@test.io',
  'select count(*)::int from public.league_invitations where league_id = ''22222222-2222-2222-2222-222222222222'''),
  'ok:0', 'owner of L sees no invitation of league M');
select is(pg_temp.probe('authenticated', 'dddddddd-0000-0000-0000-000000000004', 'inv-stranger@test.io',
  'select count(*)::int from public.league_invitations where league_id = ''22222222-2222-2222-2222-222222222222'''),
  'ok:1', 'owner of league M sees its own invitation');
select is(pg_temp.probe('authenticated', 'bbbbbbbb-0000-0000-0000-000000000002', 'inv-admin@test.io',
  'select count(*)::int from public.league_invitations where league_id = ''22222222-2222-2222-2222-222222222222'''),
  'ok:0', 'admin of L sees no invitation of league M');
select is(pg_temp.probe('authenticated', 'aaaaaaaa-0000-0000-0000-000000000001', 'inv-owner@test.io',
  'select token_hash from public.league_invitations limit 1'),
  'error:42501:permission denied for table league_invitations', 'owner cannot read token_hash (column not granted)');
select is(pg_temp.probe('authenticated', 'bbbbbbbb-0000-0000-0000-000000000002', 'inv-admin@test.io',
  'select count(*)::int from public.league_invitations where token_hash = pg_temp.h(''tok-valid'')'),
  'error:42501:permission denied for table league_invitations', 'admin cannot filter on token_hash either');

-- 34-41: writes as the owner, admin, viewer and outsider (savepoints, rolled back)
savepoint s_writes;
select pg_temp.become('authenticated', 'aaaaaaaa-0000-0000-0000-000000000001', 'inv-owner@test.io');
select throws_ok($$ insert into public.league_invitations (league_id, email, role, token_hash, expires_at)
  values ('11111111-1111-1111-1111-111111111111', 'new@test.io', 'viewer', pg_temp.h('x7'), now() + interval '1 day') $$,
  '42501', null, 'the owner cannot insert an invitation directly (no insert grant; S60 writes with service_role)');
select throws_ok($$ delete from public.league_invitations $$, '42501', null,
  'the owner cannot delete an invitation directly');
select throws_ok($$ update public.league_invitations set accepted_at = now() $$, '42501', null,
  'the owner cannot set accepted_at directly');
reset role;
rollback to savepoint s_writes;

savepoint s_revoke;
select pg_temp.become('authenticated', 'bbbbbbbb-0000-0000-0000-000000000002', 'inv-admin@test.io');
update public.league_invitations set revoked_at = now()
 where email = 'inv-invitee@test.io' and accepted_at is null and revoked_at is null;
reset role;
select ok((select revoked_at is not null from public.league_invitations where token_hash = pg_temp.h('tok-valid')),
  'an admin revokes a pending invitation');
rollback to savepoint s_revoke;

savepoint s_revoke_viewer;
select pg_temp.become('authenticated', 'cccccccc-0000-0000-0000-000000000003', 'inv-viewer@test.io');
update public.league_invitations set revoked_at = now()
 where email = 'inv-invitee@test.io' and accepted_at is null and revoked_at is null;
reset role;
select ok((select revoked_at is null from public.league_invitations where token_hash = pg_temp.h('tok-valid')),
  'a viewer cannot revoke (the update affects no row)');
rollback to savepoint s_revoke_viewer;

savepoint s_revoke_stranger;
select pg_temp.become('authenticated', 'dddddddd-0000-0000-0000-000000000004', 'inv-stranger@test.io');
update public.league_invitations set revoked_at = now()
 where email = 'inv-invitee@test.io' and accepted_at is null and revoked_at is null;
reset role;
select ok((select revoked_at is null from public.league_invitations where token_hash = pg_temp.h('tok-valid')),
  'an outsider cannot revoke an invitation of league L');
rollback to savepoint s_revoke_stranger;

savepoint s_revoke_accepted;
select pg_temp.become('authenticated', 'aaaaaaaa-0000-0000-0000-000000000001', 'inv-owner@test.io');
update public.league_invitations set revoked_at = now()
 where email = 'inv-invitee@test.io' and accepted_at is not null;
reset role;
select ok((select revoked_at is null from public.league_invitations where token_hash = pg_temp.h('tok-accepted')),
  'an accepted invitation cannot be revoked');
rollback to savepoint s_revoke_accepted;

-- 42-59: accept_league_invitation, in the order the RPC checks its refusals
select is(pg_temp.probe('anon', null, null, 'public.accept_league_invitation(''tok-valid'')::text'),
  'error:42501:permission denied for function accept_league_invitation', 'anon cannot call accept_league_invitation');
select is(pg_temp.probe('authenticated', null, null, 'public.accept_league_invitation(''tok-valid'')::text'),
  'error:42501:not_authenticated', 'a call without a user is refused (not_authenticated)');
select ok((pg_temp.probe('authenticated', 'dddddddd-0000-0000-0000-000000000004', 'inv-stranger@test.io',
  'public.accept_league_invitation(''tok-valid'')::text')) like 'ok:%"error": "email_mismatch"%', 'a wrong e-mail is refused (email_mismatch)');
select ok((select accepted_at is null from public.league_invitations where token_hash = pg_temp.h('tok-valid')),
  'a refused accept changes nothing (tok-valid still pending)');
select ok((pg_temp.probe('authenticated', 'eeeeeeee-0000-0000-0000-000000000005', 'inv-invitee@test.io',
  'public.accept_league_invitation(''nope'')::text')) like 'ok:%"error": "invalid_token"%', 'an unknown token is refused (invalid_token)');
select ok((pg_temp.probe('authenticated', 'eeeeeeee-0000-0000-0000-000000000005', 'inv-invitee@test.io',
  'public.accept_league_invitation(null)::text')) like 'ok:%"error": "invalid_token"%', 'a null token is refused (invalid_token)');
select ok((pg_temp.probe('authenticated', 'eeeeeeee-0000-0000-0000-000000000005', 'inv-invitee@test.io',
  'public.accept_league_invitation(''tok-revoked'')::text')) like 'ok:%"error": "revoked"%', 'a revoked invitation is refused (revoked)');
select ok((pg_temp.probe('authenticated', 'eeeeeeee-0000-0000-0000-000000000005', 'inv-invitee@test.io',
  'public.accept_league_invitation(''tok-expired'')::text')) like 'ok:%"error": "expired"%', 'an expired invitation is refused (expired)');
select ok((pg_temp.probe('authenticated', 'eeeeeeee-0000-0000-0000-000000000005', 'inv-invitee@test.io',
  'public.accept_league_invitation(''tok-accepted'')::text')) like 'ok:%"error": "already_accepted"%', 'an invitation accepted earlier is refused (already_accepted)');
select ok((pg_temp.probe('authenticated', 'eeeeeeee-0000-0000-0000-000000000005', 'inv-invitee@test.io',
  'public.accept_league_invitation(''tok-valid'')::text')) like 'ok:%"result": "accepted"%', 'the invitee accepts a pending invitation (accepted)');
select ok((pg_temp.probe('authenticated', 'eeeeeeee-0000-0000-0000-000000000005', 'inv-invitee@test.io',
  'public.accept_league_invitation(''tok-valid'')::text')) like 'ok:%"error": "already_accepted"%', 'accepting the same token twice returns already_accepted');
select is((select role::text from public.league_members where league_id = '11111111-1111-1111-1111-111111111111' and user_id = 'eeeeeeee-0000-0000-0000-000000000005'),
  'viewer', 'the accepted invitation created a viewer membership');
select is((select count(*)::int from public.league_members where league_id = '11111111-1111-1111-1111-111111111111' and user_id = 'eeeeeeee-0000-0000-0000-000000000005'), 1,
  'one membership row for the invitee (no duplicate)');
select ok((pg_temp.probe('authenticated', 'ffffffff-0000-0000-0000-000000000006', 'INV-CASE@test.io',
  'public.accept_league_invitation(''tok-case'')::text')) like 'ok:%"result": "accepted"%', 'the e-mail match ignores case in the JWT (accepted)');
select is((select role::text from public.league_members where league_id = '11111111-1111-1111-1111-111111111111' and user_id = 'ffffffff-0000-0000-0000-000000000006'),
  'admin', 'the case user gets the admin role from the invitation');
select ok((pg_temp.probe('authenticated', 'bbbbbbbb-0000-0000-0000-000000000002', 'inv-admin@test.io',
  'public.accept_league_invitation(''tok-member'')::text')) like 'ok:%"result": "accepted"%', 'an existing member accepting consumes the invitation (accepted)');
select is((select role::text from public.league_members where league_id = '11111111-1111-1111-1111-111111111111' and user_id = 'bbbbbbbb-0000-0000-0000-000000000002'),
  'admin', 'an existing member keeps its role (admin stays admin, the invitation said viewer)');
select is((select count(*)::int from public.league_invitations where accepted_at is not null and league_id = '11111111-1111-1111-1111-111111111111'), 4,
  'accepted rows: the fixture tok-accepted and the three accepted in this test');
select is((select count(*)::int from public.league_members where league_id = '11111111-1111-1111-1111-111111111111'), 5,
  'league L has owner, admin, viewer and the two new members');
select ok(not exists (select 1 from public.league_members where league_id = '22222222-2222-2222-2222-222222222222' and user_id = 'eeeeeeee-0000-0000-0000-000000000005'),
  'the invitee is not a member of league M (same address, other league, no invitation used there)');

-- the rollback at the end leaves no state behind
select * from finish();
rollback;
