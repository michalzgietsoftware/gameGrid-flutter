-- S140: team invitation entry. Migration 20261228120000_team_invitation_entry.sql.
-- Catalogue and column privileges, add_team_with_link_request (role, PLANNED, name rules, duplicate name, profile,
-- refused request leaves no entry, manager path, no-manager path), cancel (PLANNED entry removed, entry used by a
-- match kept, typed-by-name entry kept, STARTED league kept), decline and renew (manager, mark only for an added
-- entry in a PLANNED league, renew by admin, viewer refused, STARTED league refused), start conditions, schedule
-- generation (declined refused with team_declined, declined entries deleted), league status trigger (manual
-- transition as the owner, cron, match trigger; other leagues untouched; entry used by a match kept).
-- Users: O owner, A admin, V viewer, S stranger, M manager of profile PM, X creator of profile PF (deleted).
-- Ids: users b1000000-...-00000000000X, leagues b2000000-...-00000000000X, profiles b3000000-...-00000000000X.
-- Team names are unique in this file and are looked up with s140_team(name). Everything rolls back.
begin;
create extension if not exists pgtap with schema extensions;
select plan(99);

create function pg_temp.as_user(p_uid uuid)
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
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

-- lookups that bypass RLS (test only; rolled back with the transaction)
create function public.s140_team(p_name text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select t.id from public.teams t where t.name = p_name;
$$;

create function public.s140_req(p_name text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select r.id
  from public.team_link_requests r
  join public.teams t on t.id = r.team_id
  where t.name = p_name
  order by (r.status = 'pending') desc, r.created_at desc
  limit 1;
$$;

--
-- 0. catalogue: columns, helper, RPC grants, column privileges
--
select has_column('public', 'teams', 'added_for_link', 'teams.added_for_link exists');
select has_column('public', 'teams', 'link_declined_at', 'teams.link_declined_at exists');
select is((select column_default from information_schema.columns
           where table_schema = 'public' and table_name = 'teams' and column_name = 'added_for_link'),
  'false', 'added_for_link defaults to false');
select col_not_null('public', 'teams', 'added_for_link', 'added_for_link is not null');
select ok(to_regprocedure('public.team_is_declined(public.teams)') is not null
  and not has_function_privilege('anon', 'public.team_is_declined(public.teams)', 'execute'),
  'team_is_declined exists and anon cannot execute it');
select ok(exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'add_team_with_link_request' and p.prosecdef
    and coalesce(p.proconfig, '{}') @> array['search_path=""']),
  'add_team_with_link_request is security definer with an empty search_path');
select ok(has_function_privilege('authenticated', 'public.add_team_with_link_request(uuid,text,uuid)', 'execute')
  and not has_function_privilege('anon', 'public.add_team_with_link_request(uuid,text,uuid)', 'execute')
  and not exists (
    select 1 from pg_proc p, aclexplode(p.proacl) a
    where p.oid = 'public.add_team_with_link_request(uuid,text,uuid)'::regprocedure and a.grantee = 0),
  'add_team_with_link_request: authenticated executes, anon and PUBLIC do not');
select ok(not exists (
    select 1
    from unnest(array['anon', 'authenticated']) as r(rol),
         unnest(array['added_for_link', 'link_declined_at']) as c(col),
         unnest(array['INSERT', 'UPDATE']) as p(priv)
    where has_column_privilege(r.rol, 'public.teams', c.col, p.priv)),
  'anon and authenticated cannot INSERT or UPDATE added_for_link or link_declined_at (column privileges)');
select ok(has_column_privilege('authenticated', 'public.teams', 'added_for_link', 'SELECT')
  and has_column_privilege('authenticated', 'public.teams', 'link_declined_at', 'SELECT')
  and has_column_privilege('anon', 'public.teams', 'added_for_link', 'SELECT')
  and has_column_privilege('anon', 'public.teams', 'link_declined_at', 'SELECT'),
  'the two new columns stay readable for anon and authenticated (SELECT is not column-listed)');
select ok(has_column_privilege('authenticated', 'public.teams', 'name', 'INSERT')
  and has_column_privilege('authenticated', 'public.teams', 'name', 'UPDATE')
  and has_column_privilege('authenticated', 'public.teams', 'logo_url', 'UPDATE')
  and has_column_privilege('anon', 'public.teams', 'name', 'UPDATE')
  and not has_table_privilege('anon', 'public.teams', 'INSERT')
  and not has_table_privilege('anon', 'public.teams', 'UPDATE'),
  'clients keep writing name and logo_url (anon too, RLS decides); no table-level insert or update for anon');

--
-- 1. fixtures (as postgres)
--
insert into auth.users (id, email, email_confirmed_at) values
  ('b1000000-0000-0000-0000-000000000001', 's140-owner@test.io', now()),
  ('b1000000-0000-0000-0000-000000000002', 's140-admin@test.io', now()),
  ('b1000000-0000-0000-0000-000000000003', 's140-viewer@test.io', now()),
  ('b1000000-0000-0000-0000-000000000004', 's140-stranger@test.io', now()),
  ('b1000000-0000-0000-0000-000000000005', 's140-manager@test.io', now()),
  ('b1000000-0000-0000-0000-000000000006', 's140-creator@test.io', now());

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, status) values
  ('b2000000-0000-0000-0000-000000000001', 'S140 one', '2027', 'b1000000-0000-0000-0000-000000000001', now() + interval '30 days', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'PLANNED'),
  ('b2000000-0000-0000-0000-000000000002', 'S140 two', '2027', 'b1000000-0000-0000-0000-000000000001', now() + interval '30 days', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'PLANNED'),
  ('b2000000-0000-0000-0000-000000000003', 'S140 three', '2027', 'b1000000-0000-0000-0000-000000000001', now() + interval '30 days', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'PLANNED'),
  ('b2000000-0000-0000-0000-000000000004', 'S140 four', '2027', 'b1000000-0000-0000-0000-000000000001', now() + interval '30 days', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'PLANNED'),
  ('b2000000-0000-0000-0000-000000000005', 'S140 five', '2027', 'b1000000-0000-0000-0000-000000000001', now() + interval '30 days', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'PLANNED'),
  ('b2000000-0000-0000-0000-000000000006', 'S140 six', '2027', 'b1000000-0000-0000-0000-000000000001', now() + interval '30 days', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'PLANNED'),
  ('b2000000-0000-0000-0000-000000000007', 'S140 seven', '2027', 'b1000000-0000-0000-0000-000000000001', now() + interval '30 days', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'PLANNED'),
  ('b2000000-0000-0000-0000-000000000008', 'S140 eight', '2027', 'b1000000-0000-0000-0000-000000000001', now() + interval '30 days', 'b1000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000001', 'PLANNED');

insert into public.league_members (league_id, user_id, role) values
  ('b2000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000002', 'admin'),
  ('b2000000-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-000000000003', 'viewer'),
  ('b2000000-0000-0000-0000-000000000002', 'b1000000-0000-0000-0000-000000000002', 'admin');

-- PM is managed by M (its creator, the owner row); PF is created by X, whose account is deleted below (no manager)
insert into public.team_profiles (id, name, city, is_public, declaration_version, created_by) values
  ('b3000000-0000-0000-0000-000000000001', 'S140 Managed club', 'Warszawa', false, 'team-declaration-2027-01', 'b1000000-0000-0000-0000-000000000005'),
  ('b3000000-0000-0000-0000-000000000002', 'S140 Free club', null, false, 'team-declaration-2027-01', 'b1000000-0000-0000-0000-000000000006');
delete from auth.users where id = 'b1000000-0000-0000-0000-000000000006';

-- plain entries (typed by name) in league one, and two in league two
insert into public.teams (league_id, name) values
  ('b2000000-0000-0000-0000-000000000001', 'Existing'),
  ('b2000000-0000-0000-0000-000000000001', 'Typed entry'),
  ('b2000000-0000-0000-0000-000000000001', 'Typed decline');

--
-- 2. add_team_with_link_request
--
select pg_temp.as_user('b1000000-0000-0000-0000-000000000004');
select throws_ok($$ select * from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000001', 'Stranger entry', 'b3000000-0000-0000-0000-000000000001') $$,
  '42501', 'not_league_admin', 'a stranger cannot add an entry with a request (not_league_admin)');
select pg_temp.as_postgres();

select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select throws_ok($$ select * from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000001', '   ', 'b3000000-0000-0000-0000-000000000001') $$,
  'P0001', 'team_name_required', 'an empty name is refused (team_name_required)');
select throws_ok($$ select * from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000001', repeat('x', 101), 'b3000000-0000-0000-0000-000000000001') $$,
  'P0001', 'team_name_too_long', 'a name of 101 characters is refused (team_name_too_long)');
select throws_ok($$ select * from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000001', '  Existing  ', 'b3000000-0000-0000-0000-000000000001') $$,
  'P0001', 'duplicate_team_name', 'a trimmed name used in the league is refused (duplicate_team_name)');
select throws_ok($$ select * from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000001', 'Ghost entry', 'b3000000-0000-0000-0000-00000000ffff') $$,
  'P0001', 'team_profile_not_found', 'an unknown profile is refused (team_profile_not_found)');
select pg_temp.as_postgres();
select is((select count(*)::int from public.teams where name in ('Stranger entry', 'Ghost entry')), 0,
  'refused adds leave no entry (the request failed, the entry was rolled back)');

select pg_temp.as_user('b1000000-0000-0000-0000-000000000002');
select is((select status from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000001', 'Cancel entry', 'b3000000-0000-0000-0000-000000000001')),
  'pending', 'an admin adds an entry for a managed profile: the request is pending');
select is((select status from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000001', 'Used entry', 'b3000000-0000-0000-0000-000000000001')),
  'pending', 'a second entry for the same profile: pending');
select is((select status from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000001', 'Free entry', 'b3000000-0000-0000-0000-000000000002')),
  'accepted', 'a profile without managers: the request is accepted at once');
select pg_temp.as_postgres();
select is((select added_for_link from public.teams where name = 'Cancel entry'), true,
  'the managed entry is added_for_link');
select is((select count(*)::int from public.team_link_requests r join public.teams t on t.id = r.team_id
  where t.name = 'Cancel entry' and r.status = 'pending'), 1, 'the managed entry has one pending request');
select is((select team_profile_id from public.teams where name = 'Free entry'), 'b3000000-0000-0000-0000-000000000002'::uuid,
  'the no-manager entry is linked at once');
select is((select added_for_link from public.teams where name = 'Free entry'), false,
  'the no-manager entry is no longer added_for_link (the flag is cleared)');

select pg_temp.as_user('b1000000-0000-0000-0000-000000000002');
select is((select status from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000001', 'Accept entry', 'b3000000-0000-0000-0000-000000000001')),
  'pending', 'an entry for the accept case (PLANNED league) is pending');
select is((select status from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000002', 'L2 accept', 'b3000000-0000-0000-0000-000000000001')),
  'pending', 'an entry for the accept case (league two, PLANNED then STARTED) is pending');
select pg_temp.as_postgres();

-- L2 entries while PLANNED, then L2 leaves PLANNED (STARTED) for the not-PLANNED cases
select pg_temp.as_user('b1000000-0000-0000-0000-000000000002');
select is((select status from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000002', 'L2 pending', 'b3000000-0000-0000-0000-000000000001')),
  'pending', 'league two: an entry added while PLANNED is pending');
select is((select status from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000002', 'L2 decline', 'b3000000-0000-0000-0000-000000000001')),
  'pending', 'league two: a second entry is pending');
select pg_temp.as_postgres();
update public.leagues set status = 'STARTED' where id = 'b2000000-0000-0000-0000-000000000002';

select pg_temp.as_user('b1000000-0000-0000-0000-000000000002');
select throws_ok($$ select * from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000002', 'L2 late', 'b3000000-0000-0000-0000-000000000001') $$,
  '42501', 'league_not_planned', 'an entry with a request cannot be added to a STARTED league (league_not_planned)');
select pg_temp.as_postgres();

-- the request of a typed-by-name entry, sent as the old way (request_team_link)
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select is((select status from public.request_team_link(public.s140_team('Typed entry'), 'b3000000-0000-0000-0000-000000000001')),
  'pending', 'a typed-by-name entry gets a pending request (request_team_link, unchanged)');
select is((select status from public.request_team_link(public.s140_team('Typed decline'), 'b3000000-0000-0000-0000-000000000001')),
  'pending', 'a second typed-by-name entry gets a pending request');
select pg_temp.as_postgres();

--
-- 3. cancel (revoke_team_link_request)
--
select pg_temp.as_user('b1000000-0000-0000-0000-000000000003');
select throws_ok($$ select * from public.revoke_team_link_request(public.s140_req('Cancel entry')) $$,
  '42501', 'not_league_admin', 'a viewer cannot cancel an invitation (not_league_admin)');
select pg_temp.as_postgres();

-- a match uses 'Used entry': its cancel keeps the entry
select pg_temp.as_postgres();
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status) values
  ('b2000000-0000-0000-0000-000000000001', public.s140_team('Existing'), public.s140_team('Used entry'), now() + interval '7 days', 'SCHEDULED');

select pg_temp.as_user('b1000000-0000-0000-0000-000000000002');
select is((select status from public.revoke_team_link_request(public.s140_req('Cancel entry'))), 'revoked',
  'the admin cancels the invitation of an added entry: status revoked');
select pg_temp.as_postgres();
select is((select count(*)::int from public.teams where name = 'Cancel entry'), 0,
  'cancel in a PLANNED league removes the added entry');
select is((select count(*)::int from public.team_link_requests r where r.team_id = public.s140_team('Cancel entry')), 0,
  'the request of the removed entry goes with it');

select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select is((select status from public.revoke_team_link_request(public.s140_req('Used entry'))), 'revoked',
  'the owner cancels the invitation of an entry a match uses: status revoked');
select pg_temp.as_postgres();
select is((select count(*)::int from public.teams where name = 'Used entry'), 1,
  'an added entry that a match uses is kept (unlinked)');
select is((select added_for_link from public.teams where name = 'Used entry'), true,
  'the kept entry is still added_for_link');

select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select is((select status from public.revoke_team_link_request(public.s140_req('Typed entry'))), 'revoked',
  'cancel of a typed-by-name entry: status revoked');
select pg_temp.as_postgres();
select is((select count(*)::int from public.teams where name = 'Typed entry'), 1,
  'a typed-by-name entry is kept on cancel (old behaviour)');
select is((select team_profile_id from public.teams where name = 'Typed entry'), null::uuid,
  'the typed-by-name entry stays unlinked');

select pg_temp.as_user('b1000000-0000-0000-0000-000000000002');
select is((select status from public.revoke_team_link_request(public.s140_req('L2 pending'))), 'revoked',
  'cancel in a STARTED league: status revoked');
select pg_temp.as_postgres();
select is((select count(*)::int from public.teams where name = 'L2 pending'), 1,
  'cancel in a STARTED league keeps the added entry (old behaviour)');

--
-- 4. decline and renew (respond_team_link, request_team_link)
--
select pg_temp.as_user('b1000000-0000-0000-0000-000000000002');
select is((select status from public.add_team_with_link_request('b2000000-0000-0000-0000-000000000001', 'Decline entry', 'b3000000-0000-0000-0000-000000000001')),
  'pending', 'an entry for the decline case is pending');
select pg_temp.as_postgres();

select pg_temp.as_user('b1000000-0000-0000-0000-000000000005');
select is((select status from public.respond_team_link(public.s140_req('Decline entry'), false)), 'declined',
  'the manager declines the invitation');
select is((select status from public.respond_team_link(public.s140_req('Typed decline'), false)), 'declined',
  'the manager declines a typed-by-name entry');
select is((select status from public.respond_team_link(public.s140_req('L2 decline'), false)), 'declined',
  'the manager declines an added entry of a STARTED league');
select pg_temp.as_postgres();
select ok((select link_declined_at is not null from public.teams where name = 'Decline entry'),
  'a declined added entry is marked (link_declined_at set)');
select is((select count(*)::int from public.teams where name = 'Decline entry'), 1,
  'a declined added entry is kept');
select is((select link_declined_at from public.teams where name = 'Typed decline'), null::timestamptz,
  'a declined typed-by-name entry is not marked');
select is((select link_declined_at from public.teams where name = 'L2 decline'), null::timestamptz,
  'a declined added entry of a STARTED league is not marked (old behaviour)');
select is((select count(*)::int from public.teams where name = 'L2 decline'), 1,
  'and it is kept');

select pg_temp.as_user('b1000000-0000-0000-0000-000000000003');
select throws_ok($$ select * from public.request_team_link(public.s140_team('Decline entry'), 'b3000000-0000-0000-0000-000000000001') $$,
  '42501', 'not_league_admin', 'a viewer cannot renew an invitation (not_league_admin)');
select pg_temp.as_postgres();

select pg_temp.as_user('b1000000-0000-0000-0000-000000000002');
select throws_ok($$ select * from public.request_team_link(public.s140_team('Decline entry'), 'b3000000-0000-0000-0000-000000000002') $$,
  'P0001', 'team_profile_mismatch', 'renew for another profile is refused (team_profile_mismatch)');
select pg_temp.as_postgres();
select is((select link_declined_at is not null from public.teams where name = 'Decline entry'), true,
  'the refused renew leaves the decline mark in place');
select pg_temp.as_user('b1000000-0000-0000-0000-000000000002');
select is((select status from public.request_team_link(public.s140_team('Decline entry'), 'b3000000-0000-0000-0000-000000000001')),
  'pending', 'the admin renews the invitation: a pending request');
select pg_temp.as_postgres();
select is((select link_declined_at from public.teams where name = 'Decline entry'), null::timestamptz,
  'renew clears link_declined_at');
select is((select count(*)::int from public.team_link_requests r join public.teams t on t.id = r.team_id
  where t.name = 'Decline entry' and r.status = 'pending'), 1, 'renew leaves one pending request');
select pg_temp.as_user('b1000000-0000-0000-0000-000000000005');
select is((select status from public.respond_team_link(public.s140_req('Accept entry'), true)), 'accepted',
  'the manager accepts an added entry of a PLANNED league: accepted');
select is((select status from public.respond_team_link(public.s140_req('L2 accept'), true)), 'accepted',
  'the manager accepts an added entry of a STARTED league: accepted (the link guard exempts the flag)');
select pg_temp.as_postgres();
select is((select added_for_link from public.teams where name = 'Accept entry'), false,
  'accept clears added_for_link on a PLANNED entry');
select is((select team_profile_id from public.teams where name = 'Accept entry'), 'b3000000-0000-0000-0000-000000000001'::uuid,
  'accept links the entry to the profile');
select is((select added_for_link from public.teams where name = 'L2 accept'), false,
  'accept clears added_for_link on a STARTED league entry');
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select lives_ok($$ select public.unlink_team(public.s140_team('Accept entry')) $$,
  'the owner unlinks the accepted entry');
select is((select status from public.request_team_link(public.s140_team('Accept entry'), 'b3000000-0000-0000-0000-000000000001')), 'pending',
  'after the unlink a new request is pending');
select is((select status from public.revoke_team_link_request(public.s140_req('Accept entry'))), 'revoked',
  'the owner cancels that new request');
select pg_temp.as_postgres();
select is((select count(*)::int from public.teams where name = 'Accept entry'), 1,
  'an accepted entry is an ordinary entry: cancel keeps it (no added flag)');

select ok(not public.team_is_declined((select t from public.teams t where t.name = 'Decline entry')),
  'a renewed entry is not declined');

--
-- 5. start conditions and the schedule (league three: four teams and a declined one; league seven: three and a declined one)
--
insert into public.teams (league_id, name) values
  ('b2000000-0000-0000-0000-000000000003', 'G1'), ('b2000000-0000-0000-0000-000000000003', 'G2'),
  ('b2000000-0000-0000-0000-000000000003', 'G3'), ('b2000000-0000-0000-0000-000000000003', 'G4');
insert into public.teams (league_id, name, added_for_link, link_declined_at) values
  ('b2000000-0000-0000-0000-000000000003', 'G5 declined', true, now());
insert into public.teams (league_id, name) values
  ('b2000000-0000-0000-0000-000000000007', 'H1'), ('b2000000-0000-0000-0000-000000000007', 'H2'),
  ('b2000000-0000-0000-0000-000000000007', 'H3');
insert into public.teams (league_id, name, added_for_link, link_declined_at) values
  ('b2000000-0000-0000-0000-000000000007', 'H4 declined', true, now());
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status) values
  ('b2000000-0000-0000-0000-000000000007', public.s140_team('H1'), public.s140_team('H2'), now() + interval '7 days', 'SCHEDULED');

select is(public.league_start_conditions_met('b2000000-0000-0000-0000-000000000007'), false,
  'start conditions: three teams and a declined one do not reach four');
insert into public.teams (league_id, name) values ('b2000000-0000-0000-0000-000000000007', 'H5');
select is(public.league_start_conditions_met('b2000000-0000-0000-0000-000000000007'), true,
  'start conditions: four teams that are not declined meet the minimum');
select is(public.league_start_conditions_met('b2000000-0000-0000-0000-000000000003'), false,
  'start conditions: no match yet (league three)');

select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select throws_ok($$ select * from public.generate_league_schedule('b2000000-0000-0000-0000-000000000003',
    jsonb_build_array(jsonb_build_object('home_team_id', public.s140_team('G1'), 'away_team_id', public.s140_team('G5 declined'), 'scheduled_at', '2027-03-02T10:00:00Z'))) $$,
  'P0001', 'team_declined', 'a schedule with a declined entry is refused (team_declined)');
select pg_temp.as_postgres();
select is((select count(*)::int from public.teams where name = 'G5 declined'), 1,
  'the refused schedule deletes nothing: the declined entry stays');

select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select is((select matches_created from public.generate_league_schedule('b2000000-0000-0000-0000-000000000003',
    jsonb_build_array(jsonb_build_object('home_team_id', public.s140_team('G1'), 'away_team_id', public.s140_team('G2'), 'scheduled_at', '2027-03-01T10:00:00Z')))),
  1, 'a schedule of teams that are not declined is generated');
select is((select success from public.generate_league_schedule('b2000000-0000-0000-0000-000000000003',
    jsonb_build_array(jsonb_build_object('home_team_id', public.s140_team('G3'), 'away_team_id', public.s140_team('G4'), 'scheduled_at', '2027-03-01T12:00:00Z')))),
  true, 'the schedule call reports success');
select pg_temp.as_postgres();
select is((select count(*)::int from public.teams where name = 'G5 declined'), 0,
  'generating the schedule deletes the declined entry');
select is((select count(*)::int from public.teams where name in ('G1', 'G2', 'G3', 'G4')), 4,
  'the teams that are not declined stay');

--
-- 6. the league status trigger (manual transition, cron, match trigger)
--
-- six: manual transition by the owner (authenticated, RLS): the declined entry goes, the others stay
insert into public.teams (league_id, name) values
  ('b2000000-0000-0000-0000-000000000006', 'F1'), ('b2000000-0000-0000-0000-000000000006', 'F2'),
  ('b2000000-0000-0000-0000-000000000006', 'F3'), ('b2000000-0000-0000-0000-000000000006', 'F4');
insert into public.teams (league_id, name, added_for_link, link_declined_at) values
  ('b2000000-0000-0000-0000-000000000006', 'F5 declined', true, now());
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select lives_ok($$ update public.leagues set status = 'STARTED' where id = 'b2000000-0000-0000-0000-000000000006' $$,
  'the owner moves a PLANNED league to STARTED');
select pg_temp.as_postgres();
select is((select count(*)::int from public.teams where name = 'F5 declined'), 0,
  'manual transition: the declined entry is deleted');
select is((select count(*)::int from public.teams where name in ('F1', 'F2', 'F3', 'F4')), 4,
  'manual transition: the other entries are not touched');

-- four: match trigger. Start date in the future first; the last match moves the league once the date is reached.
insert into public.teams (league_id, name) values
  ('b2000000-0000-0000-0000-000000000004', 'M1'), ('b2000000-0000-0000-0000-000000000004', 'M2'),
  ('b2000000-0000-0000-0000-000000000004', 'M3'), ('b2000000-0000-0000-0000-000000000004', 'M4');
insert into public.teams (league_id, name, added_for_link, link_declined_at) values
  ('b2000000-0000-0000-0000-000000000004', 'M5 declined', true, now());
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status) values
  ('b2000000-0000-0000-0000-000000000004', public.s140_team('M1'), public.s140_team('M2'), now() + interval '7 days', 'SCHEDULED');
update public.leagues set start_date = (current_date - 1)::timestamptz where id = 'b2000000-0000-0000-0000-000000000004';
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status) values
  ('b2000000-0000-0000-0000-000000000004', public.s140_team('M3'), public.s140_team('M4'), now() + interval '8 days', 'SCHEDULED');
select is((select status::text from public.leagues where id = 'b2000000-0000-0000-0000-000000000004'), 'STARTED',
  'match trigger: the league starts with the match');
select is((select count(*)::int from public.teams where name = 'M5 declined'), 0,
  'match trigger: the declined entry is deleted');
select is((select count(*)::int from public.teams where name in ('M1', 'M2', 'M3', 'M4')), 4,
  'match trigger: the other entries are not touched');

-- five: cron
insert into public.teams (league_id, name) values
  ('b2000000-0000-0000-0000-000000000005', 'C1'), ('b2000000-0000-0000-0000-000000000005', 'C2'),
  ('b2000000-0000-0000-0000-000000000005', 'C3'), ('b2000000-0000-0000-0000-000000000005', 'C4');
insert into public.teams (league_id, name, added_for_link, link_declined_at) values
  ('b2000000-0000-0000-0000-000000000005', 'C5 declined', true, now());
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status) values
  ('b2000000-0000-0000-0000-000000000005', public.s140_team('C1'), public.s140_team('C2'), now() + interval '7 days', 'SCHEDULED');
update public.leagues set start_date = (current_date - 1)::timestamptz where id = 'b2000000-0000-0000-0000-000000000005';
select lives_ok($$ select public.transition_planned_leagues_to_started() $$, 'the cron job runs');
select is((select status::text from public.leagues where id = 'b2000000-0000-0000-0000-000000000005'), 'STARTED',
  'cron: the league starts (conditions met without the declined entry)');
select is((select count(*)::int from public.teams where name = 'C5 declined'), 0,
  'cron: the declined entry is deleted');
select is((select count(*)::int from public.teams where name in ('C1', 'C2', 'C3', 'C4')), 4,
  'cron: the other entries are not touched');

-- eight: a declined entry that a match uses is kept when the league starts (matches restrict the delete)
insert into public.teams (league_id, name) values
  ('b2000000-0000-0000-0000-000000000008', 'R1'), ('b2000000-0000-0000-0000-000000000008', 'R2'),
  ('b2000000-0000-0000-0000-000000000008', 'R3'), ('b2000000-0000-0000-0000-000000000008', 'R4');
insert into public.teams (league_id, name, added_for_link, link_declined_at) values
  ('b2000000-0000-0000-0000-000000000008', 'R5 declined', true, now());
insert into public.matches (league_id, home_team_id, away_team_id, scheduled_at, status) values
  ('b2000000-0000-0000-0000-000000000008', public.s140_team('R1'), public.s140_team('R5 declined'), now() + interval '7 days', 'SCHEDULED');
update public.leagues set start_date = (current_date - 1)::timestamptz where id = 'b2000000-0000-0000-0000-000000000008';
select lives_ok($$ select public.transition_planned_leagues_to_started() $$, 'the cron runs with a declined entry that a match uses');
select is((select status::text from public.leagues where id = 'b2000000-0000-0000-0000-000000000008'), 'STARTED',
  'the league starts; the declined entry a match uses does not block the transition');
select is((select count(*)::int from public.teams where name = 'R5 declined'), 1,
  'a declined entry that a match uses is kept');

-- the generator in a STARTED league: the declined entry only the old SCHEDULED match used must not block it
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select is((select success from public.generate_league_schedule('b2000000-0000-0000-0000-000000000008',
    jsonb_build_array(jsonb_build_object('home_team_id', public.s140_team('R1'), 'away_team_id', public.s140_team('R2'), 'scheduled_at', '2027-04-01T10:00:00Z')))),
  true, 'regenerate a STARTED league: success (the declined entry is no longer used by a match)');
select is((select success from public.generate_league_schedule('b2000000-0000-0000-0000-000000000008',
    jsonb_build_array(jsonb_build_object('home_team_id', public.s140_team('R1'), 'away_team_id', public.s140_team('R5 declined'), 'scheduled_at', '2027-04-02T10:00:00Z')))),
  true, 'a STARTED league does not refuse a declined team the client sends (team_declined is a PLANNED rule)');
select pg_temp.as_postgres();
select is((select count(*)::int from public.teams where name = 'R5 declined'), 1,
  'a STARTED league keeps its declined entry: the generator deletes declined entries only while PLANNED');

select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select throws_ok($$ select * from public.request_team_link(public.s140_team('R5 declined'), 'b3000000-0000-0000-0000-000000000001') $$,
  '42501', 'league_not_planned', 'renew in a STARTED league is refused (league_not_planned)');
select pg_temp.as_postgres();

-- the declined entries of league one are not touched by the transitions of the other leagues
select is((select count(*)::int from public.teams where name = 'Decline entry' and link_declined_at is null), 1,
  'the renewed entry of league one is untouched by the other leagues transitions');
select is((select status::text from public.leagues where id = 'b2000000-0000-0000-0000-000000000001'), 'PLANNED',
  'league one is still PLANNED');

--
-- 7. column privileges as the owner: the client cannot write the two columns
--
select pg_temp.as_user('b1000000-0000-0000-0000-000000000001');
select throws_ok($$ insert into public.teams (league_id, name, added_for_link) values ('b2000000-0000-0000-0000-000000000001', 'Sneaky', true) $$,
  '42501', null, 'a client insert with added_for_link is refused (column privilege)');
select throws_ok($$ update public.teams set added_for_link = false where name = 'Typed entry' $$,
  '42501', null, 'a client update of added_for_link is refused (column privilege)');
select throws_ok($$ update public.teams set link_declined_at = null where name = 'Decline entry' $$,
  '42501', null, 'a client update of link_declined_at is refused (column privilege)');
select lives_ok($$ update public.teams set name = 'Free entry renamed' where name = 'Free entry' $$,
  'a client rename of a team is still allowed');
select pg_temp.as_postgres();

select * from finish();
rollback;
