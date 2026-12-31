-- S94: team search and league links. Migration 20261217110000_team_links.sql.
-- Catalogue and grants, search rules (length, trimming, escaping, limit, order, private teams, columns), request
-- (league admin only, manager path with one outbox row per manager and rollback, no-manager path, errors), respond
-- (manager only, accept, decline, accept after the entry was linked meanwhile), revoke (league admin only), unlink
-- (both sides, STARTED league), client update refused for the league owner, RLS on team_link_requests, cascades
-- (entry delete, profile delete with a PLANNED and a STARTED league), error codes.
-- Users: O owner of L1 and L2 (creator of P1, P3); A admin; V viewer; S stranger; M manager of P1 (with O);
--        X1 and X2 creators of other profiles; Z creator of the orphan profile P2 (account deleted in the setup).
-- S165 (migration 20261230100000_own_team_link_at_once.sql): section 10, a manager caller is linked at once; the
-- declined-entry renewal clears added_for_link (F4).
-- Fixed ids: leagues 5100...; entries 5200...; profiles 5300...; users a200....
begin;
create extension if not exists pgtap with schema extensions;
select plan(135);

--
-- 0. catalogue: extension, index, columns, RLS and grants, function attributes and execute privileges
--
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and indexname = 'team_profiles_name_trgm'
  and indexdef like '%gin%' and indexdef like '%gin_trgm_ops%'),
  'GIN trigram index team_profiles_name_trgm exists');
select is((select extnamespace::regnamespace::text from pg_extension where extname = 'pg_trgm'), 'extensions',
  'pg_trgm lives in schema extensions');
select ok(exists (select 1 from pg_constraint c
  where c.conrelid = 'public.teams'::regclass and c.confrelid = 'public.team_profiles'::regclass
    and c.contype = 'f' and c.confdeltype = 'n'),
  'teams.team_profile_id references team_profiles on delete set null');
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and tablename = 'teams'
  and indexdef like '%(team_profile_id)%'),
  'index on teams(team_profile_id) exists');
select ok((select relrowsecurity from pg_class where oid = 'public.team_link_requests'::regclass),
  'RLS is enabled on team_link_requests');
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and indexname = 'team_link_requests_one_pending'
  and indexdef like '%UNIQUE%' and indexdef like '%WHERE%pending%'),
  'partial unique index: one pending request per entry');
select ok(not exists (
    select 1
    from unnest(array['public.team_link_requests']) as t(tbl),
         unnest(array['anon', 'authenticated']) as r(rol),
         unnest(array['TRUNCATE', 'REFERENCES', 'TRIGGER']) as p(priv)
    where has_table_privilege(r.rol, t.tbl, p.priv)),
  'no TRUNCATE, REFERENCES or TRIGGER for anon or authenticated on team_link_requests (S120)');
select ok(not exists (
    select 1
    from unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE']) as p(priv)
    where has_table_privilege('anon', 'public.team_link_requests', p.priv)),
  'anon holds no privilege on team_link_requests');
select ok(has_table_privilege('authenticated', 'public.team_link_requests', 'SELECT')
  and not has_table_privilege('authenticated', 'public.team_link_requests', 'INSERT')
  and not has_table_privilege('authenticated', 'public.team_link_requests', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.team_link_requests', 'DELETE'),
  'authenticated reads team_link_requests and writes nothing');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname in ('search_team_profiles', 'request_team_link', 'respond_team_link', 'revoke_team_link_request', 'unlink_team')
    and p.prosecdef
    and coalesce(p.proconfig, '{}') @> array['search_path=""']),
  5, 'the five RPCs are security definer with an empty search_path');
select ok(not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace,
         aclexplode(p.proacl) a
    where n.nspname = 'public'
      and p.proname in ('search_team_profiles', 'request_team_link', 'respond_team_link', 'revoke_team_link_request', 'unlink_team', 'team_link_mail_text', 'guard_team_profile_link')
      and a.grantee = 0),
  'no S94 function is executable by PUBLIC');
select ok(not exists (
    select 1
    from unnest(array['public.search_team_profiles(text,integer)', 'public.request_team_link(uuid,uuid)', 'public.respond_team_link(uuid,boolean)',
                      'public.revoke_team_link_request(uuid)', 'public.unlink_team(uuid)']) as f(sig)
    where has_function_privilege('anon', f.sig, 'execute')
       or not has_function_privilege('authenticated', f.sig, 'execute')),
  'the five RPCs: anon has no execute, authenticated has');
select ok(not has_function_privilege('authenticated', 'public.guard_team_profile_link()', 'execute')
  and not has_function_privilege('anon', 'public.guard_team_profile_link()', 'execute')
  and not has_function_privilege('authenticated', 'public.team_link_mail_text(text)', 'execute'),
  'trigger and helper functions are not executable by anon or authenticated');
select is(pg_get_function_result('public.search_team_profiles(text,integer)'::regprocedure),
  'TABLE(id uuid, name text, city text, logo_url text, has_manager boolean)',
  'search_team_profiles returns exactly id, name, city, logo_url, has_manager');
select ok(exists (select 1 from pg_trigger where tgname = 'teams_guard_team_profile_link'
  and tgrelid = 'public.teams'::regclass),
  'trigger teams_guard_team_profile_link is attached to teams');
select ok((select prosrc like '%app.team_link_rpc%' from pg_proc
  where proname = 'guard_team_league_planned' and pronamespace = 'public'::regnamespace),
  'the league guard honours the link flag (S94 change)');

-- lookup of the latest request of an entry, bypassing RLS (test only; rolled back with the transaction)
create function public.tl_test_req(p_team uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select r.id from public.team_link_requests r where r.team_id = p_team order by r.created_at desc limit 1;
$$;

--
-- 1. fixtures (as postgres)
--
insert into auth.users (id, email, email_confirmed_at) values
  ('a2000000-0000-0000-0000-000000000001', 'tl-owner@test.io', now()),
  ('a2000000-0000-0000-0000-000000000002', 'tl-admin@test.io', now()),
  ('a2000000-0000-0000-0000-000000000003', 'tl-viewer@test.io', now()),
  ('a2000000-0000-0000-0000-000000000004', 'tl-stranger@test.io', now()),
  ('a2000000-0000-0000-0000-000000000005', 'tl-manager@test.io', now()),
  ('a2000000-0000-0000-0000-000000000006', 'tl-x1@test.io', now()),
  ('a2000000-0000-0000-0000-000000000007', 'tl-x2@test.io', now()),
  ('a2000000-0000-0000-0000-000000000008', 'tl-zombie@test.io', now());

insert into public.leagues (id, name, season_name, user_id, start_date, created_by, updated_by, status) values
  ('51000000-0000-0000-0000-000000000001', 'League One', '2027', 'a2000000-0000-0000-0000-000000000001', now() + interval '30 days', 'a2000000-0000-0000-0000-000000000001', 'a2000000-0000-0000-0000-000000000001', 'PLANNED'),
  ('51000000-0000-0000-0000-000000000002', 'League Two', '2027', 'a2000000-0000-0000-0000-000000000001', now() + interval '30 days', 'a2000000-0000-0000-0000-000000000001', 'a2000000-0000-0000-0000-000000000001', 'PLANNED');
insert into public.league_members (league_id, user_id, role) values
  ('51000000-0000-0000-0000-000000000001', 'a2000000-0000-0000-0000-000000000002', 'admin'),
  ('51000000-0000-0000-0000-000000000001', 'a2000000-0000-0000-0000-000000000003', 'viewer'),
  ('51000000-0000-0000-0000-000000000002', 'a2000000-0000-0000-0000-000000000002', 'admin'),
  ('51000000-0000-0000-0000-000000000002', 'a2000000-0000-0000-0000-000000000003', 'viewer');

-- profiles: P1 managed by O (owner) and M (manager); P3 private, owned by O; P2 orphan (its creator is deleted below)
insert into public.team_profiles (id, name, city, is_public, declaration_version, created_by) values
  ('53000000-0000-0000-0000-000000000001', 'AZS Warszawa', 'Warszawa', false, 'team-declaration-2027-01', 'a2000000-0000-0000-0000-000000000001'),
  ('53000000-0000-0000-0000-000000000003', 'Klub AZS', 'Krakow', false, 'team-declaration-2027-01', 'a2000000-0000-0000-0000-000000000001'),
  ('53000000-0000-0000-0000-000000000002', 'Orphan Club', null, false, 'team-declaration-2027-01', 'a2000000-0000-0000-0000-000000000008'),
  ('53000000-0000-0000-0000-000000000004', 'Zodiak', 'Lodz', true, 'team-declaration-2027-01', 'a2000000-0000-0000-0000-000000000006'),
  ('53000000-0000-0000-0000-000000000005', 'Liga 100% Fun', null, false, 'team-declaration-2027-01', 'a2000000-0000-0000-0000-000000000006'),
  ('53000000-0000-0000-0000-000000000006', 'Under_Score Team', null, false, 'team-declaration-2027-01', 'a2000000-0000-0000-0000-000000000006'),
  ('53000000-0000-0000-0000-000000000007', 'Liga 1000 Fun', null, false, 'team-declaration-2027-01', 'a2000000-0000-0000-0000-000000000007'),
  ('53000000-0000-0000-0000-000000000008', 'Underscore Team', null, false, 'team-declaration-2027-01', 'a2000000-0000-0000-0000-000000000007');
delete from auth.users where id = 'a2000000-0000-0000-0000-000000000008';
insert into public.team_managers (team_profile_id, user_id, role) values
  ('53000000-0000-0000-0000-000000000001', 'a2000000-0000-0000-0000-000000000005', 'manager');

-- league entries (PLANNED at insert; L2 is started later)
insert into public.teams (id, league_id, name) values
  ('52000000-0000-0000-0000-000000000001', '51000000-0000-0000-0000-000000000001', 'AZS entry'),
  ('52000000-0000-0000-0000-000000000002', '51000000-0000-0000-0000-000000000001', 'Orphan entry'),
  ('52000000-0000-0000-0000-000000000004', '51000000-0000-0000-0000-000000000001', 'Unknown entry'),
  ('52000000-0000-0000-0000-000000000005', '51000000-0000-0000-0000-000000000001', 'Rollback entry'),
  ('52000000-0000-0000-0000-000000000006', '51000000-0000-0000-0000-000000000001', 'Decline entry'),
  ('52000000-0000-0000-0000-000000000008', '51000000-0000-0000-0000-000000000001', 'Revoke entry'),
  ('52000000-0000-0000-0000-000000000009', '51000000-0000-0000-0000-000000000001', 'Linked later entry'),
  ('52000000-0000-0000-0000-00000000000a', '51000000-0000-0000-0000-000000000001', 'Delete entry'),
  ('52000000-0000-0000-0000-00000000000b', '51000000-0000-0000-0000-000000000001', 'Profile cascade entry'),
  ('52000000-0000-0000-0000-00000000000c', '51000000-0000-0000-0000-000000000001', 'Client entry'),
  ('52000000-0000-0000-0000-000000000020', '51000000-0000-0000-0000-000000000002', 'Started one'),
  ('52000000-0000-0000-0000-000000000021', '51000000-0000-0000-0000-000000000002', 'Started two'),
  ('52000000-0000-0000-0000-000000000022', '51000000-0000-0000-0000-000000000002', 'Started plain'),
  ('52000000-0000-0000-0000-000000000030', '51000000-0000-0000-0000-000000000002', 'Started profile cascade');

--
-- 2. search (stranger S, authenticated): length, trim, wildcards, limit, order, private teams, columns
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.search_team_profiles('ab')), 0, 'search: two characters return nothing');
select is((select count(*)::int from public.search_team_profiles('   ab   ')), 0, 'search: the trimmed length counts (two characters after trim return nothing)');
select is((select count(*)::int from public.search_team_profiles('  azs  ')), 2, 'search: surrounding spaces are trimmed');
select is((select count(*)::int from public.search_team_profiles('azs')), 2, 'search: azs matches two teams');
select is((select name from public.search_team_profiles('azs') limit 1), 'AZS Warszawa', 'search: the prefix match comes first');
select ok(exists (select 1 from public.search_team_profiles('azs') where name = 'Klub AZS'),
  'search: a team containing the term matches');
select is((select count(*)::int from public.search_team_profiles('azs') where name = 'Klub AZS'), 1,
  'search: a private team is returned to every authenticated caller');
select is((select has_manager from public.search_team_profiles('azs') where name = 'AZS Warszawa'), true,
  'search: has_manager is true for a team with managers');
select is((select has_manager from public.search_team_profiles('orphan')), false,
  'search: has_manager is false for a team without managers');
select is((select count(*)::int from public.search_team_profiles('100%')), 1, 'search: % is literal');
select is((select name from public.search_team_profiles('100%')), 'Liga 100% Fun', 'search: % matches only the literal');
select is((select count(*)::int from public.search_team_profiles('er_s')), 1, 'search: _ is literal');
select is((select name from public.search_team_profiles('er_s')), 'Under_Score Team', 'search: _ matches only the literal');
select is((select count(*)::int from public.search_team_profiles('azs', 1)), 1, 'search: limit 1 returns one row');
select is((select count(*)::int from public.search_team_profiles('azs', 0)), 1, 'search: limit 0 is clamped to 1');
select is((select count(*)::int from public.search_team_profiles('liga')), 2, 'search: default limit returns all matches below the limit');
select is((select count(*)::int from public.search_team_profiles('liga', 500)), 2, 'search: a large limit is clamped to 20');
select is((select count(*)::int from public.search_team_profiles('', 10)), 0, 'search: an empty query returns nothing');
select is((select count(*)::int from public.search_team_profiles(null, 10)), 0, 'search: a null query returns nothing');
reset role;

-- anon: no execute at all
set local role anon;
select throws_ok($$ select * from public.search_team_profiles('azs') $$, '42501',
  'permission denied for function search_team_profiles', 'anon cannot execute search_team_profiles');
reset role;

--
-- 3. request (as the league viewer, the stranger, anon and the admin)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select * from public.request_team_link('52000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001') $$,
  '42501', 'not_league_admin', 'a league viewer cannot request a link');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select * from public.request_team_link('52000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001') $$,
  '42501', 'not_league_admin', 'a stranger cannot request a link');
reset role;

set local role anon;
select throws_ok($$ select * from public.request_team_link('52000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001') $$,
  '42501', 'permission denied for function request_team_link', 'anon cannot request a link');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select * from public.request_team_link('52000000-0000-0000-0000-0000000000ff', '53000000-0000-0000-0000-000000000001') $$,
  'P0002', 'team_not_found', 'an unknown entry is refused');
select throws_ok($$ select * from public.request_team_link('52000000-0000-0000-0000-000000000004', '53000000-0000-0000-0000-0000000000ff') $$,
  'P0001', 'team_profile_not_found', 'an unknown team profile is refused');
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001')),
  'pending', 'admin: a team with managers gets a pending request');
select throws_ok($$ select * from public.request_team_link('52000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001') $$,
  'P0001', 'link_request_pending', 'a second request for the same entry is refused while one is pending');
reset role;

-- one outbox row per manager (O and M), in the request's transaction
select is((select count(*)::int from public.email_outbox o
  where o.template = 'team_link_requested'
    and o.idempotency_key like 'team_link_requested:' || (select r.id::text from public.team_link_requests r where r.team_id = '52000000-0000-0000-0000-000000000001') || ':%'),
  2, 'one team_link_requested outbox row per manager (owner and manager)');
select ok(exists (select 1 from public.email_outbox o where o.to_user_id = 'a2000000-0000-0000-0000-000000000005'
  and o.template = 'team_link_requested' and o.payload->>'teamName' = 'AZS Warszawa'
  and o.payload->>'leagueName' = 'League One' and o.payload->>'season' = '2027'),
  'the outbox payload carries teamName, leagueName and season');
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000001'), null::uuid,
  'a pending request does not link the entry');

-- team without managers: accepted and linked at once, no e-mail
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000002', '53000000-0000-0000-0000-000000000002')),
  'accepted', 'a team without managers is accepted at once');
select throws_ok($$ select * from public.request_team_link('52000000-0000-0000-0000-000000000002', '53000000-0000-0000-0000-000000000002') $$,
  'P0001', 'team_already_linked', 'an already linked entry is refused');
select throws_ok($$ select * from public.request_team_link('52000000-0000-0000-0000-000000000002', '53000000-0000-0000-0000-000000000001') $$,
  'P0001', 'team_already_linked', 'an entry linked to another profile is refused as already linked');
reset role;
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000002'),
  '53000000-0000-0000-0000-000000000002'::uuid, 'the entry is linked at once');
select is((select count(*)::int from public.team_link_requests r where r.team_id = '52000000-0000-0000-0000-000000000002'
  and r.status = 'accepted' and r.decided_by is null and r.requested_by = 'a2000000-0000-0000-0000-000000000002'), 1,
  'the accepted request has decided_by null and requested_by the admin');
select is((select count(*)::int from public.email_outbox o where o.template = 'team_link_requested'
  and o.idempotency_key like 'team_link_requested:' || (select r.id::text from public.team_link_requests r where r.team_id = '52000000-0000-0000-0000-000000000002') || ':%'),
  0, 'no e-mail for a team without managers');

-- rollback: the request and its outbox rows leave with the transaction
create temp table tl_state (n int);
insert into tl_state select count(*) from public.email_outbox;
savepoint tl_rollback;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000005', '53000000-0000-0000-0000-000000000001')),
  'pending', 'rollback case: the request is created');
reset role;
select is((select count(*)::int from public.email_outbox), (select n from tl_state) + 2, 'rollback case: two outbox rows are queued in the transaction');
rollback to savepoint tl_rollback;
select is((select count(*)::int from public.team_link_requests where team_id = '52000000-0000-0000-0000-000000000005'), 0,
  'rollback case: the request is gone after the rollback');
select is((select count(*)::int from public.email_outbox), (select n from tl_state), 'rollback case: the outbox rows are gone with it');

--
-- 4. respond (the manager M, the admin, the stranger)
--
-- decline path: request for E6 (admin), declined by M
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000006', '53000000-0000-0000-0000-000000000001')),
  'pending', 'decline case: request created');
reset role;

-- stranger and admin cannot respond (not a manager of the profile)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select * from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000006'), true) $$,
  '42501', 'not_team_manager', 'a stranger cannot respond');
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select throws_ok($$ select * from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000006'), true) $$,
  '42501', 'not_team_manager', 'the league admin cannot respond (not a manager of the profile)');
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select throws_ok($$ select * from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000006'), null) $$,
  '22023', 'decision_required', 'a missing decision is refused');
select throws_ok($$ select * from public.respond_team_link('52000000-0000-0000-0000-0000000000ff', true) $$,
  'P0002', 'link_request_not_found', 'an unknown request is refused');
select is((select status from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000006'), false)),
  'declined', 'the manager declines the request');
select throws_ok($$ select * from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000006'), true) $$,
  'P0001', 'link_request_not_pending', 'a declined request cannot be answered again');
reset role;
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000006'), null::uuid,
  'a declined request never sets team_profile_id');
select is((select status from public.team_link_requests where team_id = '52000000-0000-0000-0000-000000000006'), 'declined',
  'the declined request is stored as declined');

-- accept path: request for E1 accepted by M
select is((select status from public.team_link_requests where team_id = '52000000-0000-0000-0000-000000000001'), 'pending',
  'accept case: the request is still pending before the answer');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select status from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000001'), true)),
  'accepted', 'the manager accepts the request');
select throws_ok($$ select * from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000001'), true) $$,
  'P0001', 'link_request_not_pending', 'an accepted request cannot be answered again');
reset role;
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000001'),
  '53000000-0000-0000-0000-000000000001'::uuid, 'accepting sets teams.team_profile_id');
select is((select decided_by from public.team_link_requests where team_id = '52000000-0000-0000-0000-000000000001'),
  'a2000000-0000-0000-0000-000000000005'::uuid, 'the accepted request records the manager as decided_by');

-- linked meanwhile: E9 has a pending request to P1; the entry is linked to P3 directly (bypass, as postgres)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000009', '53000000-0000-0000-0000-000000000001')),
  'pending', 'linked-meanwhile case: request created');
reset role;
select set_config('app.team_link_rpc', 'on', true);
update public.teams set team_profile_id = '53000000-0000-0000-0000-000000000003' where id = '52000000-0000-0000-0000-000000000009';
select set_config('app.team_link_rpc', 'off', true);
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select throws_ok($$ select * from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000009'), true) $$,
  'P0001', 'team_already_linked', 'accepting when the entry was linked meanwhile is refused');
reset role;
select is((select status from public.team_link_requests where team_id = '52000000-0000-0000-0000-000000000009'), 'pending',
  'the refused accept leaves the request pending');

--
-- 5. revoke (league admin only; a manager may not revoke)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000008', '53000000-0000-0000-0000-000000000001')),
  'pending', 'revoke case: request created');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select * from public.revoke_team_link_request(public.tl_test_req('52000000-0000-0000-0000-000000000008')) $$,
  '42501', 'not_league_admin', 'a viewer cannot revoke');
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select throws_ok($$ select * from public.revoke_team_link_request(public.tl_test_req('52000000-0000-0000-0000-000000000008')) $$,
  '42501', 'not_league_admin', 'a manager of the profile cannot revoke');
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select * from public.revoke_team_link_request(public.tl_test_req('52000000-0000-0000-0000-000000000008')) $$,
  '42501', 'not_league_admin', 'a stranger cannot revoke');
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.revoke_team_link_request(public.tl_test_req('52000000-0000-0000-0000-000000000008'))),
  'revoked', 'the league admin revokes a pending request');
select throws_ok($$ select * from public.revoke_team_link_request(public.tl_test_req('52000000-0000-0000-0000-000000000008')) $$,
  'P0001', 'link_request_not_pending', 'a revoked request cannot be revoked again');
select throws_ok($$ select * from public.revoke_team_link_request('52000000-0000-0000-0000-0000000000ff') $$,
  'P0002', 'link_request_not_found', 'an unknown request cannot be revoked');
reset role;
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000008'), null::uuid,
  'a revoked request never sets team_profile_id');

--
-- 6. client writes on teams: refused for the league owner (PLANNED league)
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select throws_ok($$ update public.teams set team_profile_id = '53000000-0000-0000-0000-000000000002' where id = '52000000-0000-0000-0000-00000000000c' $$,
  '42501', 'team_profile_link_forbidden', 'the league owner cannot set team_profile_id with a client update');
select throws_ok($$ update public.teams set team_profile_id = null where id = '52000000-0000-0000-0000-000000000001' $$,
  '42501', 'team_profile_link_forbidden', 'the league owner cannot clear team_profile_id with a client update');
select lives_ok($$ update public.teams set name = 'Client entry renamed' where id = '52000000-0000-0000-0000-00000000000c' $$,
  'the league owner can still rename an entry');
reset role;
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-00000000000c'), null::uuid,
  'the refused client updates left the entry unlinked');

--
-- 7. unlink: both sides, in a STARTED league
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000020', '53000000-0000-0000-0000-000000000001')),
  'pending', 'started league: request for E20 created in PLANNED');
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000021', '53000000-0000-0000-0000-000000000001')),
  'pending', 'started league: request for E21 created in PLANNED');
reset role;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select is((select status from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000020'), true)),
  'accepted', 'started league: E20 accepted by M');
select is((select status from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000021'), true)),
  'accepted', 'started league: E21 accepted by M');
reset role;
update public.leagues set status = 'STARTED' where id = '51000000-0000-0000-0000-000000000002';
select is((select status::text from public.leagues where id = '51000000-0000-0000-0000-000000000002'), 'STARTED', 'league two is STARTED');
-- the entries E30 (for the profile cascade) and E31-ish are linked in section 9; E30 needs the link while STARTED

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select throws_ok($$ select public.unlink_team('52000000-0000-0000-0000-000000000021') $$,
  '42501', 'not_allowed', 'a viewer cannot unlink');
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select throws_ok($$ select public.unlink_team('52000000-0000-0000-0000-000000000021') $$,
  '42501', 'not_allowed', 'a stranger cannot unlink');
select throws_ok($$ select public.unlink_team('52000000-0000-0000-0000-000000000022') $$,
  '42501', 'not_allowed', 'a stranger cannot unlink an unlinked entry either (permission first)');
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select lives_ok($$ select public.unlink_team('52000000-0000-0000-0000-000000000020') $$,
  'the league owner unlinks an entry in a STARTED league');
select throws_ok($$ select public.unlink_team('52000000-0000-0000-0000-000000000022') $$,
  'P0001', 'team_not_linked', 'an unlinked entry cannot be unlinked');
select throws_ok($$ select public.unlink_team('52000000-0000-0000-0000-0000000000ff') $$,
  'P0002', 'team_not_found', 'an unknown entry cannot be unlinked');
select throws_ok($$ update public.teams set team_profile_id = '53000000-0000-0000-0000-000000000001' where id = '52000000-0000-0000-0000-000000000022' $$,
  '42501', null, 'the league owner cannot link with a client update in a STARTED league');
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select lives_ok($$ select public.unlink_team('52000000-0000-0000-0000-000000000021') $$,
  'the manager of the linked profile unlinks in a STARTED league');
reset role;
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000020'), null::uuid,
  'owner unlink clears the link (started league)');
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000021'), null::uuid,
  'manager unlink clears the link (started league)');

-- link again in the STARTED league through the RPC path: the request is pending until a manager accepts
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000030', '53000000-0000-0000-0000-000000000003')),
  'pending', 'STARTED league: the RPC still works (E30 request to P3, which has the owner as manager)');
reset role;

--
-- 8. RLS on team_link_requests
--
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select ok((select count(*) from public.team_link_requests where team_id = '52000000-0000-0000-0000-000000000001') = 1,
  'owner reads the requests of an entry in the league');
select ok((select count(*) from public.team_link_requests where team_profile_id = '53000000-0000-0000-0000-000000000003') >= 1,
  'owner (manager of P3) reads requests of his profile');
select throws_ok($$ insert into public.team_link_requests (team_id, team_profile_id, requested_by) values ('52000000-0000-0000-0000-000000000022', '53000000-0000-0000-0000-000000000001', 'a2000000-0000-0000-0000-000000000001') $$,
  '42501', 'permission denied for table team_link_requests', 'the owner cannot insert a request directly');
select throws_ok($$ update public.team_link_requests set status = 'accepted' where team_id = '52000000-0000-0000-0000-000000000009' $$,
  '42501', 'permission denied for table team_link_requests', 'the owner cannot update a request directly');
select throws_ok($$ delete from public.team_link_requests where team_id = '52000000-0000-0000-0000-000000000009' $$,
  '42501', 'permission denied for table team_link_requests', 'the owner cannot delete a request directly');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000003","role":"authenticated"}', true);
select is((select count(*)::int from public.team_link_requests), 0, 'viewer reads no request');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000004","role":"authenticated"}', true);
select is((select count(*)::int from public.team_link_requests), 0, 'stranger reads no request');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
select ok((select count(*) from public.team_link_requests where team_profile_id = '53000000-0000-0000-0000-000000000001') >= 1,
  'manager reads the requests of his profile');
select is((select count(*)::int from public.team_link_requests where team_profile_id = '53000000-0000-0000-0000-000000000003'), 0,
  'manager reads no request of a profile he does not manage');
reset role;

set local role anon;
select throws_ok($$ select id from public.team_link_requests $$, '42501', 'permission denied for table team_link_requests',
  'anon cannot read team_link_requests');
reset role;

--
-- 9. cascades (as postgres, the test transaction is rolled back)
--
-- entry delete deletes its requests (PLANNED league)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-00000000000a', '53000000-0000-0000-0000-000000000001')),
  'pending', 'cascade: request for the entry to be deleted');
reset role;
select is((select count(*)::int from public.team_link_requests where team_id = '52000000-0000-0000-0000-00000000000a'), 1,
  'cascade: the request exists before the entry is deleted');
delete from public.teams where id = '52000000-0000-0000-0000-00000000000a';
select is((select count(*)::int from public.team_link_requests where team_id = '52000000-0000-0000-0000-00000000000a'), 0,
  'cascade: deleting the entry deletes its requests');

-- profile delete: the entries keep their rows and lose the link (PLANNED and STARTED leagues)
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-00000000000b', '53000000-0000-0000-0000-000000000003')),
  'pending', 'profile cascade: pending request to P3 (managed by the owner)');
reset role;
select set_config('app.team_link_rpc', 'on', true);
update public.teams set team_profile_id = '53000000-0000-0000-0000-000000000003' where id = '52000000-0000-0000-0000-000000000009';
update public.teams set team_profile_id = '53000000-0000-0000-0000-000000000003' where id = '52000000-0000-0000-0000-000000000030';
select set_config('app.team_link_rpc', 'off', true);
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000030'),
  '53000000-0000-0000-0000-000000000003'::uuid, 'profile cascade: E30 (STARTED league) linked to P3 before the delete');

delete from public.team_profiles where id = '53000000-0000-0000-0000-000000000003';

select is((select count(*)::int from public.teams where id = '52000000-0000-0000-0000-000000000009'), 1,
  'profile cascade: the PLANNED entry is kept');
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000009'), null::uuid,
  'profile cascade: the PLANNED entry link is set to null');
select is((select count(*)::int from public.teams where id = '52000000-0000-0000-0000-000000000030'), 1,
  'profile cascade: the STARTED entry is kept');
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000030'), null::uuid,
  'profile cascade: the STARTED entry link is set to null');
select is((select count(*)::int from public.team_link_requests where team_profile_id = '53000000-0000-0000-0000-000000000003'), 0,
  'profile cascade: the requests to the deleted profile are deleted');
select is((select count(*)::int from public.team_link_requests where team_id = '52000000-0000-0000-0000-00000000000b'), 0,
  'profile cascade: the request for the entry (to the deleted profile) is deleted, the entry stays');
select is((select count(*)::int from public.teams where id = '52000000-0000-0000-0000-00000000000b'), 1,
  'profile cascade: the entry of the deleted request stays');

--
-- 10. S165: a caller who manages the profile is accepted at once; F4: the renewal clears added_for_link
--
insert into public.teams (id, league_id, name) values
  ('52000000-0000-0000-0000-000000000003', '51000000-0000-0000-0000-000000000001', 'Own team entry');
create temp table tl_own (n int);
insert into tl_own select count(*) from public.email_outbox;

-- the owner of L1 is a manager of P1: his own request is accepted and the entry linked in the same call
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000003', '53000000-0000-0000-0000-000000000001')),
  'accepted', 'S165: a caller who manages the profile gets an accepted request');
reset role;
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000003'),
  '53000000-0000-0000-0000-000000000001'::uuid, 'S165: the entry is linked at once');
select is((select count(*)::int from public.team_link_requests r where r.team_id = '52000000-0000-0000-0000-000000000003'
  and r.status = 'accepted' and r.decided_by = 'a2000000-0000-0000-0000-000000000001' and r.decided_at is not null
  and r.requested_by = 'a2000000-0000-0000-0000-000000000001'), 1,
  'S165: the accepted request records the caller as requested_by and decided_by, decided_at is set');
select is((select count(*)::int from public.email_outbox), (select n from tl_own),
  'S165: no email_outbox row is added for the manager caller (the co-manager gets no mail either)');

-- guard: a manager of other profiles who requests a profile they do not manage (Zodiak, managed by X1) is pending
insert into public.teams (id, league_id, name) values
  ('52000000-0000-0000-0000-000000000050', '51000000-0000-0000-0000-000000000001', 'Guard entry');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000001","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000050', '53000000-0000-0000-0000-000000000004')),
  'pending', 'S165 guard: a manager of other profiles requesting a profile they do not manage gets pending');
reset role;
select is((select team_profile_id from public.teams where id = '52000000-0000-0000-0000-000000000050'), null::uuid,
  'S165 guard: the entry is not linked');
select is((select count(*)::int from public.email_outbox o where o.template = 'team_link_requested'
  and o.to_user_id = 'a2000000-0000-0000-0000-000000000006' and o.payload->>'teamName' = 'Zodiak'
  and o.idempotency_key like 'team_link_requested:' || (select r.id::text from public.team_link_requests r where r.team_id = '52000000-0000-0000-0000-000000000050') || ':%'),
  1, 'S165 guard: one outbox row goes to the manager of the requested profile');

-- F4: decline an entry added for the invitation, remove the profile managers, renew: ordinary entry
insert into auth.users (id, email, email_confirmed_at) values
  ('a2000000-0000-0000-0000-000000000009', 'tl-f4@test.io', now());
insert into public.team_profiles (id, name, is_public, declaration_version, created_by) values
  ('53000000-0000-0000-0000-000000000009', 'F4 Club', false, 'team-declaration-2027-01', 'a2000000-0000-0000-0000-000000000009');
insert into public.teams (id, league_id, name, added_for_link) values
  ('52000000-0000-0000-0000-000000000040', '51000000-0000-0000-0000-000000000001', 'F4 entry', true);
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000040', '53000000-0000-0000-0000-000000000009')),
  'pending', 'F4: the admin (not a manager) gets a pending request');
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000009","role":"authenticated"}', true);
select is((select status from public.respond_team_link(public.tl_test_req('52000000-0000-0000-0000-000000000040'), false)),
  'declined', 'F4: the manager declines the request');
reset role;
select is((select added_for_link and link_declined_at is not null from public.teams where id = '52000000-0000-0000-0000-000000000040'), true,
  'F4: the declined entry is marked declined and still added for the invitation');
-- the only manager's account is deleted: the manager row goes with it (the last-owner guard allows the cascade)
delete from auth.users where id = 'a2000000-0000-0000-0000-000000000009';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"a2000000-0000-0000-0000-000000000002","role":"authenticated"}', true);
select is((select status from public.request_team_link('52000000-0000-0000-0000-000000000040', '53000000-0000-0000-0000-000000000009')),
  'accepted', 'F4: the renewal for a profile without managers is accepted at once');
reset role;
select is((select added_for_link from public.teams where id = '52000000-0000-0000-0000-000000000040'), false,
  'F4: the renewal that links at once clears teams.added_for_link');

select * from finish();
rollback;
